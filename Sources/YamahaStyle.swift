import Foundation
import AVFoundation

// MARK: - Yamaha style file (SFF1 / SFF2: .sty .prs .sst .bcs .pst)
//
// A Yamaha style is a Standard MIDI File whose single track is split into sections by marker
// events ("Intro A", "Main A", "Fill In AA", "Ending A", …), followed by a CASM chunk that says
// which source MIDI channel feeds which accompaniment part in each section.

struct StyleEvent {
    let tick: Int        // relative to the section start
    let ch: UInt8        // source channel 0-15
    let status: UInt8    // 0x80, 0x90, 0xB0, 0xE0
    let d1: UInt8
    let d2: UInt8
}

struct StyleSection {
    let name: String
    let length: Int
    let events: [StyleEvent]
    /// source channel -> (destination part channel, part name)
    let routes: [UInt8: (dest: UInt8, name: String)]
    /// How each source channel follows the played chord in this section.
    var rules: [UInt8: PartRule] = [:]
}

struct StyleVoice { var msb: UInt8 = 0; var lsb: UInt8 = 0; var program: UInt8 = 0
    var isDrum: Bool { msb == 126 || msb == 127 } }

enum StyleError: LocalizedError {
    case notMIDI, noSections
    var errorDescription: String? {
        switch self {
        case .notMIDI: return "This file is not a Yamaha style (no MIDI header found)."
        case .noSections: return "No style sections (Main A, Fill In…) were found in this file."
        }
    }
}

/// The 8 accompaniment parts, by destination channel 9-16 (0-based 8-15).
let stylePartNames: [UInt8: String] = [
    8: "Rhythm 1", 9: "Rhythm 2", 10: "Bass", 11: "Chord 1",
    12: "Chord 2", 13: "Pad", 14: "Phrase 1", 15: "Phrase 2",
]

final class YamahaStyle: Identifiable {
    let id = UUID()
    let name: String
    let url: URL
    let ppqn: Int
    let tempo: Double
    let beatsPerBar: Int
    let beatUnit: Int
    let sections: [String: StyleSection]
    let voices: [UInt8: StyleVoice]          // per source channel
    let setup: [StyleEvent]                  // controller setup from the SInt section
    let sourceChord: (root: UInt8, type: UInt8)

    var barTicks: Int { ppqn * 4 * beatsPerBar / max(1, beatUnit) }
    var beatTicks: Int { ppqn * 4 / max(1, beatUnit) }
    var meter: String { "\(beatsPerBar)/\(beatUnit)" }

    func has(_ s: String) -> Bool { sections[s] != nil }
    var mains: [String] { ["A", "B", "C", "D"].filter { has("Main \($0)") } }
    var intros: [String] { ["A", "B", "C", "D"].filter { has("Intro \($0)") } }
    var endings: [String] { ["A", "B", "C", "D"].filter { has("Ending \($0)") } }

    /// Source channels whose notes are actually played somewhere.
    var usedChannels: Set<UInt8> { Set(sections.values.flatMap { $0.routes.keys }) }

    private init(name: String, url: URL, ppqn: Int, tempo: Double, bpb: Int, unit: Int,
                 sections: [String: StyleSection], voices: [UInt8: StyleVoice], setup: [StyleEvent],
                 chord: (UInt8, UInt8)) {
        self.name = name; self.url = url; self.ppqn = ppqn; self.tempo = tempo
        self.beatsPerBar = bpb; self.beatUnit = unit; self.sections = sections
        self.voices = voices; self.setup = setup; self.sourceChord = chord
    }

    // MARK: Parsing

