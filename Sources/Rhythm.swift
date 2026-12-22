import Foundation

/// One arranger style with a Main A and Main B variation.
/// Pattern letters: 'x' accent, 'o' normal, '.' ghost, anything else = rest.
struct RhythmStyle: Identifiable, Hashable {
    let name: String
    let group: String
    let meter: String
    let steps: Int          // steps per bar
    let stepsPerBeat: Int   // tempo counts these beats
    let bpm: Double
    let a: [Track]
    let b: [Track]
    let usesKebero: Bool
    var id: String { name }

    struct Track: Hashable { let note: UInt8; let pattern: [UInt8] }

    init(_ name: String, _ group: String, _ meter: String, steps: Int, perBeat: Int, bpm: Double,
         a: [(UInt8, String)], b: [(UInt8, String)] = []) {
        self.name = name; self.group = group; self.meter = meter
        self.steps = steps; self.stepsPerBeat = perBeat; self.bpm = bpm
        func track(_ note: UInt8, _ p: String) -> Track {
            let g = RhythmStyle.mix[note] ?? 1.0
            var v: [UInt8] = p.map { c -> UInt8 in
                let base: Double = c == "x" ? 116 : c == "o" ? 88 : c == "." ? 50 : 0
                return base == 0 ? 0 : UInt8(max(1, min(127, base * g)))
            }
            if v.count < steps { v += Array(repeating: 0, count: steps - v.count) }
            return Track(note: note, pattern: Array(v.prefix(steps)))
        }
        let aTracks = a.map { track($0.0, $0.1) }
        // Main B = Main A with the same-note tracks replaced and new tracks added.
        var bTracks = aTracks
        for (note, p) in b {
            let t = track(note, p)
            if let i = bTracks.firstIndex(where: { $0.note == note }) { bTracks[i] = t } else { bTracks.append(t) }
        }
        self.a = aTracks
        self.b = bTracks.filter { $0.pattern.contains { $0 > 0 } }
        self.usesKebero = a.contains { [62, 63, 64].contains($0.0) }
    }

    /// Level of each sound relative to kick / kebero, so time-keepers don't crowd the groove.
    static let mix: [UInt8: Double] = [
        42: 0.68, 44: 0.68, 46: 0.78, 51: 0.72, 53: 0.78, 54: 0.62, 70: 0.6, 69: 0.6,
        56: 0.66, 39: 0.88, 37: 0.85, 63: 0.92, 62: 0.95, 64: 1.0, 36: 1.0, 38: 0.95,
    ]

    func hits(step: Int, variation: Int) -> [(UInt8, UInt8)] {
        (variation == 0 ? a : b).compactMap { $0.pattern[step] > 0 ? ($0.note, $0.pattern[step]) : nil }
    }

    /// Fill 1 = kebero roll (Ethiopian styles) or snare roll; Fill 2 = tom run.
    func fillHits(kind: Int, step: Int, start: Int) -> [(UInt8, UInt8)] {
        let n = max(1, steps - start), r = step - start
        let frac = Double(r) / Double(n)
        let rise = UInt8(min(127, 64 + Int(58 * frac)))
        var out: [(UInt8, UInt8)] = []
        let onBeat = step % stepsPerBeat == 0
        if kind == 1 && usesKebero {
            let seq: [UInt8] = [63, 62, 63, 64, 62, 64]
            out.append((seq[r % seq.count], rise))
            if onBeat { out.append((36, 96)) }
            if r == n - 1 { out.append((39, 110)) }
        } else if kind == 1 {
            out.append((38, r % 2 == 0 ? rise : rise / 2 + 20))
            if onBeat { out.append((36, 96)) }
        } else {
            let toms: [UInt8] = [50, 48, 47, 45, 43, 41]
            out.append((toms[min(toms.count - 1, Int(frac * Double(toms.count)))], onBeat ? 120 : rise))
            if onBeat { out.append((36, 100)) }
            if r == n - 1 { out.append((38, 120)) }
        }
        return out
    }
}

