import Foundation

// MARK: - Instruments (General MIDI program numbers, 0-based)

struct Instrument: Identifiable, Hashable {
    let name: String
    let program: UInt8
    let group: String
    var id: String { group + name }
}

enum Instruments {
    static let groups = ["Ethiopian", "Piano", "Keys & Organ", "Strings & Choir", "Guitar & Bass", "Winds & Brass", "Synth", "Mallets & World"]

    static let all: [Instrument] = [
        .init(name: "Krar (lyre)", program: 46, group: "Ethiopian"),
        .init(name: "Begena (buzz harp)", program: 104, group: "Ethiopian"),
        .init(name: "Masinko (fiddle)", program: 110, group: "Ethiopian"),
        .init(name: "Washint (flute)", program: 77, group: "Ethiopian"),
        .init(name: "Ethio Accordion", program: 21, group: "Ethiopian"),
        .init(name: "Ethio-Jazz Organ", program: 17, group: "Ethiopian"),
        .init(name: "Ethio Synth Brass", program: 62, group: "Ethiopian"),
        .init(name: "Ethio Sax (tenor)", program: 66, group: "Ethiopian"),
        .init(name: "Ethio Lead Keyboard", program: 80, group: "Ethiopian"),

        .init(name: "Grand Piano", program: 0, group: "Piano"),
        .init(name: "Bright Piano", program: 1, group: "Piano"),
        .init(name: "Electric Grand", program: 2, group: "Piano"),
        .init(name: "Honky-tonk", program: 3, group: "Piano"),
        .init(name: "Rhodes E.Piano", program: 4, group: "Piano"),
        .init(name: "FM E.Piano", program: 5, group: "Piano"),
        .init(name: "Harpsichord", program: 6, group: "Piano"),
        .init(name: "Clavinet", program: 7, group: "Piano"),

        .init(name: "Drawbar Organ", program: 16, group: "Keys & Organ"),
        .init(name: "Rock Organ", program: 18, group: "Keys & Organ"),
        .init(name: "Church Organ", program: 19, group: "Keys & Organ"),
        .init(name: "Accordion", program: 21, group: "Keys & Organ"),
        .init(name: "Harmonica", program: 22, group: "Keys & Organ"),

        .init(name: "Violin", program: 40, group: "Strings & Choir"),
        .init(name: "Cello", program: 42, group: "Strings & Choir"),
        .init(name: "String Ensemble", program: 48, group: "Strings & Choir"),
        .init(name: "Synth Strings", program: 50, group: "Strings & Choir"),
        .init(name: "Choir Aahs", program: 52, group: "Strings & Choir"),
        .init(name: "Voice Oohs", program: 53, group: "Strings & Choir"),
        .init(name: "Harp", program: 46, group: "Strings & Choir"),

        .init(name: "Nylon Guitar", program: 24, group: "Guitar & Bass"),
        .init(name: "Steel Guitar", program: 25, group: "Guitar & Bass"),
        .init(name: "Clean Electric", program: 27, group: "Guitar & Bass"),
        .init(name: "Overdrive Guitar", program: 29, group: "Guitar & Bass"),
        .init(name: "Acoustic Bass", program: 32, group: "Guitar & Bass"),
        .init(name: "Finger Bass", program: 33, group: "Guitar & Bass"),
        .init(name: "Synth Bass", program: 38, group: "Guitar & Bass"),

        .init(name: "Flute", program: 73, group: "Winds & Brass"),
        .init(name: "Pan Flute", program: 75, group: "Winds & Brass"),
        .init(name: "Clarinet", program: 71, group: "Winds & Brass"),
        .init(name: "Alto Sax", program: 65, group: "Winds & Brass"),
        .init(name: "Trumpet", program: 56, group: "Winds & Brass"),
        .init(name: "Brass Section", program: 61, group: "Winds & Brass"),

        .init(name: "Square Lead", program: 80, group: "Synth"),
        .init(name: "Saw Lead", program: 81, group: "Synth"),
        .init(name: "Calliope Lead", program: 82, group: "Synth"),
        .init(name: "Warm Pad", program: 89, group: "Synth"),
        .init(name: "Polysynth Pad", program: 90, group: "Synth"),
        .init(name: "Halo Pad", program: 94, group: "Synth"),

        .init(name: "Vibraphone", program: 11, group: "Mallets & World"),
        .init(name: "Marimba", program: 12, group: "Mallets & World"),
        .init(name: "Kalimba", program: 108, group: "Mallets & World"),
        .init(name: "Sitar", program: 104, group: "Mallets & World"),
        .init(name: "Koto", program: 107, group: "Mallets & World"),
        .init(name: "Steel Drums", program: 114, group: "Mallets & World"),
    ]