    static func load(_ url: URL) throws -> YamahaStyle {
        let d = SafeBytes(try Data(contentsOf: url))
        guard d.count > 14, d[0] == 0x4D, d[1] == 0x54, d[2] == 0x68, d[3] == 0x64 else { throw StyleError.notMIDI }
        func u32(_ i: Int) -> Int { Int(d[i]) << 24 | Int(d[i+1]) << 16 | Int(d[i+2]) << 8 | Int(d[i+3]) }
        func u16(_ i: Int) -> Int { Int(d[i]) << 8 | Int(d[i+1]) }
        let ppqn = max(1, u16(12))

        // Chunks
        var chunks: [(id: String, off: Int, len: Int)] = []
        var p = 0
        while p + 8 <= d.count {
            let id = String(bytes: d.slice(p, p+4), encoding: .isoLatin1) ?? ""
            let len = u32(p + 4)
            chunks.append((id, p + 8, min(len, d.count - p - 8)))
            p += 8 + len
        }

        // --- MIDI track(s) → absolute events + markers
        struct Abs { let tick: Int; let ch: UInt8; let st: UInt8; let d1: UInt8; let d2: UInt8 }
        var all: [Abs] = []
        var markers: [(Int, String)] = []
        var tempo = 120.0, bpb = 4, unit = 4
        var styleName = url.deletingPathExtension().lastPathComponent
        for c in chunks where c.id == "MTrk" {
            var i = c.off, tick = 0, running: UInt8 = 0
            let end = c.off + c.len
            func vlq() -> Int { var v = 0; while i < end { let b = d[i]; i += 1; v = (v << 7) | Int(b & 0x7F); if b < 0x80 { break } }; return clampVLQ(v) }
            while i < end {
                tick = Swift.min(tick &+ vlq(), 0x3FFF_FFFF)
                guard i < end else { break }
                let b = d[i]
                if b == 0xFF {
                    let type = d[i+1]; i += 2
                    let len = vlq(); let data = Array(d.slice(i, min(end, i+len))); i += len
                    switch type {
                    case 0x06: markers.append((tick, String(bytes: data, encoding: .isoLatin1) ?? ""))
                    case 0x51 where data.count == 3:
                        tempo = 60_000_000 / Double(Int(data[0]) << 16 | Int(data[1]) << 8 | Int(data[2]))
                    case 0x58 where data.count >= 2: bpb = Int(data[0]); unit = 1 << Int(data[1])
                    case 0x03:
                        let n = (String(bytes: data, encoding: .isoLatin1) ?? "").trimmingCharacters(in: .controlCharacters.union(.whitespaces))
                        if !n.isEmpty { styleName = n }
                    default: break
                    }
                    if type == 0x2F { break }
                } else if b == 0xF0 || b == 0xF7 {
                    i += 1; let len = vlq(); i += len
                } else {
                    if b & 0x80 != 0 { running = b; i += 1 }
                    let st = running & 0xF0, ch = running & 0x0F
                    if st == 0xC0 || st == 0xD0 {
                        all.append(Abs(tick: tick, ch: ch, st: st, d1: d[i], d2: 0)); i += 1
                    } else {
                        all.append(Abs(tick: tick, ch: ch, st: st, d1: d[i], d2: d[i+1])); i += 2
                    }
                }
            }
        }

        // --- CASM → per-section routing and source chord
        var routing: [String: [UInt8: (UInt8, String)]] = [:]
        var ruleRouting: [String: [UInt8: PartRule]] = [:]
        var chord: (UInt8, UInt8) = (0, 2)
        if let casm = chunks.first(where: { $0.id == "CASM" }) {
            var i = casm.off
            while i + 8 <= casm.off + casm.len {
                let id = String(bytes: d.slice(i, i+4), encoding: .isoLatin1) ?? ""; let len = u32(i + 4)
                if id == "CSEG" {
                    var j = i + 8, names: [String] = [], entries: [UInt8: (UInt8, String)] = [:]
                    var rules: [UInt8: PartRule] = [:]
                    while j + 8 <= i + 8 + len {
                        let sid = String(bytes: d.slice(j, j+4), encoding: .isoLatin1) ?? ""; let sl = u32(j + 4)
                        let body = Array(d.slice((j+8), min(d.count, j+8+sl)))
                        if sid == "Sdec" {
                            names = (String(bytes: body, encoding: .isoLatin1) ?? "").split(separator: ",")
                                .map { $0.trimmingCharacters(in: .whitespaces) }
                        } else if (sid == "Ctab" || sid == "Ctb2") && body.count >= 20 {
                            let partName = (String(bytes: body[1..<9], encoding: .isoLatin1) ?? "").trimmingCharacters(in: .whitespaces)
                            entries[body[0] & 0x0F] = (body[9] & 0x0F, partName)
                            chord = (body[18], body[19])
                            // Ctb2 (SFF2): 3 range blocks of 6 bytes from byte 22, use the middle one (28).
                            // Ctab (SFF1): one block at byte 20.  Block = NTR, NTT, high key, low, high, RTR.
                            let b = sid == "Ctb2" && body.count >= 34 ? 28 : 20
                            if body.count >= b + 6 {
                                var r = PartRule()
                                r.noteMute = UInt16(body[11]) << 8 | UInt16(body[12])
                                r.chordMute = body[13...17].reduce(UInt64(0)) { $0 << 8 | UInt64($1) }
                                r.srcRoot = Int(body[18] % 12)
                                r.srcType = ChordType(rawValue: Int(body[19])) ?? .maj7
                                r.ntr = body[b]; r.ntt = body[b + 1]; r.highKey = Int(body[b + 2] % 12)
                                r.low = Int(body[b + 3]); r.high = Int(body[b + 4]); r.rtr = body[b + 5]
                                if r.noteMute == 0 { r.noteMute = 0x0FFF }
                                if r.chordMute == 0 { r.chordMute = 0x07_FFFF_FFFF }
                                rules[body[0] & 0x0F] = r
                            }
                        }
                        j += 8 + sl
                    }
                    for n in names { routing[n] = entries; ruleRouting[n] = rules }
                }
                i += 8 + len
            }
        }

        // --- Sections from markers
        let sorted = markers.sorted { $0.0 < $1.0 }
        var sections: [String: StyleSection] = [:]
        var setupEnd = 0
        for (k, m) in sorted.enumerated() {
            let start = m.0, end = k + 1 < sorted.count ? sorted[k + 1].0 : (all.last?.tick ?? start) + 1
            let name = m.1.trimmingCharacters(in: .whitespacesAndNewlines.union(.controlCharacters))
            if name == "SInt" || name.hasPrefix("SFF") { setupEnd = max(setupEnd, end); continue }
            guard end > start else { continue }
            // Default routing when a section has no CASM entry: style channels 9-16 play as themselves.
            let routes: [UInt8: (dest: UInt8, name: String)] = (routing[name] ?? Dictionary(uniqueKeysWithValues:
                (8...15).map { (UInt8($0), (UInt8($0), stylePartNames[UInt8($0)] ?? "")) })).mapValues { (dest: $0.0, name: $0.1) }
            let evs = all.filter { $0.tick >= start && $0.tick < end && routes[$0.ch] != nil
                                   && [0x80, 0x90, 0xB0, 0xE0].contains($0.st)
                                   && !($0.st == 0xB0 && ($0.d1 == 0 || $0.d1 == 32)) }
                .map { StyleEvent(tick: $0.tick - start, ch: $0.ch, status: $0.st, d1: $0.d1, d2: $0.d2) }
            var sec = StyleSection(name: name, length: end - start, events: evs, routes: routes)
            for (src, r) in routes { sec.rules[src] = ruleRouting[name]?[src] ?? PartRule.fallback(dest: r.dest) }
            sections[name] = sec
        }
        guard sections.keys.contains(where: { $0.hasPrefix("Main") }) else { throw StyleError.noSections }

        // --- Voices. Yamaha styles reset every channel in the setup bar (SInt) and set the real
        // instrument at the start of each section, so take the bank/program that is in force when
        // each channel first sounds - preferring Main A, then B, C, D, then any other section.
        var voices: [UInt8: StyleVoice] = [:]
        var setup: [StyleEvent] = []
        var cur: [UInt8: StyleVoice] = [:]
        var firstIn: [String: [UInt8: StyleVoice]] = [:]
        var mi = -1
        for e in all {
            while mi + 1 < sorted.count && sorted[mi + 1].0 <= e.tick { mi += 1 }
            let sec = mi >= 0 ? sorted[mi].1.trimmingCharacters(in: .whitespacesAndNewlines.union(.controlCharacters)) : ""
            switch e.st {
            case 0xB0 where e.d1 == 0: cur[e.ch, default: StyleVoice()].msb = e.d2
            case 0xB0 where e.d1 == 32: cur[e.ch, default: StyleVoice()].lsb = e.d2
            case 0xC0: cur[e.ch, default: StyleVoice()].program = e.d1
            case 0x90 where e.d2 > 0:
                if firstIn[sec]?[e.ch] == nil { firstIn[sec, default: [:]][e.ch] = cur[e.ch] ?? StyleVoice() }
            default: break
            }
            if e.tick < setupEnd && e.st == 0xB0 && [7, 10, 11, 91, 93].contains(e.d1) {
                setup.append(StyleEvent(tick: 0, ch: e.ch, status: 0xB0, d1: e.d1, d2: e.d2))
            }
        }
        let order = ["Main A", "Main B", "Main C", "Main D"] + firstIn.keys.sorted()
        for name in order { for (ch, v) in firstIn[name] ?? [:] where voices[ch] == nil { voices[ch] = v } }
        for (ch, v) in cur where voices[ch] == nil { voices[ch] = v }
        return YamahaStyle(name: styleName, url: url, ppqn: ppqn, tempo: tempo, bpb: max(1, bpb), unit: max(1, unit),
                           sections: sections, voices: voices, setup: setup, chord: chord)
    }
}

