import Foundation
import AVFoundation

// MARK: - Yamaha Multi Pad bank (.pad)
//
// A Standard MIDI File (format 1): track 0 holds the bank settings as text events
// ("RP0111" = repeat per pad, "CM1100" = chord match per pad, "N1<name>" … "N4<name>"),
// tracks 1-4 hold pads 1-4, each with its own voice.

struct PadPhrase {
    var name: String
    var events: [StyleEvent] = []      // tick is absolute from the pad start
    var length = 0                     // ticks (loop length for repeating pads)
    var voice = StyleVoice()
    var repeats = false
    var chordMatch = false
    var isEmpty: Bool { !events.contains { $0.status == 0x90 && $0.d2 > 0 } }
}

final class PadBank {
    let name: String
    let url: URL
    let ppqn: Int
    var pads: [PadPhrase]

    private init(name: String, url: URL, ppqn: Int, pads: [PadPhrase]) {
        self.name = name; self.url = url; self.ppqn = ppqn; self.pads = pads
    }

    static func load(_ url: URL) throws -> PadBank {
        let d = SafeBytes(try Data(contentsOf: url))
        guard d.count > 14, d[0] == 0x4D, d[1] == 0x54, d[2] == 0x68, d[3] == 0x64 else { throw StyleError.notMIDI }
        func u32(_ i: Int) -> Int { Int(d[i]) << 24 | Int(d[i+1]) << 16 | Int(d[i+2]) << 8 | Int(d[i+3]) }
        let ppqn = max(1, Int(d[12]) << 8 | Int(d[13]))
        var pads = (1...4).map { PadPhrase(name: "Pad \($0)") }
        var repeatFlags = "0000", matchFlags = "0000"
        var p = 14, track = 0
        while p + 8 <= d.count {
            let isTrack = d[p] == 0x4D && d[p+1] == 0x54 && d[p+2] == 0x72 && d[p+3] == 0x6B
            let len = u32(p + 4), start = p + 8, end = min(d.count, start + len)
            p = start + len
            guard isTrack else { continue }
            defer { track += 1 }
            var i = start, tick = 0, running: UInt8 = 0, lastNote = 0
            func vlq() -> Int { var v = 0; while i < end { let b = d[i]; i += 1; v = (v << 7) | Int(b & 0x7F); if b < 0x80 { break } }; return clampVLQ(v) }
            let pad = track - 1
            while i < end {
                tick = Swift.min(tick &+ vlq(), 0x3FFF_FFFF)
                guard i < end else { break }
                let b = d[i]
                if b == 0xFF {
                    let type = d[i+1]; i += 2
                    let l = vlq(); let data = Array(d.slice(i, min(end, i + l))); i += l
                    let text = (String(bytes: data, encoding: .isoLatin1) ?? "")
                        .trimmingCharacters(in: .whitespaces.union(.controlCharacters).union(CharacterSet(charactersIn: "\0")))
                    if type == 0x01 && track == 0 {
                        if text.hasPrefix("RP") { repeatFlags = String(text.dropFirst(2)) }
                        else if text.hasPrefix("CM") { matchFlags = String(text.dropFirst(2)) }
                        else if text.hasPrefix("N"), let n = Int(String(text.dropFirst().prefix(1))), (1...4).contains(n) {
                            let nm = String(text.dropFirst(2)).trimmingCharacters(in: .whitespaces)
                            if !nm.isEmpty { pads[n - 1].name = nm }
                        }
                    }
                    if type == 0x2F {
                        if (0..<4).contains(pad) { pads[pad].length = max(tick, lastNote) }
                        break
                    }
                } else if b == 0xF0 || b == 0xF7 {
                    i += 1; i += vlq()
                } else {
                    if b & 0x80 != 0 { running = b; i += 1 }
                    let st = running & 0xF0, ch = running & 0x0F
                    guard (0..<4).contains(pad) else {
                        i += (st == 0xC0 || st == 0xD0) ? 1 : 2; continue
                    }
                    if st == 0xC0 { pads[pad].voice.program = d[i]; i += 1; continue }
                    if st == 0xD0 { i += 1; continue }
                    guard i + 1 < end else { break }
                    let a = d[i], v = d[i+1]; i += 2
                    if st == 0xB0 && a == 0 { pads[pad].voice.msb = v; continue }
                    if st == 0xB0 && a == 32 { pads[pad].voice.lsb = v; continue }
                    if [0x80, 0x90, 0xB0, 0xE0].contains(st) {
                        pads[pad].events.append(StyleEvent(tick: tick, ch: ch, status: st, d1: a, d2: v))
                        if st == 0x80 || st == 0x90 { lastNote = tick }
                    }
                }
            }
        }
        for k in 0..<4 {
            let r = Array(repeatFlags), c = Array(matchFlags)
            pads[k].repeats = k < r.count && r[k] == "1"
            pads[k].chordMatch = k < c.count && c[k] == "1"
            if pads[k].length <= 0 { pads[k].length = ppqn * 4 }
            // Repeating pads loop on whole beats.
            if pads[k].repeats { pads[k].length = ((pads[k].length + ppqn - 1) / ppqn) * ppqn }
        }
        var name = url.deletingPathExtension().lastPathComponent
        if name.uppercased().hasSuffix(".PAD") { name = String(name.dropLast(4)) }
        return PadBank(name: name, url: url, ppqn: ppqn, pads: pads)
    }
}