// GM drum notes used below
private let K: UInt8 = 36, S: UInt8 = 38, RIM: UInt8 = 37, CL: UInt8 = 39, HH: UInt8 = 42, PH: UInt8 = 44
private let OH: UInt8 = 46, RD: UInt8 = 51, BELL: UInt8 = 53, CR: UInt8 = 49, TB: UInt8 = 54, CB: UInt8 = 56
private let KH: UInt8 = 63  // kebero open (high conga)
private let KS: UInt8 = 62  // kebero slap (muted conga)
private let KL: UInt8 = 64  // kebero low (low conga)
private let SH: UInt8 = 70, CAB: UInt8 = 69

// 6/8 bars use a 12-step 16th grid: eighths at 0 2 4 6 8 10, dotted-quarter beats at 0 and 6.
// 12/8 bars use 12 eighth-note steps, beats at 0 3 6 9. 4/4 bars are 16 sixteenths.
enum Rhythms {
    static let off = "------------"     // use in Main B to drop a sound
    static let off16 = "----------------"

    static let all: [RhythmStyle] = [
        // ───────────── Amhara / Highland ─────────────
        .init("Chikchika", "Ethiopian · Amhara", "6/8", steps: 12, perBeat: 6, bpm: 108,
              a: [(K, "x-------o---"), (CL, "------x-----"), (SH, "o-.-.-o-.-.-"),
                  (KL, "x-----x-----"), (KS, "----o-----o-")],
              b: [(SH, off), (TB, "o-o-o-o-o-o-"), (KH, "--o-----o---")]),
        .init("Eskista", "Ethiopian · Amhara", "6/8", steps: 12, perBeat: 6, bpm: 122,
              a: [(K, "x-----x-----"), (CL, "----x-----x-"), (HH, "o-.-.-o-.-.-"),
                  (KL, "x-----x-----"), (KS, "--o-----o---")],
              b: [(HH, off), (TB, "o-o-o-o-o-o-"), (K, "x-----x---o-")]),
        .init("Gonderigna", "Ethiopian · Amhara", "6/8", steps: 12, perBeat: 6, bpm: 112,
              a: [(K, "x-----x---o-"), (CL, "------x-----"), (HH, "o-.-.-o-.-.-"),
                  (KL, "x--o--x-----"), (KS, "----o-----o-")],
              b: [(CL, "---o--x---o-"), (HH, off), (TB, "o-o-o-o-o-o-")]),
        .init("Gojjamigna", "Ethiopian · Amhara", "6/8", steps: 12, perBeat: 6, bpm: 128,
              a: [(K, "x-----x-----"), (CL, "--x-----x---"), (SH, "o-.-.-o-.-.-"),
                  (KL, "x-----x--o--"), (KS, "----o-----o-")],
              b: [(CL, "--x-o---x-o-"), (SH, off), (TB, "o-o-o-o-o-o-")]),
        .init("Wollo · Ambassel", "Ethiopian · Amhara", "6/8", steps: 12, perBeat: 6, bpm: 72,
              a: [(K, "x-----o-----"), (RIM, "------x-----"), (SH, "o-.-.-o-.-.-"),
                  (KL, "x---------o-"), (KS, "----o-------")],
              b: [(RIM, off), (S, "------x-----"), (SH, off), (RD, "o-.-.-o-.-.-")]),
        .init("Bati Slow", "Ethiopian · Amhara", "12/8", steps: 12, perBeat: 3, bpm: 64,
              a: [(K, "x-----x-----"), (S, "---x-----x--"), (HH, "o..o..o..o.."),
                  (KS, "--o-----o---")],
              b: [(HH, off), (RD, "o..o..o..o.."), (KL, "x-----x-----"), (S, "---x-----x-.")]),
        .init("Tizita Ballad", "Ethiopian · Amhara", "12/8", steps: 12, perBeat: 3, bpm: 58,
              a: [(K, "x-----x-o---"), (RIM, "---x-----x--"), (HH, "o..o..o..o..")],
              b: [(RIM, off), (S, "---x-----x--"), (HH, off), (RD, "o..o..o..o..")]),
        .init("Tizita Pop", "Ethiopian · Amhara", "4/4", steps: 16, perBeat: 4, bpm: 70,
              a: [(K, "x-------x-x-----"), (RIM, "----x-------x---"), (HH, "o-.-o-.-o-.-o-.-")],
              b: [(RIM, off16), (S, "----x-------x---"), (HH, "o-o-o-o-o-o-o-o-"), (OH, "--------------o-")]),
        .init("Mezmur (church)", "Ethiopian · Amhara", "6/8", steps: 12, perBeat: 6, bpm: 84,
              a: [(KL, "x-----x-----"), (KS, "----o-----o-"), (KH, "--o-----o---"), (TB, "o-----o-----")],
              b: [(CL, "------x-----"), (TB, "o-.-.-o-.-.-"), (K, "x-----x-----")]),

        // ───────────── South ─────────────
        .init("Guragigna", "Ethiopian · South", "6/8", steps: 12, perBeat: 6, bpm: 136,
              a: [(K, "x-----x-----"), (CL, "x-x---x-x---"), (KL, "x-----x-----"), (KS, "----o-----o-")],
              b: [(TB, "o-o-o-o-o-o-"), (CL, "x-x-o-x-x-o-")]),
        .init("Wolaitigna", "Ethiopian · South", "4/4", steps: 16, perBeat: 4, bpm: 126,
              a: [(K, "x---x---x---x---"), (S, "----x-------x---"), (HH, "--o---o---o---o-"),
                  (KL, "x-----x---x-----"), (KS, "---o-----o------")],
              b: [(HH, off16), (OH, "--o---o---o---o-"), (CL, "----x-------x---")]),
        .init("Sidamigna", "Ethiopian · South", "4/4", steps: 16, perBeat: 4, bpm: 118,
              a: [(K, "x-----x-x-------"), (CL, "----x-------x---"), (SH, "o-.-o-.-o-.-o-.-"),
                  (KL, "x--x----x--x----")],
              b: [(SH, off16), (TB, "o-o-o-o-o-o-o-o-"), (KS, "------o-------o-")]),

        // ───────────── North ─────────────
        .init("Tigrigna", "Ethiopian · North", "6/8", steps: 12, perBeat: 6, bpm: 92,
              a: [(K, "x-----x--o--"), (CL, "----x-----x-"), (SH, "o-.-.-o-.-.-"),
                  (KL, "x-----x-----"), (KS, "--o-----o---")],
              b: [(SH, off), (TB, "o-o-o-o-o-o-"), (OH, "-----------o")]),
        .init("Raya", "Ethiopian · North", "6/8", steps: 12, perBeat: 6, bpm: 140,
              a: [(K, "x-----x-----"), (CL, "---x-----x--"), (HH, "o-o-o-o-o-o-"), (KL, "x--x--x--x--")],
              b: [(HH, off), (TB, "o-o-o-o-o-o-"), (CL, "---x--x--x--")]),
        .init("Afarigna", "Ethiopian · North", "4/4", steps: 16, perBeat: 4, bpm: 132,
              a: [(K, "x---x---x---x---"), (CL, "--x---x---x---x-"), (KL, "x-------x-------"),
                  (TB, "o-.-o-.-o-.-o-.-")],
              b: [(CL, "--x-x-x---x-x-x-"), (KS, "---o---o---o---o")]),

        // ───────────── Oromo & East ─────────────
        .init("Oromigna", "Ethiopian · Oromo & East", "6/8", steps: 12, perBeat: 6, bpm: 104,
              a: [(K, "x-----x-----"), (CL, "---x-----x--"), (KL, "x-----x--o--"), (KS, "--o-----o---"),
                  (SH, "o-.-.-o-.-.-")],
              b: [(CL, "---x-x---x-x"), (SH, off), (TB, "o-o-o-o-o-o-")]),
        .init("Hararge", "Ethiopian · Oromo & East", "4/4", steps: 16, perBeat: 4, bpm: 128,
              a: [(K, "x---x---x---x---"), (CL, "----x-------x---"), (HH, "--o---o---o---o-"),
                  (KL, "x--x--x---------"), (KS, "----------o-o---")],
              b: [(HH, off16), (OH, "--o---o---o---o-"), (CL, "----x--x----x---")]),
        .init("Somali Dhaanto", "Ethiopian · Oromo & East", "4/4", steps: 16, perBeat: 4, bpm: 96,
              a: [(K, "x-----x---x-----"), (CL, "----x-------x---"), (HH, "o-.-o-.-o-.-o-.-"),
                  (KH, "------o-------o-")],
              b: [(CL, "----x--x----x---"), (HH, "o-o-o-o-o-o-o-o-"), (KL, "x-----x---x-----")]),

        // ───────────── Ethio-Jazz & modern ─────────────
        .init("Ethio-Jazz 6/8", "Ethiopian · Jazz & Modern", "12/8", steps: 12, perBeat: 3, bpm: 100,
              a: [(CB, "x-x-xx-x-x-x"), (K, "x-----x-----"), (RIM, "---o-----o--"),
                  (KS, "--o-----o---"), (KL, "-----o-----o")],
              b: [(RIM, off), (S, "---x-----x--"), (RD, "o..o..o..o..")]),
        .init("Ethio-Funk", "Ethiopian · Jazz & Modern", "4/4", steps: 16, perBeat: 4, bpm: 96,
              a: [(K, "x--o--x---o-----"), (S, "----x--.----x---"), (HH, "o.o.o.o.o.o.o.o."),
                  (KH, "--o-----o---o---")],
              b: [(OH, "------o-------o-"), (KL, "------------o-o-")]),
        .init("Ethio-Reggae", "Ethiopian · Jazz & Modern", "4/4", steps: 16, perBeat: 4, bpm: 78,
              a: [(K, "--------x-------"), (RIM, "--------x-------"), (HH, "--o---o---o---o-")],
              b: [(K, "x-------x-------"), (RIM, off16), (S, "--------x-------"), (SH, "o-.-o-.-o-.-o-.-")]),

        // ───────────── Other styles ─────────────
        .init("Pop", "World & Western", "4/4", steps: 16, perBeat: 4, bpm: 100,
              a: [(K, "x-------x-o-----"), (S, "----x-------x---"), (HH, "o-.-o-.-o-.-o-.-")],
              b: [(K, "x--o----x-o-----"), (HH, "o-o-o-o-o-o-o-o-"), (OH, "--------------o-")]),
        .init("Rock", "World & Western", "4/4", steps: 16, perBeat: 4, bpm: 112,
              a: [(K, "x-----x-x-------"), (S, "----x-------x---"), (HH, "o-o-o-o-o-o-o-o-")],
              b: [(RD, "o-o-o-o-o-o-o-o-"), (HH, off16), (K, "x-----x-x-o-----")]),
        .init("Afrobeat", "World & Western", "4/4", steps: 16, perBeat: 4, bpm: 104,
              a: [(K, "x-----x---x-----"), (S, "----x-------x-.-"), (HH, "o.o.o.o.o.o.o.o."), (CB, "x--x--x---x-x---")],
              b: [(OH, "--o-------o-----"), (KS, "-o---o---o---o--")]),
        .init("Reggae One Drop", "World & Western", "4/4", steps: 16, perBeat: 4, bpm: 74,
              a: [(K, "--------x-------"), (RIM, "--------x-------"), (HH, "--o---o---o---o-")],
              b: [(HH, "-.o--.o--.o--.o-")]),
        .init("Bossa Nova", "World & Western", "4/4", steps: 16, perBeat: 4, bpm: 120,
              a: [(K, "x--ox--ox--ox--o"), (RIM, "x--x--x---x--x--"), (HH, "o.o.o.o.o.o.o.o.")],
              b: [(RD, "o.o.o.o.o.o.o.o."), (HH, off16)]),
        .init("Waltz", "World & Western", "3/4", steps: 12, perBeat: 4, bpm: 132,
              a: [(K, "x-----------"), (HH, "----o---o---")],
              b: [(HH, off), (OH, "----o---o---"), (S, "----.---.---")]),
    ]