// MARK: - Style player (arranger engine for imported styles)

final class StylePlayer {
    private let sound: SoundEngine
    private let lock = NSLock()
    private(set) var style: YamahaStyle?
    private var samplers: [UInt8: AVAudioUnitSampler] = [:]

    // Playback state (guarded by lock)
    private var current = ""            // section playing
    private var after = ""              // section to go to when a fill/intro ends
    private var pos: Double = 0         // tick position in current section
    private var evIndex = 0
    private var mainLetter = "A"
    private var pendingAtBar: (() -> Void)?
    private var _bpm: Double = 120
    private var muted: Set<UInt8> = []  // destination parts
    private var keyShift = 0
    private var sounding: [UInt16: (sampler: UInt8, note: UInt8)] = [:]
    /// Melodic notes currently sounding, so they can follow a chord change.
    private var held: [UInt16: (orig: Int, vel: UInt8, rule: PartRule, dest: UInt8)] = [:]
    private var chord: Chord?
    /// Suggested reverb (wet %) from the style's reverb sends, read by the model after loading.
    private(set) var styleReverb: Double?

    /// Yamaha kit notes the macOS GS kit doesn't have → closest GS sound.
    static let drumMap: [UInt8: UInt8] = [
        13: 86, 14: 87, 15: 27, 16: 28, 17: 29, 18: 30, 19: 39, 20: 37, 21: 33, 22: 34, 23: 37, 24: 37,
        25: 38, 26: 38, 27: 38, 28: 38, 29: 38, 30: 85, 31: 38, 32: 31, 33: 35, 34: 37,
    ]
    /// Gentle lift for soft notes: the Mac sounds get thin at low velocity.
    static func shape(_ v: UInt8) -> UInt8 { UInt8(max(1, min(127, (pow(Double(v) / 127, 0.82) * 127).rounded()))) }
    private var thread: Thread?
    private(set) var isRunning = false