    static let drumKits: [(name: String, program: UInt8)] = [
        ("Standard", 0), ("Room", 8), ("Power", 16), ("Electronic", 24),
        ("TR-808", 25), ("Jazz", 32), ("Brush", 40), ("Orchestra", 48),
    ]
}

// MARK: - Ethiopian kignit (and a few Western) scales

struct Scale: Identifiable, Hashable {
    let name: String
    let intervals: [Int]
    let note: String
    var id: String { name }
}

enum Scales {
    static let off = Scale(name: "Off (all notes)", intervals: Array(0..<12), note: "Every key plays its own note.")
    static let all: [Scale] = [
        off,
        .init(name: "Tizita Major", intervals: [0, 2, 4, 7, 9], note: "ትዝታ · nostalgic, like a major pentatonic"),
        .init(name: "Tizita Minor", intervals: [0, 2, 3, 7, 8], note: "ትዝታ ሚኒር · longing, melancholic"),
        .init(name: "Bati Major", intervals: [0, 4, 5, 7, 11], note: "ባቲ · bright, lifted"),
        .init(name: "Bati Minor", intervals: [0, 3, 5, 7, 10], note: "ባቲ ሚኒር · minor pentatonic feel"),
        .init(name: "Ambassel", intervals: [0, 1, 5, 7, 8], note: "አምባሰል · dark, spiritual"),
        .init(name: "Anchihoye", intervals: [0, 1, 5, 6, 9], note: "አንቺሆዬ · tense, mysterious"),
        .init(name: "Major", intervals: [0, 2, 4, 5, 7, 9, 11], note: "Western major (Ionian)"),
        .init(name: "Natural Minor", intervals: [0, 2, 3, 5, 7, 8, 10], note: "Western minor (Aeolian)"),
    ]

    /// Snap a MIDI note into the scale (nearest scale tone, ties go down).
    static func snap(_ note: Int, scale: Scale, root: Int) -> Int {
        if scale.intervals.count == 12 { return note }
        if contains(note, scale: scale, root: root) { return note }
        for d in 1...6 {
            if contains(note - d, scale: scale, root: root) { return note - d }
            if contains(note + d, scale: scale, root: root) { return note + d }
        }
        return note
    }

    static func contains(_ note: Int, scale: Scale, root: Int) -> Bool {
        scale.intervals.contains(((note - root) % 12 + 12) % 12)
    }
}

let noteNames = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
func noteName(_ n: Int) -> String { noteNames[((n % 12) + 12) % 12] + String(n / 12 - 1) }
func isBlack(_ n: Int) -> Bool { [1, 3, 6, 8, 10].contains(((n % 12) + 12) % 12) }

// MARK: - Computer keyboard (US key codes)

enum Layout: String, CaseIterable, Identifiable {
    case twoRow = "2-Row (Z/S/X + Q/2/W)"
    case threeRow = "3-Row (Z · A · Q, Shift = sharp)"
    var id: String { rawValue }
}

enum KeyMap {
    static let names: [UInt16: String] = [
        0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X", 8: "C", 9: "V", 11: "B",
        12: "Q", 13: "W", 14: "E", 15: "R", 16: "Y", 17: "T", 18: "1", 19: "2", 20: "3", 21: "4",
        22: "6", 23: "5", 24: "=", 25: "9", 26: "7", 27: "-", 28: "8", 29: "0", 30: "]", 31: "O",
        32: "U", 33: "[", 34: "I", 35: "P", 37: "L", 38: "J", 39: "'", 40: "K", 41: ";", 42: "\\",
        43: ",", 44: "/", 45: "N", 46: "M", 47: ".", 50: "`",
    ]