// MARK: - Player

final class PadPlayer {
    private let sound: SoundEngine
    private let lock = NSLock()
    private(set) var bank: PadBank?
    private var samplers: [AVAudioUnitSampler] = []
    private var pos: [Double?] = [nil, nil, nil, nil]          // tick position of each running pad
    private var idx = [0, 0, 0, 0]
    private var sounding: [[UInt8: UInt8]] = [[:], [:], [:], [:]]  // written note → played note
    private var _bpm = 120.0
    private var chord: Chord?
    private var running = false
    var level: Float = 0 { didSet { samplers.forEach { $0.masterGain = level } } }

    /// Which pads are playing (main queue).
    var onActive: ((Set<Int>) -> Void)?
    var meters: Meters?

    init(sound: SoundEngine) { self.sound = sound }

    var bpm: Double { get { lock.withLock { _bpm } } set { lock.withLock { _bpm = newValue } } }
    func setChord(_ c: Chord?) { lock.withLock { chord = c } }

    func load(_ b: PadBank) {
        stopAll()
        // Detach the old sounds under the lock so the play thread never sees them half-removed.
        let old = lock.withLock { () -> [AVAudioUnitSampler] in let o = samplers; samplers = []; bank = nil; return o }
        for s in old { sound.removeSampler(s) }
        var fresh: [AVAudioUnitSampler] = []
        let gsKits: Set<UInt8> = [0, 8, 16, 24, 25, 32, 40, 48]
        for p in b.pads {
            let s = sound.makeSampler()
            let drum = p.voice.isDrum
            let prog = drum ? (p.voice.msb == 127 && gsKits.contains(p.voice.program) ? p.voice.program : 0) : p.voice.program
            sound.loadInstrument(s, program: prog, percussion: drum)
            s.masterGain = level
            fresh.append(s)
        }
        lock.withLock { samplers = fresh; bank = b }
    }

    func unload() {
        stopAll()
        let old = lock.withLock { () -> [AVAudioUnitSampler] in let o = samplers; samplers = []; bank = nil; return o }
        for s in old { sound.removeSampler(s) }
    }

    /// Start a pad from the top (pressing a running pad restarts it).
    func trigger(_ k: Int) {
        lock.withLock {
            guard let b = bank, (0..<4).contains(k), !b.pads[k].isEmpty else { return }
            silence(k)
            pos[k] = 0; idx[k] = 0
        }
        let start = lock.withLock { () -> Bool in
            if running || pos.allSatisfy({ $0 == nil }) { return false }
            running = true; return true
        }
        if start {
            let t = Thread { [weak self] in self?.run() }
            t.qualityOfService = .userInteractive
            t.start()
        }
        publish()
    }

    func stop(_ k: Int) { lock.withLock { silence(k); pos[k] = nil }; publish() }
    func stopAll() { lock.withLock { for k in 0..<4 { silence(k); pos[k] = nil } }; publish() }