    /// (section name, main letter, is fill/intro/ending, beat index in bar) on main queue
    var onState: ((String, String, Bool, Int) -> Void)?
    var onEnded: (() -> Void)?
    var meters: Meters?

    init(sound: SoundEngine) { self.sound = sound }

    var bpm: Double { get { lock.withLock { _bpm } } set { lock.withLock { _bpm = newValue } } }
    var currentMain: String { lock.withLock { mainLetter } }

    // MARK: Loading

    func load(_ s: YamahaStyle) {
        styleReverb = nil
        stop()
        for (_, smp) in samplers { sound.removeSampler(smp) }
        samplers = [:]
        for ch in s.usedChannels.sorted() {
            let smp = sound.makeSampler()
            let v = s.voices[ch] ?? StyleVoice(msb: ch == 8 || ch == 9 ? 127 : 0, lsb: 0, program: 0)
            // Yamaha kit numbers → nearest macOS GS kit (unknown kits fall back to Standard)
            let gsKits: Set<UInt8> = [0, 8, 16, 24, 25, 32, 40, 48]
            // Yamaha MSB 126 kits are world/percussion kits, not sound effects: use a real kit.
            let prog = v.isDrum ? (gsKits.contains(v.program) && v.msb == 127 ? v.program : 0) : v.program
            sound.loadInstrument(smp, program: prog, percussion: v.isDrum)
            samplers[ch] = smp
        }
        // The style's own mix: volume / pan / expression per part, reverb amount overall.
        var sends: [Double] = []
        for e in s.setup {
            guard let smp = samplers[e.ch] else { continue }
            smp.sendController(e.d1, withValue: e.d2, onChannel: 0)
            if e.d1 == 10 { smp.pan = Float(Int(e.d2) - 64) / 64 }
            if e.d1 == 91 { sends.append(Double(e.d2)) }
        }
        if !sends.isEmpty { styleReverb = 12 + sends.reduce(0, +) / Double(sends.count) / 127 * 26 }
        lock.withLock { style = s; _bpm = s.tempo; mainLetter = s.mains.first ?? "A"; muted = []; chord = nil; held = [:] }
    }