    static let groups: [String] = {
        var seen: [String] = []
        for s in all where !seen.contains(s.group) { seen.append(s.group) }
        return seen
    }()
}

/// Arranger-style step sequencer on its own thread: Main A/B, two fills, ending.
final class Sequencer {
    private let lock = NSLock()
    private var _style: RhythmStyle = Rhythms.all[0]
    private var _bpm: Double = 108
    private var variation = 0
    private var pendingVariation: Int?
    private var pendingFill: (kind: Int, switchVar: Bool, ending: Bool)?
    private var activeFill: Int?
    private var fillStart = 0
    private var fillSwitch = false
    private var endingActive = false
    private var crashNext = false
    private var thread: Thread?
    private(set) var isRunning = false

    /// UI updates (main queue): step, variation, active fill kind (0 = none), variation we're heading to
    var onStep: ((Int, Int, Int, Int?) -> Void)?
    /// Called on main queue when an Ending has finished and the rhythm stopped itself.
    var onEnded: (() -> Void)?
    /// note, velocity — called from the sequencer thread
    var trigger: ((UInt8, UInt8) -> Void)?

    var style: RhythmStyle {
        get { lock.withLock { _style } }
        set { lock.withLock { _style = newValue } }
    }
    var bpm: Double {
        get { lock.withLock { _bpm } }
        set { lock.withLock { _bpm = newValue } }
    }
    var currentVariation: Int { lock.withLock { pendingVariation ?? variation } }