    private func publish() {
        let active = lock.withLock { Set((0..<4).filter { pos[$0] != nil }) }
        DispatchQueue.main.async { self.onActive?(active) }
    }

    private func silence(_ k: Int) {
        guard k < samplers.count else { return }
        for (_, n) in sounding[k] { samplers[k].stopNote(n, onChannel: 0) }
        sounding[k] = [:]
    }

    private func run() {
        var last = Date().timeIntervalSinceReferenceDate
        while true {
            let now = Date().timeIntervalSinceReferenceDate
            let dt = now - last; last = now
            var ended = false
            lock.lock()
            guard let b = bank, pos.contains(where: { $0 != nil }) else { running = false; lock.unlock(); break }
            let tps = _bpm * Double(b.ppqn) / 60
            for k in 0..<4 {
                guard var p = pos[k], k < samplers.count else { continue }
                let pad = b.pads[k]
                p += dt * tps
                while idx[k] < pad.events.count && Double(pad.events[idx[k]].tick) < p {
                    fire(pad.events[idx[k]], pad: pad, k: k)
                    idx[k] += 1
                }
                if p >= Double(pad.length) {
                    if pad.repeats { silence(k); p -= Double(pad.length); idx[k] = 0 }
                    else { silence(k); pos[k] = nil; ended = true; continue }
                }
                pos[k] = p
            }
            lock.unlock()
            if ended { publish() }
            Thread.sleep(forTimeInterval: 0.002)
        }
        publish()
    }

    private func fire(_ e: StyleEvent, pad: PadPhrase, k: Int) {
        let s = samplers[k]
        switch e.status {
        case 0x90 where e.d2 > 0:
            var n = Int(e.d1)
            if pad.voice.isDrum { n = Int(StylePlayer.drumMap[e.d1] ?? e.d1) }
            else if pad.chordMatch, let c = chord {
                n = PartRule(ntr: 0, ntt: 1, highKey: 7, rtr: 0, srcType: .maj7).transpose(n, to: c)
            }
            if let old = sounding[k][e.d1] { s.stopNote(old, onChannel: 0) }
            s.startNote(UInt8(n), withVelocity: StylePlayer.shape(e.d2), onChannel: 0)
            meters?.hit("pad\(k)", e.d2)
            sounding[k][e.d1] = UInt8(n)
        case 0x80, 0x90:
            if let n = sounding[k].removeValue(forKey: e.d1) { s.stopNote(n, onChannel: 0) }
        case 0xB0: s.sendController(e.d1, withValue: e.d2, onChannel: 0)
        case 0xE0: s.sendPitchBend(UInt16(e.d2) << 7 | UInt16(e.d1), onChannel: 0)
        default: break
        }
    }
}

enum PadLibrary {
    static var folder: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("EthioKeys/Pads", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }
    static func list() -> [URL] {
        ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension.lowercased() == "pad" }
            .sorted { $0.lastPathComponent.localizedCaseInsensitiveCompare($1.lastPathComponent) == .orderedAscending }
    }
    static func importFile(_ url: URL) throws -> URL {
        let dest = folder.appendingPathComponent(url.lastPathComponent)
        if dest.standardizedFileURL.path == url.standardizedFileURL.path { return dest }
        if FileManager.default.fileExists(atPath: dest.path) { try FileManager.default.removeItem(at: dest) }
        try FileManager.default.copyItem(at: url, to: dest)
        return dest
    }
}

enum SoundBankLibrary {
    static let extensions: Set<String> = ["sf2", "dls"]
    static var folder: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("EthioKeys/SoundFonts", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }
    static func list() -> [URL] {
        ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [])
            .filter { extensions.contains($0.pathExtension.lowercased()) }
            .sorted { $0.lastPathComponent.localizedCaseInsensitiveCompare($1.lastPathComponent) == .orderedAscending }
    }
    static func importFile(_ url: URL) throws -> URL {
        let dest = folder.appendingPathComponent(url.lastPathComponent)
        if dest.standardizedFileURL.path == url.standardizedFileURL.path { return dest }
        if FileManager.default.fileExists(atPath: dest.path) { try FileManager.default.removeItem(at: dest) }
        try FileManager.default.copyItem(at: url, to: dest)
        return dest
    }
}