    func unload() {
        stop()
        for (_, smp) in samplers { sound.removeSampler(smp) }
        samplers = [:]
        lock.withLock { style = nil }
    }

    func voice(forPart dest: UInt8) -> (channel: UInt8, voice: StyleVoice)? {
        guard let s = style else { return nil }
        let main = s.sections["Main \(currentMain)"] ?? s.sections.values.first
        guard let src = main?.routes.first(where: { $0.value.dest == dest })?.key else { return nil }
        return (src, s.voices[src] ?? StyleVoice())
    }

    func setVoice(part dest: UInt8, program: UInt8) {
        guard let s = style else { return }
        for (src, _) in s.sections.values.flatMap({ $0.routes }).filter({ $0.value.dest == dest }) {
            if let smp = samplers[src], !(s.voices[src]?.isDrum ?? false) {
                sound.loadInstrument(smp, program: program, percussion: false)
            }
        }
    }

    /// Source channels that feed a destination part in any section.
    func sources(forPart dest: UInt8) -> Set<UInt8> {
        guard let s = style else { return [] }
        return Set(s.sections.values.flatMap { $0.routes.filter { $0.value.dest == dest }.map { $0.key } })
    }
    var presentParts: Set<UInt8> {
        guard let s = style else { return [] }
        return Set(s.sections.values.flatMap { $0.routes.values.map { $0.dest } })
    }
    func setGain(part dest: UInt8, _ dB: Float) {
        for src in sources(forPart: dest) { samplers[src]?.masterGain = dB }
    }

    /// The chord the accompaniment follows (nil = play as written, moved by the accompaniment key).
    func setChord(_ c: Chord?) {
        lock.withLock {
            guard c != chord else { return }
            chord = c
            guard let c else { return }
            // Notes already ringing follow the new chord the way the style asks (RTR rule).
            for (key, h) in held {
                guard let s = sounding[key], let smp = samplers[s.sampler] else { held[key] = nil; continue }
                smp.stopNote(s.note, onChannel: 0)
                sounding[key] = nil
                switch h.rule.rtr {
                case 0, 5:                                    // stop
                    held[key] = nil
                default:
                    guard h.rule.plays(c), !muted.contains(h.dest) else { held[key] = nil; continue }
                    var n = h.rule.transpose(h.orig, to: c)
                    if h.rule.rtr == 2 || h.rule.rtr == 4 { n = h.rule.rootNote(near: n, chord: c) }
                    let vel = h.rule.rtr <= 2 ? UInt8(max(1, Int(h.vel) * 4 / 5)) : h.vel
                    smp.startNote(UInt8(n), withVelocity: vel, onChannel: 0)
                    sounding[key] = (s.sampler, UInt8(n))
                }
            }
        }
    }

    func setMuted(_ dest: UInt8, _ on: Bool) {
        lock.withLock { if on { muted.insert(dest) } else { muted.remove(dest) } }
        if on { silence(part: dest) }
    }
    func isMuted(_ dest: UInt8) -> Bool { lock.withLock { muted.contains(dest) } }
    func setKeyShift(_ k: Int) { lock.withLock { keyShift = k } }

    // MARK: Transport

    func start(intro: Bool) {
        guard let s = style, !isRunning else { return }
        lock.withLock {
            let main = "Main \(mainLetter)"
            if intro, let l = s.intros.first(where: { $0 == mainLetter }) ?? s.intros.first {
                jump(to: "Intro \(l)", offset: 0); after = main
            } else { jump(to: main, offset: 0); after = main }
            pendingAtBar = nil
        }
        isRunning = true
        let t = Thread { [weak self] in self?.run() }
        t.qualityOfService = .userInteractive
        thread = t; t.start()
    }

