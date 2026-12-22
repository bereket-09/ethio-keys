import AVFoundation

/// Plays a Standard MIDI File through the app's own sound (the currently selected instrument)
/// and reports every note so the on-screen keyboard lights up while it plays.
final class MidiFilePlayer {
    struct Note { let time: Double; let on: Bool; let ch: UInt8; let note: UInt8; let vel: UInt8 }
    struct Ctrl { let time: Double; let ch: UInt8; let cc: UInt8; let value: UInt8 }

    private let sound: SoundEngine
    private var notes: [Note] = []
    private var ctrls: [Ctrl] = []
    private var thread: Thread?
    private let lock = NSLock()
    private var running = false
    private(set) var url: URL?
    private(set) var duration: Double = 0
    private(set) var range: ClosedRange<Int>?

    /// Keys that changed: (notes now held). Called on the main queue ~60 times a second while playing.
    var onNotes: ((Set<Int>) -> Void)?
    var onFinished: (() -> Void)?
    var meters: Meters?

    init(sound: SoundEngine) { self.sound = sound }
    var isPlaying: Bool { lock.withLock { running } }

    // MARK: Parsing (format 0 and 1, tempo map)

    func load(_ url: URL) throws {
        stop()
        let d = SafeBytes(try Data(contentsOf: url))
        guard d.count > 14, d[0] == 0x4D, d[1] == 0x54, d[2] == 0x68, d[3] == 0x64 else {
            throw NSError(domain: "MIDI", code: 1, userInfo: [NSLocalizedDescriptionKey: "Not a MIDI file"])
        }
        func u32(_ i: Int) -> Int { Int(d[i]) << 24 | Int(d[i+1]) << 16 | Int(d[i+2]) << 8 | Int(d[i+3]) }
        let division = max(1, Int(d[12]) << 8 | Int(d[13]))

        struct Raw { let tick: Int; let kind: Int; let ch: UInt8; let a: UInt8; let b: UInt8; let tempo: Int }
        var raw: [Raw] = []   // kind: 0 note on, 1 note off, 2 cc, 3 tempo
        var p = 0
        while p + 8 <= d.count {
            let isTrack = d[p] == 0x4D && d[p+1] == 0x54 && d[p+2] == 0x72 && d[p+3] == 0x6B
            let len = u32(p + 4), start = p + 8, end = min(d.count, start + len)
            p = start + len
            guard isTrack else { continue }
            var i = start, tick = 0, running: UInt8 = 0
            func vlq() -> Int { var v = 0; while i < end { let b = d[i]; i += 1; v = (v << 7) | Int(b & 0x7F); if b < 0x80 { break } }; return clampVLQ(v) }
            while i < end {
                tick = Swift.min(tick &+ vlq(), 0x3FFF_FFFF)
                guard i < end else { break }
                let b = d[i]
                if b == 0xFF {
                    let type = d[i+1]; i += 2
                    let l = vlq()
                    if type == 0x51 && l == 3 && i + 2 < end {
                        raw.append(Raw(tick: tick, kind: 3, ch: 0, a: 0, b: 0,
                                       tempo: Int(d[i]) << 16 | Int(d[i+1]) << 8 | Int(d[i+2])))
                    }
                    i += l
                    if type == 0x2F { break }
                } else if b == 0xF0 || b == 0xF7 {
                    i += 1; i += vlq()
                } else {
                    if b & 0x80 != 0 { running = b; i += 1 }
                    let st = running & 0xF0, ch = running & 0x0F
                    if st == 0xC0 || st == 0xD0 { i += 1; continue }
                    guard i + 1 < end else { break }
                    let a = d[i], v = d[i+1]; i += 2
                    switch st {
                    case 0x90: raw.append(Raw(tick: tick, kind: v > 0 ? 0 : 1, ch: ch, a: a, b: v, tempo: 0))
                    case 0x80: raw.append(Raw(tick: tick, kind: 1, ch: ch, a: a, b: 0, tempo: 0))
                    case 0xB0: raw.append(Raw(tick: tick, kind: 2, ch: ch, a: a, b: v, tempo: 0))
                    default: break
                    }
                }
            }
        }
        raw.sort { $0.tick != $1.tick ? $0.tick < $1.tick : $0.kind > $1.kind }   // tempo first, offs before ons

        // ticks → seconds with tempo changes
        var tempo = 500_000.0, lastTick = 0, lastTime = 0.0
        var ns: [Note] = [], cs: [Ctrl] = []
        var lo = 127, hi = 0
        for r in raw {
            let t = lastTime + Double(r.tick - lastTick) * tempo / 1_000_000 / Double(division)
            lastTick = r.tick; lastTime = t
            switch r.kind {
            case 3: tempo = Double(r.tempo)
            case 0, 1:
                ns.append(Note(time: t, on: r.kind == 0, ch: r.ch, note: r.a, vel: r.b))
                if r.kind == 0 && r.ch != 9 { lo = min(lo, Int(r.a)); hi = max(hi, Int(r.a)) }
            default:
                if r.a == 64 || r.a == 7 || r.a == 11 { cs.append(Ctrl(time: t, ch: r.ch, cc: r.a, value: r.b)) }
            }
        }
        notes = ns; ctrls = cs
        duration = (ns.last?.time ?? 0) + 0.5
        range = lo <= hi ? lo...hi : nil
        self.url = url
    }