    // 3-row layout: each row is white keys, one octave apart. Shift = sharp.
    static let zRow: [UInt16] = [6, 7, 8, 9, 11, 45, 46, 43, 47, 44]                 // Z X C V B N M , . /
    static let aRow: [UInt16] = [0, 1, 2, 3, 5, 4, 38, 40, 37, 41, 39]               // A S D F G H J K L ; '
    static let qRow: [UInt16] = [12, 13, 14, 15, 17, 16, 32, 34, 31, 35, 33, 30]     // Q W E R T Y U I O P [ ]
    static let rows = [zRow, aRow, qRow]

    /// (row, index-in-row) for a 3-row key
    static let rowPosition: [UInt16: (row: Int, index: Int)] = {
        var d: [UInt16: (Int, Int)] = [:]
        for (r, row) in rows.enumerated() { for (i, k) in row.enumerated() { d[k] = (r, i) } }
        return d
    }()

    static let whiteSteps = [0, 2, 4, 5, 7, 9, 11]
    static func whiteOffset(_ i: Int) -> Int { 12 * (i / 7) + whiteSteps[i % 7] }

    // 2-row chromatic layout (classic online-piano style)
    static let chromatic: [UInt16: Int] = [
        6: 0, 1: 1, 7: 2, 2: 3, 8: 4, 9: 5, 5: 6, 11: 7, 4: 8, 45: 9, 38: 10, 46: 11,
        43: 12, 37: 13, 47: 14, 41: 15, 44: 16,
        12: 12, 19: 13, 13: 14, 20: 15, 14: 16, 15: 17, 23: 18, 17: 19, 22: 20, 16: 21, 26: 22, 32: 23,
        34: 24, 25: 25, 31: 26, 29: 27, 35: 28, 33: 29, 24: 30, 30: 31,
    ]

    // Arranger controls — only on keys the piano never uses (in either layout)
    enum Action { case startStop, syncStart, syncStop, fill1, fill2, variation, ending, tap, releaseSustain }
    static let actions: [UInt16: Action] = [
        36: .startStop, 76: .startStop,  // Return / keypad Enter
        53: .releaseSustain,             // Esc
        18: .syncStart,                  // 1
        50: .syncStop,                   // `
        21: .fill1,                      // 4
        28: .fill2,                      // 8
        27: .variation,                  // -
        51: .ending,                     // Delete
        42: .tap,                        // \
    ]
    /// Extra controls that only exist in 3-Row layout, where the number row is free.
    static let threeRowActions: [UInt16: Action] = [20: .fill1]  // 3

    // Drum mode: three rows of 8 pads
    static let drumKeys: [UInt16] = [
        12, 13, 14, 15, 17, 16, 32, 34,  // Q W E R T Y U I  (cymbals / percussion)
        0, 1, 2, 3, 5, 4, 38, 40,        // A S D F G H J K  (kebero / toms)
        6, 7, 8, 9, 11, 45, 46, 43,      // Z X C V B N M ,  (kicks / snares)
    ]

    static let space: UInt16 = 49, tab: UInt16 = 48, grave: UInt16 = 50
    static let left: UInt16 = 123, right: UInt16 = 124, down: UInt16 = 125, up: UInt16 = 126
}

// MARK: - Drums

enum GMDrums {
    static let names: [UInt8: String] = [
        35: "Kick 2", 36: "Kick", 37: "Side Stick", 38: "Snare", 39: "Hand Clap", 40: "Electric Snare",
        41: "Floor Tom Lo", 42: "Closed Hat", 43: "Floor Tom Hi", 44: "Pedal Hat", 45: "Low Tom",
        46: "Open Hat", 47: "Low-Mid Tom", 48: "Hi-Mid Tom", 49: "Crash", 50: "High Tom", 51: "Ride",
        52: "China", 53: "Ride Bell", 54: "Tambourine", 55: "Splash", 56: "Cowbell", 57: "Crash 2",
        58: "Vibraslap", 59: "Ride 2", 60: "Bongo Hi", 61: "Bongo Lo", 62: "Kebero Slap",
        63: "Kebero Open", 64: "Kebero Low", 65: "Timbale Hi", 66: "Timbale Lo", 67: "Agogo Hi",
        68: "Agogo Lo", 69: "Cabasa", 70: "Shaker", 71: "Whistle Short", 72: "Whistle Long",
        73: "Guiro Short", 74: "Guiro Long", 75: "Claves", 76: "Woodblock Hi", 77: "Woodblock Lo",
        78: "Cuica Mute", 79: "Cuica Open", 80: "Triangle Mute", 81: "Triangle Open",
    ]
    static func name(_ n: UInt8) -> String { names[n] ?? "Note \(n)" }