    func stop() {
        guard isRunning else { return }
        isRunning = false
        thread?.cancel(); thread = nil
        allOff()
        DispatchQueue.main.async { self.onState?("", self.currentMain, false, -1) }
    }

    /// Fill 1 = this Main's own fill; Fill 2 = the break fill (Fill In BA) when the style has one.
    func fill(_ kind: Int) {
        lock.withLock {
            guard let s = style, current.hasPrefix("Main") || current.hasPrefix("Fill") else { return }
            // Fill 1 = this Main's own fill; Fill 2 = the break. Missing ones fall back to any fill.
            let own = "Fill In \(mainLetter)\(mainLetter)"
            let prefs = kind == 2 ? ["Fill In BA", own] : [own, "Fill In BA"]
            let anyFill = s.sections.keys.filter { $0.hasPrefix("Fill In") }.sorted()
            guard let name = (prefs + anyFill).first(where: { s.has($0) }) else { return }
            enterFill(name, then: "Main \(mainLetter)")
        }
    }

    /// Switch to another Main. While playing, the destination's fill leads into it.
    func selectMain(_ letter: String) {
        lock.withLock {
            guard let s = style, s.has("Main \(letter)") else { return }
            mainLetter = letter
            guard isRunning else { return }
            if s.has("Fill In \(letter)\(letter)") && (current.hasPrefix("Main") || current.hasPrefix("Fill")) {
                enterFill("Fill In \(letter)\(letter)", then: "Main \(letter)")
            } else {
                pendingAtBar = { [weak self] in self?.jump(to: "Main \(letter)", offset: 0) }
            }
        }
    }

    func ending() {
        lock.withLock {
            guard let s = style, isRunning else { return }
            let e = s.endings.first(where: { $0 == mainLetter }) ?? s.endings.first
            pendingAtBar = { [weak self] in
                guard let self else { return }
                if let e { self.jump(to: "Ending \(e)", offset: 0); self.after = "" }
                else { self.after = ""; self.current = "__stop" }
            }
        }
    }

    // MARK: Internals (call with lock held)

    private func enterFill(_ name: String, then next: String) {
        guard let s = style, let f = s.sections[name] else { return }
        let inBar = Int(pos) % s.barTicks
        jump(to: name, offset: min(inBar, max(0, f.length - 1)))
        after = next
    }

    private func jump(to name: String, offset: Int) {
        guard let s = style, let sec = s.sections[name] else { return }
        if !current.isEmpty && current != name { allOffLocked(keepDrums: true) }
        current = name
        pos = Double(offset)
        evIndex = sec.events.firstIndex(where: { $0.tick >= offset }) ?? sec.events.count
    }

    private func run() {
        var last = Date().timeIntervalSinceReferenceDate
        var lastBeat = -1
        while isRunning && !Thread.current.isCancelled {
            let now = Date().timeIntervalSinceReferenceDate
            let dt = now - last; last = now
            lock.lock()
            guard let s = style else { lock.unlock(); break }
            let tickPerSec = _bpm * Double(s.ppqn) / 60
            let oldPos = pos
            pos += dt * tickPerSec

            // Bar-boundary actions (ending / main change without fill)
            if pendingAtBar != nil, Int(oldPos) / s.barTicks != Int(pos) / s.barTicks {
                let action = pendingAtBar; pendingAtBar = nil
                action?()
            }
            if current == "__stop" { lock.unlock(); finish(); return }

            guard let sec = s.sections[current] else { lock.unlock(); break }
            while evIndex < sec.events.count && Double(sec.events[evIndex].tick) < pos {
                fire(sec.events[evIndex], section: sec)
                evIndex += 1
            }
            if pos >= Double(sec.length) {
                let over = pos - Double(sec.length)
                if current.hasPrefix("Main") {
                    jump(to: current, offset: 0)                 // loop the main
                } else if current.hasPrefix("Ending") || after.isEmpty {
                    lock.unlock(); finish(); return
                } else {
                    jump(to: after, offset: 0)                   // fill / intro → main
                }
                pos = over
            }
            let beat = Int(pos) / s.beatTicks
            let name = current, letter = mainLetter
            let isSpecial = !current.hasPrefix("Main")
            lock.unlock()
            if beat != lastBeat {
                lastBeat = beat
                DispatchQueue.main.async { self.onState?(name, letter, isSpecial, beat % max(1, s.beatsPerBar)) }
            }
            Thread.sleep(forTimeInterval: 0.002)
        }
    }