    func fill(_ kind: Int, switchVariation: Bool = false) {
        lock.withLock {
            guard !endingActive else { return }
            if activeFill != nil {
                // A fill is already running: switch to the new one right away.
                activeFill = kind
                if switchVariation { fillSwitch = true }
            } else {
                pendingFill = (kind, switchVariation || (pendingFill?.switchVar ?? false), false)
            }
        }
    }
    private var target: Int? { (activeFill != nil && fillSwitch) || (pendingFill?.switchVar ?? false) ? 1 - variation : pendingVariation }
    func toggleVariation() { lock.withLock { pendingVariation = 1 - (pendingVariation ?? variation) } }
    func setVariation(_ v: Int) { lock.withLock { if isRunning { pendingVariation = v } else { variation = v } } }
    func ending() { lock.withLock { pendingFill = (2, false, true) } }

    func start() {
        guard !isRunning else { return }
        lock.withLock {
            activeFill = nil; pendingFill = nil; endingActive = false; crashNext = false
            if let p = pendingVariation { variation = p; pendingVariation = nil }
        }
        isRunning = true
        let t = Thread { [weak self] in self?.run() }
        t.qualityOfService = .userInteractive
        thread = t
        t.start()
    }

    func stop() {
        isRunning = false
        thread?.cancel()
        thread = nil
        DispatchQueue.main.async { self.onStep?(-1, self.currentVariation, 0, nil) }
    }

