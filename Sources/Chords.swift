import Foundation

// MARK: - Chords

/// Chord types, numbered like Yamaha's chord table so the style's "chord mute" masks apply directly.
enum ChordType: Int, CaseIterable {
    case maj = 0, six = 1, maj7 = 2, maj7s11 = 3, add9 = 4, maj9 = 5, sixNine = 6, aug = 7
    case min = 8, min6 = 9, min7 = 10, min7b5 = 11, minAdd9 = 12, min9 = 13, min11 = 14, minMaj7 = 15, minMaj9 = 16
    case dim = 17, dim7 = 18, dom7 = 19, sus4_7 = 20, dom7b5 = 21, dom9 = 22, dom7s11 = 23, dom13 = 24
    case dom7b9 = 25, dom7b13 = 26, dom7s9 = 27, maj7aug = 28, dom7aug = 29, unison = 30, power = 31, sus4 = 32, sus2 = 33

    var suffix: String {
        switch self {
        case .maj: return ""; case .six: return "6"; case .maj7: return "maj7"; case .maj7s11: return "maj7♯11"
        case .add9: return "add9"; case .maj9: return "maj9"; case .sixNine: return "6/9"; case .aug: return "aug"
        case .min: return "m"; case .min6: return "m6"; case .min7: return "m7"; case .min7b5: return "m7♭5"
        case .minAdd9: return "m(add9)"; case .min9: return "m9"; case .min11: return "m11"; case .minMaj7: return "m(maj7)"
        case .minMaj9: return "m(maj9)"; case .dim: return "dim"; case .dim7: return "dim7"; case .dom7: return "7"
        case .sus4_7: return "7sus4"; case .dom7b5: return "7♭5"; case .dom9: return "9"; case .dom7s11: return "7♯11"
        case .dom13: return "13"; case .dom7b9: return "7♭9"; case .dom7b13: return "7♭13"; case .dom7s9: return "7♯9"
        case .maj7aug: return "maj7♯5"; case .dom7aug: return "7♯5"; case .unison: return "(1+8)"; case .power: return "5"
        case .sus4: return "sus4"; case .sus2: return "sus2"
        }
    }

    /// Intervals that define the chord (used for recognition).
    var intervals: [Int] {
        switch self {
        case .maj: return [0, 4, 7]; case .six: return [0, 4, 7, 9]; case .maj7: return [0, 4, 7, 11]
        case .maj7s11: return [0, 4, 6, 7, 11]; case .add9: return [0, 2, 4, 7]; case .maj9: return [0, 2, 4, 7, 11]
        case .sixNine: return [0, 2, 4, 7, 9]; case .aug: return [0, 4, 8]; case .min: return [0, 3, 7]
        case .min6: return [0, 3, 7, 9]; case .min7: return [0, 3, 7, 10]; case .min7b5: return [0, 3, 6, 10]
        case .minAdd9: return [0, 2, 3, 7]; case .min9: return [0, 2, 3, 7, 10]; case .min11: return [0, 3, 5, 7, 10]
        case .minMaj7: return [0, 3, 7, 11]; case .minMaj9: return [0, 2, 3, 7, 11]; case .dim: return [0, 3, 6]
        case .dim7: return [0, 3, 6, 9]; case .dom7: return [0, 4, 7, 10]; case .sus4_7: return [0, 5, 7, 10]
        case .dom7b5: return [0, 4, 6, 10]; case .dom9: return [0, 2, 4, 7, 10]; case .dom7s11: return [0, 4, 6, 7, 10]
        case .dom13: return [0, 4, 7, 9, 10]; case .dom7b9: return [0, 1, 4, 7, 10]; case .dom7b13: return [0, 4, 7, 8, 10]
        case .dom7s9: return [0, 3, 4, 7, 10]; case .maj7aug: return [0, 4, 8, 11]; case .dom7aug: return [0, 4, 8, 10]
        case .unison: return [0]; case .power: return [0, 7]; case .sus4: return [0, 5, 7]; case .sus2: return [0, 2, 7]
        }
    }