    private func finish() {
        isRunning = false
        allOff()
        DispatchQueue.main.async { self.onState?("", self.currentMain, false, -1); self.onEnded?() }
    }

    private func fire(_ e: StyleEvent, section sec: StyleSection) {
        guard let smp = samplers[e.ch], let dest = sec.routes[e.ch]?.dest else { return }
        let drum = style?.voices[e.ch]?.isDrum ?? (dest == 8 || dest == 9)
        let key = UInt16(e.ch) << 8 | UInt16(e.d1)
        switch e.status {
        case 0x90 where e.d2 > 0:
            guard !muted.contains(dest) else { return }
            let rule = sec.rules[e.ch] ?? PartRule.fallback(dest: dest)
            var n = Int(e.d1)
            if drum, let m = Self.drumMap[e.d1] { n = Int(m) }
            if !drum {
                if let c = chord {
                    guard rule.plays(c) else { return }               // style says: silent for this chord
                    n = rule.transpose(n, to: c)
                } else { n += keyShift }
            }
            guard (0...127).contains(n) else { return }
            if let old = sounding[key] { smp.stopNote(old.note, onChannel: 0) }
            smp.startNote(UInt8(n), withVelocity: Self.shape(e.d2), onChannel: 0)
            meters?.hit("part\(dest)", e.d2)
            sounding[key] = (e.ch, UInt8(n))
            if !drum && !rule.bypass { held[key] = (Int(e.d1), e.d2, rule, dest) }
        case 0x80, 0x90:
            held[key] = nil
            if let s = sounding.removeValue(forKey: key) { smp.stopNote(s.note, onChannel: 0) }
        case 0xB0:
            smp.sendController(e.d1, withValue: e.d2, onChannel: 0)
        case 0xE0:
            smp.sendPitchBend(UInt16(e.d2) << 7 | UInt16(e.d1), onChannel: 0)
        default: break
        }
    }

    private func silence(part dest: UInt8) {
        lock.withLock {
            guard let s = style else { return }
            let srcs = Set(s.sections.values.flatMap { $0.routes.filter { $0.value.dest == dest }.map { $0.key } })
            for (k, v) in sounding where srcs.contains(v.sampler) {
                samplers[v.sampler]?.stopNote(v.note, onChannel: 0); sounding[k] = nil; held[k] = nil
            }
        }
    }

    private func allOffLocked(keepDrums: Bool) {
        held = [:]
        for (k, v) in sounding {
            if keepDrums, style?.voices[v.sampler]?.isDrum ?? false { continue }
            samplers[v.sampler]?.stopNote(v.note, onChannel: 0); sounding[k] = nil
        }
    }

    private func allOff() {
        lock.withLock {
            allOffLocked(keepDrums: false)
            for (_, smp) in samplers {
                smp.sendController(123, withValue: 0, onChannel: 0)
                smp.sendPitchBend(8192, onChannel: 0)
            }
            current = ""
        }
    }
}

// MARK: - Style library (copies imported files into Application Support)

enum StyleLibrary {
    static let extensions: Set<String> = ["sty", "prs", "sst", "bcs", "pst", "sff"]

    static var folder: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("EthioKeys/Styles", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static func list() -> [URL] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return files.filter { extensions.contains($0.pathExtension.lowercased()) }
            .sorted { $0.lastPathComponent.localizedCaseInsensitiveCompare($1.lastPathComponent) == .orderedAscending }
    }

    /// Copies a file into the library (keeps the original untouched). Returns the library copy.
    static func importFile(_ url: URL) throws -> URL {
        let dest = folder.appendingPathComponent(url.lastPathComponent)
        if dest.standardizedFileURL.path == url.standardizedFileURL.path { return dest }   // already in the library
        if FileManager.default.fileExists(atPath: dest.path) { try FileManager.default.removeItem(at: dest) }
        try FileManager.default.copyItem(at: url, to: dest)
        return dest
    }
}