    private func run() {
        var step = 0
        var next = Date().timeIntervalSinceReferenceDate
        while isRunning && !Thread.current.isCancelled {
            lock.lock()
            let st = _style
            if step >= st.steps { step = 0 }
            var hits: [(UInt8, UInt8)] = []
            var finished = false

            if step == 0 {
                if activeFill != nil {
                    activeFill = nil
                    crashNext = true
                    if fillSwitch { variation = 1 - variation }
                    if endingActive { finished = true }
                }
                if let p = pendingVariation { variation = p; pendingVariation = nil }
            }
            if !finished, activeFill == nil, let pf = pendingFill {
                // Start now if at least half the bar is left; otherwise play the fill across the whole next bar.
                if step == 0 || st.steps - step >= st.steps / 2 {
                    activeFill = pf.kind; fillStart = step; fillSwitch = pf.switchVar
                    endingActive = pf.ending; pendingFill = nil
                }
            }

            if finished {
                hits = [(CR, 120), (K, 120)]
                endingActive = false
            } else {
                if let f = activeFill { hits = st.fillHits(kind: f, step: step, start: fillStart) }
                else { hits = st.hits(step: step, variation: variation) }
                if crashNext && step == 0 { hits.append((CR, 112)); crashNext = false }
            }
            let v = variation, fillKind = activeFill ?? 0, tgt = target, bpmNow = _bpm
            lock.unlock()

            for (note, vel) in hits {
                let human = Int(vel) + Int.random(in: -6...6)
                trigger?(note, UInt8(max(1, min(127, human))))
            }
            if finished {
                isRunning = false
                DispatchQueue.main.async { self.onStep?(-1, v, 0, nil); self.onEnded?() }
                return
            }
            let s = step
            DispatchQueue.main.async { self.onStep?(s, v, fillKind, tgt) }
            step += 1
            next += 60.0 / max(20, bpmNow) / Double(st.stepsPerBeat)
            let wait = next - Date().timeIntervalSinceReferenceDate
            if wait > 0 { Thread.sleep(forTimeInterval: wait) } else { next = Date().timeIntervalSinceReferenceDate }
        }
    }
}