    /// Chord tones as scale functions: third, fifth, seventh (nil = triad), sixth, ninth.
    var third: Int? {
        switch self {
        case .min, .min6, .min7, .min7b5, .minAdd9, .min9, .min11, .minMaj7, .minMaj9, .dim, .dim7: return 3
        case .sus4, .sus4_7: return 5
        case .sus2: return 2
        case .unison, .power: return nil
        default: return 4
        }
    }
    var fifth: Int {
        switch self {
        case .dim, .dim7, .min7b5, .dom7b5: return 6
        case .aug, .maj7aug, .dom7aug: return 8
        default: return 7
        }
    }
    var seventh: Int? {
        switch self {
        case .maj7, .maj7s11, .maj9, .minMaj7, .minMaj9, .maj7aug: return 11
        case .dim7: return 9
        case .min7, .min7b5, .min9, .min11, .dom7, .sus4_7, .dom7b5, .dom9, .dom7s11, .dom13, .dom7b9, .dom7b13, .dom7s9, .dom7aug:
            return 10
        default: return nil
        }
    }
    var sixth: Int? { [.six, .min6, .sixNine, .dom13].contains(self) ? 9 : (self == .dom7b13 ? 8 : nil) }
    var ninth: Int? {
        switch self {
        case .add9, .maj9, .sixNine, .minAdd9, .min9, .minMaj9, .dom9: return 2
        case .dom7b9: return 1
        case .dom7s9: return 3
        default: return nil
        }
    }
    var isMinor: Bool { third == 3 }
}

struct Chord: Equatable {
    var root: Int            // pitch class 0-11
    var type: ChordType
    var bass: Int? = nil     // slash-chord bass pitch class

    var name: String {
        let n = ["C", "C♯", "D", "E♭", "E", "F", "F♯", "G", "A♭", "A", "B♭", "B"]
        return n[root] + type.suffix + (bass.map { "/" + n[$0] } ?? "")
    }
}

// MARK: - Recognition (Fingered, with single-finger and on-bass support)

enum ChordDetector {
    /// Order matters: simpler / more common chords win ties.
    private static let priority: [ChordType] = [
        .maj, .min, .dom7, .min7, .maj7, .six, .min6, .sus4, .sus2, .dim, .dim7, .aug, .min7b5, .sus4_7,
        .add9, .minAdd9, .dom9, .min9, .maj9, .sixNine, .minMaj7, .dom7b5, .dom7aug, .maj7aug, .dom13,
        .dom7b9, .dom7s9, .dom7b13, .min11, .minMaj9, .maj7s11, .dom7s11, .power,
    ]
    /// Shapes with the fifth left out, which people often play with the left hand.
    private static let noFifth: [([Int], ChordType)] = [
        ([0, 4], .maj), ([0, 3], .min), ([0, 4, 10], .dom7), ([0, 3, 10], .min7), ([0, 4, 11], .maj7),
        ([0, 4, 9], .six), ([0, 3, 9], .dim7), ([0, 2, 4], .add9), ([0, 4, 10, 2], .dom9),
    ]

    static func detect(_ notes: [Int]) -> Chord? {
        guard let low = notes.min() else { return nil }
        let pcs = Set(notes.map { (($0 % 12) + 12) % 12 })
        let bass = ((low % 12) + 12) % 12
        if pcs.count == 1 { return Chord(root: bass, type: .maj) }          // one key = major (single finger)
        if let c = match(pcs, bass: bass) { return c }
        // On-bass: the lowest note isn't part of the chord (e.g. C/E played E-C-E-G is fine, but G/B: B + G-B-D)
        var upper = pcs; upper.remove(bass)
        if upper.count >= 2, let c = match(upper, bass: nil) { return Chord(root: c.root, type: c.type, bass: bass) }
        return nil
    }

    private static func match(_ pcs: Set<Int>, bass: Int?) -> Chord? {
        var best: (score: Int, chord: Chord)?
        for root in pcs {
            let rel = Set(pcs.map { ($0 - root + 12) % 12 })
            var type: ChordType?
            var rank = 0
            for (i, t) in priority.enumerated() where Set(t.intervals) == rel { type = t; rank = i; break }
            if type == nil, let nf = noFifth.firstIndex(where: { Set($0.0) == rel }) { type = noFifth[nf].1; rank = 40 + nf }
            guard let t = type else { continue }
            var score = 1000 - rank
            if root == bass { score += 500 }               // root in the bass wins (C6 vs Am7/C)
            if best == nil || score > best!.score {
                let slash = (bass != nil && root != bass && !t.intervals.contains((bass! - root + 12) % 12)) ? bass : nil
                best = (score, Chord(root: root, type: t, bass: slash))
            }
        }
        // An inversion of a chord in the list: the bass is a chord tone but not the root (C/E): keep as plain chord.
        if let b = best, let bassPc = bass, b.chord.root != bassPc { return b.chord }
        return best?.chord
    }
}

// MARK: - Note transposition (Yamaha NTR / NTT rules)

/// How one source channel follows chords in one section (from the style's CASM table).
struct PartRule {
    var ntr: UInt8 = 0          // 0 root transpose, 1 root fixed, 2 guitar
    var ntt: UInt8 = 2          // 0 bypass, 1 melody, 2 chord, 3 bass, 4.. minor variants; bit 7 = bass on
    var highKey: Int = 7        // chord roots above this transpose down instead of up
    var low: Int = 0, high: Int = 127
    var rtr: UInt8 = 1          // on chord change: 0 stop, 1 pitch shift, 2 to root, 3 retrigger, 4 retrigger to root, 5 note gen.
    var noteMute: UInt16 = 0x0FFF
    var chordMute: UInt64 = 0x07_FFFF_FFFF
    var srcRoot: Int = 0
    var srcType: ChordType = .maj7