    // MARK: Playback

    func play() {
        guard !notes.isEmpty, !isPlaying else { return }
        lock.withLock { running = true }
        let t = Thread { [weak self] in self?.run() }
        t.qualityOfService = .userInteractive
        thread = t; t.start()
    }

    func stop() {
        lock.withLock { running = false }
        thread?.cancel(); thread = nil
    }

    func unload() { stop(); notes = []; ctrls = []; url = nil; range = nil; duration = 0 }

    private func run() {
        let start = Date().timeIntervalSinceReferenceDate
        var ni = 0, ci = 0
        var held: [Int: Int] = [:]          // note -> count (melodic channels only, for the keyboard)
        var dirty = false, lastPost = 0.0
        let main = sound.main
        main.sendController(64, withValue: 0, onChannel: 0)

        func post(_ force: Bool, _ now: Double) {
            guard dirty, force || now - lastPost > 0.016 else { return }
            dirty = false; lastPost = now
            let snapshot = Set(held.filter { $0.value > 0 }.keys)
            DispatchQueue.main.async { self.onNotes?(snapshot) }
        }

        while lock.withLock({ running }) && !Thread.current.isCancelled {
            let now = Date().timeIntervalSinceReferenceDate - start
            while ci < ctrls.count && ctrls[ci].time <= now {
                let c = ctrls[ci]; ci += 1
                if c.ch != 9 && c.cc == 64 { main.sendController(64, withValue: c.value, onChannel: 0) }
            }
            while ni < notes.count && notes[ni].time <= now {
                let n = notes[ni]; ni += 1
                if n.ch == 9 {                                   // General MIDI drum channel
                    if n.on { sound.hitDrum(n.note, velocity: n.vel) }
                    continue
                }
                if n.on {
                    if (held[Int(n.note)] ?? 0) > 0 { main.stopNote(n.note, onChannel: 0) }   // fast repeated notes
                    main.startNote(n.note, withVelocity: n.vel, onChannel: 0)
                    meters?.hit("keys", n.vel)
                    held[Int(n.note), default: 0] += 1
                } else {
                    let c = (held[Int(n.note)] ?? 0) - 1
                    held[Int(n.note)] = max(0, c)
                    if c <= 0 { main.stopNote(n.note, onChannel: 0) }
                }
                dirty = true
            }
            post(false, now)
            if ni >= notes.count { break }
            Thread.sleep(forTimeInterval: 0.001)
        }
        // clean up
        for (n, c) in held where c > 0 { main.stopNote(UInt8(n), onChannel: 0) }
        main.sendController(64, withValue: 0, onChannel: 0)
        let finished = ni >= notes.count
        lock.withLock { running = false }
        DispatchQueue.main.async {
            self.onNotes?([])
            if finished { self.onFinished?() }
        }
    }
}