    static let defaultPads: [UInt8] = [
        42, 44, 46, 51, 53, 49, 55, 70,   // hats, ride, bell, crash, splash, shaker
        63, 62, 64, 60, 61, 50, 47, 41,   // kebero open/slap/low, bongos, toms
        36, 35, 38, 40, 37, 39, 54, 56,   // kicks, snares, rim, clap, tambourine, cowbell
    ]

    static let groups: [(String, [UInt8])] = [
        ("Kicks & Snares", [35, 36, 37, 38, 39, 40]),
        ("Hats & Cymbals", [42, 44, 46, 49, 51, 52, 53, 55, 57, 59]),
        ("Toms", [41, 43, 45, 47, 48, 50]),
        ("Kebero & Hand Drums", [60, 61, 62, 63, 64, 65, 66]),
        ("Percussion", [54, 56, 58, 67, 68, 69, 70, 71, 72, 73, 74, 75, 76, 77, 78, 79, 80, 81]),
    ]
}

struct StylePart: Identifiable, Equatable {
    let id: UInt8          // destination channel 8-15
    let name: String
    let voice: String
    let isDrum: Bool
    let present: Bool
}

enum GMNames {
    static let kits: [UInt8: String] = [0: "Standard Kit", 8: "Room Kit", 16: "Power Kit", 24: "Electronic Kit",
                                        25: "TR-808 Kit", 32: "Jazz Kit", 40: "Brush Kit", 48: "Orchestra Kit"]
    static let all = [
        "Grand Piano", "Bright Piano", "Electric Grand", "Honky-tonk", "E.Piano 1", "E.Piano 2", "Harpsichord", "Clavinet",
        "Celesta", "Glockenspiel", "Music Box", "Vibraphone", "Marimba", "Xylophone", "Tubular Bells", "Dulcimer",
        "Drawbar Organ", "Perc. Organ", "Rock Organ", "Church Organ", "Reed Organ", "Accordion", "Harmonica", "Tango Accordion",
        "Nylon Guitar", "Steel Guitar", "Jazz Guitar", "Clean Guitar", "Muted Guitar", "Overdrive Gtr", "Distortion Gtr", "Gtr Harmonics",
        "Acoustic Bass", "Finger Bass", "Pick Bass", "Fretless Bass", "Slap Bass 1", "Slap Bass 2", "Synth Bass 1", "Synth Bass 2",
        "Violin", "Viola", "Cello", "Contrabass", "Tremolo Strings", "Pizzicato", "Harp", "Timpani",
        "Strings", "Slow Strings", "Synth Strings 1", "Synth Strings 2", "Choir Aahs", "Voice Oohs", "Synth Voice", "Orchestra Hit",
        "Trumpet", "Trombone", "Tuba", "Muted Trumpet", "French Horn", "Brass Section", "Synth Brass 1", "Synth Brass 2",
        "Soprano Sax", "Alto Sax", "Tenor Sax", "Baritone Sax", "Oboe", "English Horn", "Bassoon", "Clarinet",
        "Piccolo", "Flute", "Recorder", "Pan Flute", "Blown Bottle", "Shakuhachi", "Whistle", "Ocarina",
        "Square Lead", "Saw Lead", "Calliope Lead", "Chiff Lead", "Charang", "Voice Lead", "Fifths Lead", "Bass+Lead",
        "New Age Pad", "Warm Pad", "Polysynth", "Choir Pad", "Bowed Pad", "Metallic Pad", "Halo Pad", "Sweep Pad",
        "Rain", "Soundtrack", "Crystal", "Atmosphere", "Brightness", "Goblins", "Echoes", "Sci-fi",
        "Sitar", "Banjo", "Shamisen", "Koto", "Kalimba", "Bagpipe", "Fiddle", "Shanai",
        "Tinkle Bell", "Agogo", "Steel Drums", "Woodblock", "Taiko Drum", "Melodic Tom", "Synth Drum", "Reverse Cymbal",
        "Fret Noise", "Breath Noise", "Seashore", "Bird Tweet", "Telephone", "Helicopter", "Applause", "Gunshot",
    ]
}