    var bypass: Bool { ntr != 2 && (ntt & 0x7F) == 0 }
    var isBass: Bool { ntt & 0x80 != 0 || (ntr != 2 && ntt & 0x7F == 3) }
    var isChordNTT: Bool { ntr == 2 || ntt & 0x7F == 2 }

    /// Does this part play for that chord? (Yamaha note/chord mute masks; set bit = plays.)
    func plays(_ c: Chord) -> Bool {
        noteMute & (1 << UInt16(c.root)) != 0 && chordMute & (1 << UInt64(c.type.rawValue)) != 0
    }

    /// Default rules for styles without a CASM table.
    static func fallback(dest: UInt8) -> PartRule {
        switch dest {
        case 8, 9: return PartRule(ntr: 1, ntt: 0)
        case 10: return PartRule(ntr: 0, ntt: 0x81, highKey: 3, low: 28, rtr: 4)
        case 14, 15: return PartRule(ntr: 0, ntt: 1, rtr: 1)
        default: return PartRule(ntr: 0, ntt: 2, rtr: 3)
        }
    }

    /// Converts a note written for the style's source chord (usually CMaj7) into the played chord.
    func transpose(_ note: Int, to c: Chord) -> Int {
        if bypass { return note }
        let rel = ((note - srcRoot) % 12 + 12) % 12
        var mapped = Self.map(rel, from: srcType, to: c.type, chordOnly: isChordNTT)
        if isBass, rel == 0, let b = c.bass { mapped = (b - c.root + 12) % 12 }    // on-bass: bass plays the slash note
        let targetPc = (c.root + mapped) % 12
        var n: Int
        if ntr == 1 {
            // Root fixed: stay as close to the written note as possible
            n = note + ((targetPc - ((note % 12) + 12) % 12) + 12) % 12
            if n - note >= 6 { n -= 12 }
        } else {
            // Root transpose: move the whole phrase with the root; roots above "high key" go down an octave
            var up = (c.root - srcRoot + 12) % 12
            if up != 0 && c.root > highKey { up -= 12 }
            n = note + up + (mapped - rel)
        }
        if high - low >= 11 {
            while n < low { n += 12 }
            while n > high { n -= 12 }
        }
        return max(0, min(127, n))
    }

    /// The chord root nearest to a note (for "retrigger to root").
    func rootNote(near note: Int, chord c: Chord) -> Int {
        let pc = c.bass ?? c.root
        var n = note + ((pc - ((note % 12) + 12) % 12) + 12) % 12
        if n - note > 6 { n -= 12 }
        return max(0, min(127, n))
    }

    /// Maps an interval above the source root to the matching interval of the target chord.
    static func map(_ rel: Int, from s: ChordType, to t: ChordType, chordOnly: Bool) -> Int {
        let tThird = t.third ?? (chordOnly ? 7 : 4)
        let tSeventh = t.seventh ?? t.sixth ?? (chordOnly ? 12 : (t.isMinor ? 10 : (t == .dim ? 9 : 11)))
        let tSixth = t.sixth ?? (chordOnly ? (t.seventh ?? 7) : (t.isMinor && t != .dim7 ? 8 : 9))   // minor → ♭6 (Tizita/Bati minor)
        let tNinth = t.ninth ?? (chordOnly ? 0 : 2)
        let tEleventh = chordOnly ? tThird : (t == .maj7s11 || t == .dom7s11 ? 6 : 5)
        if t == .unison { return rel == 0 ? 0 : (chordOnly ? 12 : rel) }
        // Which function does this note have in the source chord?
        if rel == 0 { return 0 }
        if let th = s.third, rel == th { return tThird }
        if rel == s.fifth { return t.fifth }
        if let sv = s.seventh, rel == sv { return tSeventh }
        switch rel {
        case 2: return tNinth
        case 4: return tThird
        case 3: return chordOnly ? tThird : 3          // blue note (minor third over a major chord) stays bluesy
        case 5: return tEleventh
        case 7: return t.fifth
        case 9: return tSixth
        case 11: return tSeventh
        case 10: return chordOnly ? tSeventh : (t.seventh == 9 ? 9 : 10)
        case 1: return tNinth == 0 ? 1 : tNinth - 1     // chromatic passing notes keep their neighbour relation
        case 6: return t.fifth - 1
        case 8: return t.fifth + 1
        default: return rel
        }
    }
}
