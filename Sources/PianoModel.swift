import AppKit
import CoreMIDI
import Combine

enum SpaceMode: String, CaseIterable, Identifiable {
    case toggle = "Tap = on / off"
    case hold = "Hold = sustain"
    var id: String { rawValue }
}

final class PianoModel: ObservableObject {
    let sound = SoundEngine()
    let sequencer = Sequencer()
    lazy var stylePlayer = StylePlayer(sound: sound)
    lazy var midiPlayer = MidiFilePlayer(sound: sound)
    lazy var padPlayer = PadPlayer(sound: sound)
    let meters = Meters()

    // MARK: Registrations (.rgt)
    @Published private(set) var registrationFiles: [URL] = RegistrationLibrary.list()
    @Published private(set) var registrationBank: RegistrationBank? { didSet { refreshRegMatches() } }
    /// Library matches for each registration button, worked out once (not on every redraw).
    private var regMatches: [Registration: (style: URL?, pad: URL?)] = [:]
    private func refreshRegMatches() {
        var m: [Registration: (style: URL?, pad: URL?)] = [:]
        for r in registrationBank?.buttons ?? [] {
            m[r] = (r.style.flatMap { RegistrationBank.match($0, in: importedFiles) },
                    r.pad.flatMap { RegistrationBank.match($0, in: padFiles) })
        }
        regMatches = m
    }
    @Published private(set) var activeRegistration: Int?

    func importRegistrations(_ urls: [URL]) {
        var last: URL?, bad = 0
        for u in urls {
            do { _ = try RegistrationBank.load(u); last = try RegistrationLibrary.importFile(u) } catch { bad += 1 }
        }
        registrationFiles = RegistrationLibrary.list()
        if let last { selectRegistrationBank(last) }
        if bad > 0 { flash("\(bad) registration file(s) couldn't be read") }
    }

    func selectRegistrationBank(_ url: URL) {
        guard let b = try? RegistrationBank.load(url) else { flash("Couldn't read \(url.lastPathComponent)"); return }
        registrationBank = b; activeRegistration = nil
        UserDefaults.standard.set(url.lastPathComponent, forKey: "registrationBank")
        let ready = b.buttons.filter { regStyle($0) != nil }.count
        flash("Registration \(b.name): \(b.buttons.count) buttons · \(ready) have their style on this Mac")
    }

    func regStyle(_ r: Registration) -> URL? { regMatches[r]?.style ?? nil }
    func regPad(_ r: Registration) -> URL? { regMatches[r]?.pad ?? nil }

    /// Recall a registration: style, Multi Pad bank and voices (whatever this Mac has).
    func recallRegistration(_ i: Int) {
        guard let b = registrationBank, b.buttons.indices.contains(i) else { return }
        let r = b.buttons[i]
        activeRegistration = i
        var missing: [String] = []
        if let s = r.style {
            if let u = regStyle(r) { selectImported(u) } else { missing.append("style “\(RegistrationBank.baseName(s))”") }
        }
        if let p = r.pad {
            if let u = regPad(r) { selectPadBank(u) } else { missing.append("pad “\(RegistrationBank.baseName(p))”") }
        }
        if let v = r.voices.first, let prog = RegistrationBank.gmProgram(for: v),
           let ins = Instruments.all.first(where: { $0.program == prog }) { instrument = ins }
        if r.voices.count > 1, let prog = RegistrationBank.gmProgram(for: r.voices[1]),
           let ins = Instruments.all.first(where: { $0.program == prog }) { layerInstrument = ins; layerOn = true } else { layerOn = false }
        let head = "Registration \(i + 1): \(r.title)" + (r.voices.isEmpty ? "" : " · " + r.voices.prefix(2).joined(separator: " + "))
        DispatchQueue.main.async { [self] in
            flash(missing.isEmpty ? head : "Registration \(i + 1): " + missing.joined(separator: ", ") + " not on this Mac — import it to use"
                  + (r.voices.isEmpty ? "" : " · voices: " + r.voices.prefix(2).joined(separator: " + ")))
        }
    }

    // MARK: Sound banks (SoundFont .sf2 / DLS)
    @Published private(set) var bankFiles: [URL] = SoundBankLibrary.list()
    @Published private(set) var bankName = "macOS built-in"

    func importBanks(_ urls: [URL]) {
        var last: URL?
        for u in urls { if let c = try? SoundBankLibrary.importFile(u) { last = c } }
        bankFiles = SoundBankLibrary.list()
        if let last { selectBank(last) }
    }

    func selectBank(_ url: URL?) {
        let name = url?.deletingPathExtension().lastPathComponent ?? "macOS built-in"
        flash("Loading \(name)…")
        DispatchQueue.main.async { [self] in
            guard sound.useBank(url) else {
                flash("Couldn't use \(url?.lastPathComponent ?? "") — is it a valid SoundFont (.sf2)?"); return
            }
            bankName = name
            UserDefaults.standard.set(url?.lastPathComponent, forKey: "soundBank")
            applyKeysLevel(); applyStyleLevels(); sendBendRange()
            let miss = sound.missing.count
            flash("Sounds: \(name)" + (miss > 0 ? " · \(miss) sounds it lacks use the Mac's" : ""))
        }
    }

    // MARK: Multi Pads
    @Published private(set) var padFiles: [URL] = PadLibrary.list() { didSet { refreshRegMatches() } }
    @Published private(set) var padBank: PadBank?
    @Published private(set) var activePads: Set<Int> = []

    func importPads(_ urls: [URL], select: Bool = true) {
        var last: URL?, bad = 0
        for u in urls {
            do { _ = try PadBank.load(u); last = try PadLibrary.importFile(u) } catch { bad += 1 }
        }
        padFiles = PadLibrary.list()
        if select, let last { selectPadBank(last) }
        if urls.count > 1 { flash("Imported \(urls.count - bad) Multi Pad banks" + (bad > 0 ? " · \(bad) unreadable" : "")) }
    }

    func selectPadBank(_ url: URL) {
        do {
            let b = try PadBank.load(url)
            padPlayer.load(b)
            padPlayer.bpm = bpm
            padPlayer.level = SoundEngine.dB(styleLevel)
            padPlayer.setChord(chordMode == .off ? nil : chord)
            padBank = b
            UserDefaults.standard.set(url.lastPathComponent, forKey: "padBank")
            flash("Multi Pad: \(b.name) — " + b.pads.map(\.name).joined(separator: " · ") + "  (F1–F4)")
        } catch { flash("Couldn't open pad bank: \(error.localizedDescription)") }
    }

    func pad(_ k: Int) {
        guard let b = padBank else { flash("Pick a Multi Pad bank first"); return }
        guard !b.pads[k].isEmpty else { return }
        if activePads.contains(k) && b.pads[k].repeats { padPlayer.stop(k) } else { padPlayer.trigger(k) }
    }
    func stopPads() { padPlayer.stopAll() }
    static weak var shared: PianoModel?

    // MARK: MIDI file playback
    @Published private(set) var midiFileName: String?
    @Published private(set) var midiPlaying = false
    let lights = KeyLights()
    /// keys lit by the MIDI file
    private(set) var midiNotes: Set<Int> { get { lights.midi } set { if lights.midi != newValue { lights.midi = newValue } } }

    // MARK: Sound
    @Published var instrument: Instrument = Instruments.all.first { $0.name == "Grand Piano" }! {
        didSet { sound.loadMain(program: instrument.program); flash("Sound: \(instrument.name)") }
    }
    @Published var layerOn = false { didSet { sound.layer.volume = layerOn ? Float(layerLevel) : 0 } }
    @Published var layerInstrument: Instrument = Instruments.all.first { $0.name == "String Ensemble" }! {
        didSet { sound.loadLayer(program: layerInstrument.program) }
    }
    @Published var layerLevel: Double = 0.6 { didSet { if layerOn { sound.layer.volume = Float(layerLevel) } } }
    // MARK: Mixer (levels 0...2, 1 = 100%; saved between launches)
    @Published var volume: Double = PianoModel.saved("mixMaster", 1.0) { didSet { sound.setMaster(volume); save("mixMaster", volume) } }
    @Published var keysLevel: Double = PianoModel.saved("mixKeys", 1.3) { didSet { applyKeysLevel(); save("mixKeys", keysLevel) } }
    @Published var styleLevel: Double = PianoModel.saved("mixStyle", 0.8) { didSet { applyStyleLevels(); save("mixStyle", styleLevel) } }
    @Published var partLevels: [UInt8: Double] = [:]
    @Published var showMixer = UserDefaults.standard.bool(forKey: "showMixer") {
        didSet { UserDefaults.standard.set(showMixer, forKey: "showMixer") }
    }
    @Published private(set) var parts: [StylePart] = []

    private static func saved(_ k: String, _ d: Double) -> Double {
        UserDefaults.standard.object(forKey: k) == nil ? d : UserDefaults.standard.double(forKey: k)
    }
    private func save(_ k: String, _ v: Double) { UserDefaults.standard.set(v, forKey: k) }

    func applyKeysLevel() {
        let g = SoundEngine.dB(keysLevel)
        sound.main.masterGain = g; sound.layer.masterGain = g
    }
    func applyStyleLevels() {
        for p in UInt8(8)...UInt8(15) {
            stylePlayer.setGain(part: p, SoundEngine.dB(styleLevel * (partLevels[p] ?? 1)))
        }
        padPlayer.level = SoundEngine.dB(styleLevel)
    }
    func setPartLevel(_ p: UInt8, _ v: Double) { partLevels[p] = v; applyStyleLevels() }

    /// One-click balance: your playing clearly on top of the accompaniment.
    func keysOnTop() { keysLevel = 1.7; styleLevel = 0.65; drumVolume = 0.8; flash("Mix: your keyboard on top") }
    func resetMix() {
        volume = 1; keysLevel = 1; styleLevel = 1; drumVolume = 1
        partLevels = [:]; for p in mutedParts { stylePlayer.setMuted(p, false) }; mutedParts = []
        applyStyleLevels(); rebuildParts(); flash("Mixer reset")
    }

    func rebuildParts() {
        let present = stylePlayer.presentParts
        parts = (UInt8(8)...UInt8(15)).map { p in
            let v = stylePlayer.voice(forPart: p)?.voice
            return StylePart(id: p, name: stylePartNames[p] ?? "",
                             voice: partVoiceName(p), isDrum: v?.isDrum ?? (p < 10),
                             present: present.contains(p))
        }
    }
    @Published var reverb: Double = 18 { didSet { sound.reverb.wetDryMix = Float(reverb) } }
    @Published var velocity: Double = 100

    // MARK: Keys & pitch
    @Published var layout: Layout = .twoRow { didSet { releaseKeys(); refreshLabels() } }
    @Published var octave = 3 { didSet { refreshLabels() } }
    @Published var transpose = 0
    @Published var spaceMode: SpaceMode = .toggle { didSet { sustainHeld = false; updateSustain() } }
    @Published var sustainLatch = false { didSet { updateSustain() } }
    @Published private(set) var sustainHeld = false
    var sustainOn: Bool { sustainHeld || sustainLatch }

    // MARK: Ethiopian scale
    @Published var scale: Scale = Scales.off { didSet { refreshLabels() } }
    @Published var root = 0 { didSet { refreshLabels() } }
    @Published var scaleLock = true { didSet { refreshLabels() } }

    // MARK: Drums & arranger
    @Published var drumMode = false
    @Published var drumKit = 0 { didSet { sound.loadDrumKit(program: Instruments.drumKits[drumKit].program); flash("Drum kit: \(Instruments.drumKits[drumKit].name)") } }
    @Published var drumVolume: Double = PianoModel.saved("mixDrums", 1.0) { didSet { sound.drums.masterGain = SoundEngine.dB(drumVolume); save("mixDrums", drumVolume) } }
    @Published var pads: [UInt8] = PianoModel.loadPads() { didSet { UserDefaults.standard.set(pads.map(Int.init), forKey: "pads") } }
    @Published var rhythm: RhythmStyle = Rhythms.all[0] {
        didSet { sequencer.style = rhythm; bpm = rhythm.bpm }
    }
    @Published var bpm: Double = Rhythms.all[0].bpm { didSet { sequencer.bpm = bpm; stylePlayer.bpm = bpm; padPlayer.bpm = bpm } }

    // MARK: Pitch bend & modulation
    /// Bend amount -1…1 (shown on the bend wheel); glides toward `bendTarget`.
    @Published private(set) var bend: Double = 0
    private var bendTarget: Double = 0
    private var bendTimer: Timer?
    private var bendKeysDown: Set<UInt16> = []
    @Published var bendRange: Int = UserDefaults.standard.object(forKey: "bendRange") as? Int ?? 2 {
        didSet { UserDefaults.standard.set(bendRange, forKey: "bendRange"); sendBendRange() }
    }
    @Published var modulation: Double = 0 {
        didSet { for s in [sound.main, sound.layer] { s.sendController(1, withValue: UInt8(modulation * 127), onChannel: 0) } }
    }

    func sendBendRange() {
        for s in [sound.main, sound.layer] {          // RPN 0 = pitch bend sensitivity
            s.sendController(101, withValue: 0, onChannel: 0); s.sendController(100, withValue: 0, onChannel: 0)
            s.sendController(6, withValue: UInt8(bendRange), onChannel: 0); s.sendController(38, withValue: 0, onChannel: 0)
            s.sendController(101, withValue: 127, onChannel: 0); s.sendController(100, withValue: 127, onChannel: 0)
        }
    }

    /// Set the bend directly (bend wheel drag, MIDI wheel). -1…1
    func setBend(_ v: Double) {
        bendTimer?.invalidate(); bendTimer = nil
        bendTarget = max(-1, min(1, v)); applyBend(bendTarget)
    }

    private func applyBend(_ v: Double) {
        bend = v
        let raw = UInt32(max(0, min(16383, 8192 + Int((v * 8191).rounded()))))
        sound.main.sendPitchBend(UInt16(raw), onChannel: 0)
        sound.layer.sendPitchBend(UInt16(raw), onChannel: 0)
    }

    /// Glide toward a target (keys): quick on the way out, softer on the way back.
    func glideBend(to target: Double) {
        bendTarget = target
        guard bendTimer == nil else { return }
        bendTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 120, repeats: true) { [weak self] t in
            guard let self else { t.invalidate(); return }
            let step = self.bendTarget == 0 ? 0.07 : 0.11
            let d = self.bendTarget - self.bend
            if abs(d) <= step { self.applyBend(self.bendTarget); t.invalidate(); self.bendTimer = nil }
            else { self.applyBend(self.bend + (d > 0 ? step : -step)) }
        }
    }

    private func bendKey(_ code: UInt16, down: Bool) {
        if down { bendKeysDown.insert(code) } else { bendKeysDown.remove(code) }
        let up = bendKeysDown.contains(61), dn = bendKeysDown.contains(58)
        glideBend(to: up == dn ? 0 : (up ? 1 : -1))
    }

    // MARK: Chord following
    enum ChordMode: String, CaseIterable, Identifiable {
        case off = "Off", lower = "Left hand", all = "All keys"
        var id: String { rawValue }
    }
    @Published var chordMode: ChordMode = ChordMode(rawValue: UserDefaults.standard.string(forKey: "chordMode") ?? "") ?? .lower {
        didSet { UserDefaults.standard.set(chordMode.rawValue, forKey: "chordMode"); chordModeChanged() }
    }
    /// Whether the chord keys also sound on the piano (off = they only steer the style).
    @Published var leftSound = UserDefaults.standard.object(forKey: "leftSound") as? Bool ?? true {
        didSet { UserDefaults.standard.set(leftSound, forKey: "leftSound") }
    }
    @Published private(set) var chord: Chord?
    /// Notes below this (the lower keyboard row) are the left-hand chord zone.
    var splitNote: Int { baseNote + 12 }
    func inChordZone(_ visual: Int) -> Bool { chordMode == .lower && visual < splitNote }

    private func chordModeChanged() {
        if chordMode == .off { chord = nil; stylePlayer.setChord(nil); padPlayer.setChord(nil); flash("Chord following off — style plays as written") }
        else { flash(chordMode == .lower ? "Chords: play them on the lower row (left hand)" : "Chords: recognised from everything you play") }
    }

    private func updateChord() {
        guard chordMode != .off else { return }
        let notes = active.values.filter { chordMode == .all || $0.visual < splitNote }.map { Int($0.sounding) }
        guard !notes.isEmpty, let c = ChordDetector.detect(notes), c != chord else { return }   // keep last chord (memory)
        chord = c
        stylePlayer.setChord(c)
        padPlayer.setChord(c)
    }

    // MARK: Imported Yamaha styles
    @Published private(set) var importedFiles: [URL] = StyleLibrary.list() { didSet { refreshRegMatches() } }
    @Published private(set) var imported: YamahaStyle?
    @Published private(set) var styleSection = ""          // e.g. "Main A", "Fill In BB"
    @Published private(set) var styleMain = "A"
    @Published private(set) var styleBeat = -1
    @Published var introOn = false
    @Published var styleKey = 0 { didSet { stylePlayer.setKeyShift(styleKey) } }
    @Published private(set) var mutedParts: Set<UInt8> = []
    private var partOverride: [UInt8: String] = [:]
    var usingImported: Bool { imported != nil }
    var styleName: String { imported?.name ?? rhythm.name }
    var styleMeter: String { imported?.meter ?? rhythm.meter }
    /// Mains the current style offers (built-in styles have A and B).
    var availableMains: [String] { imported?.mains ?? ["A", "B"] }
    var currentMain: String { usingImported ? styleMain : (variation == 0 ? "A" : "B") }
    var targetMain: String? {
        if usingImported { return nil }
        return variationTarget.map { $0 == 0 ? "A" : "B" }
    }
    @Published private(set) var rhythmPlaying = false
    @Published private(set) var currentStep = -1
    @Published private(set) var variation = 0
    @Published private(set) var fillKind = 0              // 0 none, 1 = Fill 1, 2 = Fill 2
    @Published private(set) var variationTarget: Int?     // Main A/B we're switching to
    var fillActive: Bool { fillKind != 0 }

    @Published var syncStartArmed = false
    @Published var syncStop = false

    // MARK: UI state
    private(set) var pressedVisual: Set<Int> { get { lights.pressed } set { lights.pressed = newValue } }
    private(set) var pressedPads: Set<Int> { get { lights.pads } set { lights.pads = newValue } }
    @Published private(set) var status = "Ready — play with your keyboard"
    @Published var showKeyLabels = true
    @Published var showNoteNames = false
    @Published private(set) var midiStatus = "No MIDI device"
    @Published private(set) var keyLabels: [Int: String] = [:]
    @Published private(set) var lowNote = 36
    @Published private(set) var highNote = 84

    // MARK: Recorder
    @Published private(set) var isRecording = false
    @Published private(set) var isPlayingBack = false
    @Published private(set) var recordedCount = 0
    private struct Event { let t: TimeInterval; let drum: Bool; let note: UInt8; let vel: UInt8 }
    private var events: [Event] = []
    private var recordStart = Date()
    private var playbackItems: [DispatchWorkItem] = []

    private enum Source: Hashable { case key(UInt16), mouse(Int), midi(Int) }
    private var active: [Source: (sounding: UInt8, visual: Int)] = [:]
    /// Extra note played with each key while Octave Double is on.
    private var doubled: [Source: UInt8] = [:]
    private var doubledVisual: [Source: Int] = [:]
    /// Each startNote bumps the note's generation; a delayed stop only fires if the note wasn't struck again.
    private var noteGen = [Int](repeating: 0, count: 128)
    private var noteStart = [TimeInterval](repeating: 0, count: 128)
    private static let minNote: TimeInterval = 0.04

    private func strike(_ n: UInt8, _ v: UInt8) {
        noteGen[Int(n)] &+= 1; noteStart[Int(n)] = ProcessInfo.processInfo.systemUptime
        sound.main.startNote(n, withVelocity: v, onChannel: 0)
        if layerOn { sound.layer.startNote(n, withVelocity: v, onChannel: 0) }
    }

    /// Stop a note, but let it sound at least 40 ms so a quick tap is always heard.
    private func release(_ n: UInt8) {
        let age = ProcessInfo.processInfo.systemUptime - noteStart[Int(n)]
        let stop = { [weak self] in
            self?.sound.main.stopNote(n, onChannel: 0); self?.sound.layer.stopNote(n, onChannel: 0)
        }
        if age >= Self.minNote { stop(); return }
        let gen = noteGen[Int(n)]
        DispatchQueue.main.asyncAfter(deadline: .now() + (Self.minNote - age)) { [weak self] in
            guard let self, self.noteGen[Int(n)] == gen else { return }   // struck again: leave it
            stop()
        }
    }

    // MARK: Octave Double — every key also plays the same note an octave up (or down)
    /// 0 = off, +12 = octave up, -12 = octave down
    @Published var octaveDouble: Int = 0 { didSet { if octaveDouble != 0 { lastDouble = octaveDouble } } }
    @Published var lastDouble: Int = UserDefaults.standard.object(forKey: "octaveDouble") as? Int ?? 12 {
        didSet { UserDefaults.standard.set(lastDouble, forKey: "octaveDouble") }
    }
    func toggleOctaveDouble() {
        octaveDouble = octaveDouble == 0 ? lastDouble : 0
        flash(octaveDouble == 0 ? "Octave Double OFF"
              : "Octave Double ON — each key also plays an octave \(octaveDouble > 0 ? "up" : "down")  (' to turn off)")
    }
    private var monitor: Any?
    private var flagsMonitor: Any?
    private var midiClient = MIDIClientRef()
    private var midiPort = MIDIPortRef()
    private var taps: [Date] = []

    var baseNote: Int { 12 * (octave + 1) }
    /// In 3-row layout with a kignit locked, every key steps through the scale.
    var degreeMode: Bool { layout == .threeRow && scale != Scales.off && scaleLock }

    init() {
        sound.setMaster(volume)
        sound.drums.masterGain = SoundEngine.dB(drumVolume)
        applyKeysLevel()
        sequencer.style = rhythm
        sequencer.bpm = bpm
        sequencer.trigger = { [weak self] note, vel in self?.sound.hitDrum(note, velocity: vel); self?.meters.hit("drums", vel) }
        stylePlayer.meters = meters
        padPlayer.meters = meters
        midiPlayer.meters = meters
        if let saved = UserDefaults.standard.string(forKey: "registrationBank"),
           let u = RegistrationLibrary.list().first(where: { $0.lastPathComponent == saved }) {
            registrationBank = try? RegistrationBank.load(u)
        }
        refreshRegMatches()
        if let saved = UserDefaults.standard.string(forKey: "soundBank"),
           let u = SoundBankLibrary.list().first(where: { $0.lastPathComponent == saved }) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in self?.selectBank(u) }
        }
        sequencer.onStep = { [weak self] s, v, f, t in
            guard let self else { return }
            if v != self.variation && s >= 0 { self.flash("Main \(v == 0 ? "A" : "B")") }
            self.currentStep = s; self.variation = v; self.fillKind = f; self.variationTarget = t
        }
        sequencer.onEnded = { [weak self] in self?.rhythmPlaying = false; self?.flash("Ending finished") }
        stylePlayer.onState = { [weak self] section, main, special, beat in
            guard let self else { return }
            if section != self.styleSection && !section.isEmpty { self.flash("\(self.styleName) · \(section)") }
            self.styleSection = section; self.styleMain = main; self.styleBeat = beat
            self.fillKind = section.hasPrefix("Fill") ? (section == "Fill In BA" ? 2 : 1) : 0
        }
        stylePlayer.onEnded = { [weak self] in self?.rhythmPlaying = false; self?.flash("Ending finished") }
        PianoModel.shared = self
        midiPlayer.onFinished = { [weak self] in self?.midiPlaying = false; self?.flash("MIDI file finished") }
        midiPlayer.onNotes = { [weak self] n in self?.midiNotes = n }
        padPlayer.onActive = { [weak self] a in self?.activePads = a }
        if let saved = UserDefaults.standard.string(forKey: "padBank"),
           let u = padFiles.first(where: { $0.lastPathComponent == saved }) {
            DispatchQueue.main.async { [weak self] in self?.selectPadBank(u) }
        }
        if !sound.bankAvailable { status = "⚠️ macOS sound bank not found — sounds will be basic" }
        refreshLabels()

        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp]) { [weak self] e in
            guard let self else { return e }
            return self.handle(e) ? nil : e
        }
        // Left ⌥ = bend down, right ⌥ = bend up (glide back when released)
        flagsMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] e in
            guard let self, e.keyCode == 58 || e.keyCode == 61 else { return e }
            self.bendKey(e.keyCode, down: !self.bendKeysDown.contains(e.keyCode))   // each change toggles that key
            return e
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in self?.sendBendRange() }
        NotificationCenter.default.addObserver(forName: NSApplication.didResignActiveNotification,
                                               object: nil, queue: .main) { [weak self] _ in self?.releaseKeys() }
        setupMIDI()
    }

    private static func loadPads() -> [UInt8] {
        if let a = UserDefaults.standard.array(forKey: "pads") as? [Int], a.count == GMDrums.defaultPads.count {
            return a.map { UInt8(clamping: $0) }
        }
        return GMDrums.defaultPads
    }

    // MARK: - Key → note mapping

    /// Written note for a key (before transpose), plus whether it should be snapped into the kignit.
    private func mapKey(_ code: UInt16, shift: Bool) -> (note: Int, snap: Bool)? {
        switch layout {
        case .twoRow:
            guard let off = KeyMap.chromatic[code] else { return nil }
            return (baseNote + off, scaleLock)
        case .threeRow:
            guard let pos = KeyMap.rowPosition[code] else { return nil }
            let rowBase = baseNote + 12 * pos.row
            if degreeMode {
                let n = scale.intervals.count
                let note = rowBase + root + 12 * (pos.index / n) + scale.intervals[pos.index % n]
                return (note + (shift ? 1 : 0), false)
            }
            return (rowBase + KeyMap.whiteOffset(pos.index) + (shift ? 1 : 0), false)
        }
    }

    private func refreshLabels() {
        var labels: [Int: [String]] = [:]
        let codes: [UInt16] = layout == .twoRow ? Array(KeyMap.chromatic.keys) : KeyMap.rows.flatMap { $0 }
        for c in codes {
            guard let m = mapKey(c, shift: false), let name = KeyMap.names[c] else { continue }
            labels[m.note, default: []].append(name)
            if layout == .threeRow && !degreeMode && isBlack(m.note + 1) {
                labels[m.note + 1, default: []].append("⇧" + name)
            }
        }
        // Prefer the upper-row key when two keys share a note.
        let upper: Set<String> = ["Q", "W", "E", "R", "T", "Y", "U", "I", "O", "P", "[", "]", "2", "3", "5", "6", "7", "9", "0", "="]
        keyLabels = labels.mapValues { names in
            let sorted = names.sorted { (upper.contains($0) ? 0 : 1) < (upper.contains($1) ? 0 : 1) }
            return sorted.prefix(self.layout == .twoRow ? 1 : 2).joined(separator: " ")
        }
        let notes = keyLabels.keys
        let lo = notes.min() ?? baseNote, hi = notes.max() ?? baseNote + 36
        lowNote = max(0, lo - ((lo % 12) + 12) % 12)
        highNote = min(127, hi + (12 - ((hi % 12) + 12) % 12) % 12)
        if highNote - lowNote < 36 { highNote = min(127, lowNote + 36) }
        if midiFileName != nil, let r = midiPlayer.range {       // show the whole piece
            lowNote = min(lowNote, r.lowerBound - ((r.lowerBound % 12) + 12) % 12)
            highNote = max(highNote, min(127, r.upperBound + (12 - ((r.upperBound % 12) + 12) % 12) % 12))
        }
    }

    // MARK: - Keyboard handling

    /// Returns true if the event was consumed.
    private func handle(_ e: NSEvent) -> Bool {
        if e.modifierFlags.contains(.command) || e.modifierFlags.contains(.control) { return false }
        let code = e.keyCode
        let down = e.type == .keyDown
        let shift = e.modifierFlags.contains(.shift)

        switch code {
        case KeyMap.space:
            guard !e.isARepeat else { return true }
            if spaceMode == .toggle {
                if down { sustainLatch.toggle(); flash(sustainLatch ? "Sustain ON (tap Space to turn off)" : "Sustain OFF") }
            } else {
                sustainHeld = down; updateSustain()
            }
            return true
        case KeyMap.tab:
            if down && !e.isARepeat {
                drumMode.toggle(); releaseKeys()
                flash(drumMode ? "Drum Mode — rows Q · A · Z are pads (\(Instruments.drumKits[drumKit].name) kit)" : "Piano Mode")
            }
            return true
        case 122, 120, 99, 118:                       // F1-F4: Multi Pads
            if down && !e.isARepeat { pad([122, 120, 99, 118].firstIndex(of: code)!) }
            return true
        case 96: if down { stopPads() }; return true  // F5: stop pads
        case 39:                                      // ' : Octave Double on/off
            if drumMode { return false }
            if down && !e.isARepeat { toggleOctaveDouble() }
            return true
        case KeyMap.left: if down { shift ? stepStyle(-1) : shiftOctave(-1) }; return true
        case KeyMap.right: if down { shift ? stepStyle(1) : shiftOctave(1) }; return true
        case KeyMap.down: if down { shift ? nudgeTempo(-2) : shiftTranspose(-1) }; return true
        case KeyMap.up: if down { shift ? nudgeTempo(2) : shiftTranspose(1) }; return true
        default: break
        }

        if shift, let i = [UInt16(18), 19, 20, 21].firstIndex(of: code) {
            if down && !e.isARepeat { selectMain(["A", "B", "C", "D"][i]) }
            return true
        }
        if shift && (code == 36 || code == 76) {
            if down && !e.isARepeat { if rhythmPlaying { toggleRhythm() } else { startRhythm(intro: true) } }
            return true
        }
        if let action = KeyMap.actions[code] ?? (layout == .threeRow ? KeyMap.threeRowActions[code] : nil),
           drumMode || !(layout == .twoRow && KeyMap.chromatic[code] != nil) {
            if down && !e.isARepeat { perform(action) }
            return true
        }

        if drumMode {
            if let pad = KeyMap.drumKeys.firstIndex(of: code) {
                if down && !e.isARepeat { hitPad(pad) } else if !down { releasePad(pad) }
                return true
            }
            return KeyMap.names[code] != nil
        }

        if down {
            if !e.isARepeat {
                let lag = (ProcessInfo.processInfo.systemUptime - e.timestamp) * 1000
                if lag > 8 { NSLog("EthioKeys key lag: %.0f ms", lag) }
            }
            if e.isARepeat { return active[.key(code)] != nil || mapKey(code, shift: shift) != nil }
            guard let m = mapKey(code, shift: shift) else { return false }
            noteOn(.key(code), visual: m.note, snap: m.snap)
            return true
        } else {
            if active[.key(code)] != nil { noteOff(.key(code)); return true }
            return mapKey(code, shift: shift) != nil
        }
    }

    func perform(_ a: KeyMap.Action) {
        switch a {
        case .startStop: toggleRhythm()
        case .syncStart: toggleSyncStart()
        case .syncStop: toggleSyncStop()
        case .fill1: fill(1)
        case .fill2: fill(2)
        case .variation: toggleVariation()
        case .ending: ending()
        case .tap: tapTempo()
        case .releaseSustain: releaseSustained()
        }
    }

    // MARK: - Notes

    private func noteOn(_ src: Source, visual: Int, snap: Bool, vel: UInt8? = nil) {
        if active[src] != nil { noteOff(src) }
        var written = visual
        if snap { written = Scales.snap(written, scale: scale, root: root) }
        let n = UInt8(max(0, min(127, written + transpose)))
        let v = vel ?? UInt8(velocity)
        let silent = inChordZone(visual) && !leftSound
        if !silent {
            meters.hit("keys", v)
            strike(n, v)
            let d = Int(n) + octaveDouble
            if octaveDouble != 0, (0...127).contains(d) {
                let dv = UInt8(max(1, Int(Double(v) * 0.85)))      // a touch softer so it blends
                strike(UInt8(d), dv)
                doubled[src] = UInt8(d)
                doubledVisual[src] = visual + octaveDouble
                pressedVisual.insert(visual + octaveDouble)
                record(drum: false, note: UInt8(d), vel: dv)
            }
        }
        active[src] = (n, visual)
        updateChord()
        pressedVisual.insert(visual)
        record(drum: false, note: n, vel: v)
        if syncStartArmed && !rhythmPlaying { syncStartArmed = false; startRhythm() }
    }

    private func noteOff(_ src: Source) {
        guard let a = active.removeValue(forKey: src) else { return }
        if let d = doubled.removeValue(forKey: src),
           !active.values.contains(where: { $0.sounding == d }), !doubled.values.contains(d) {
            release(d)
            record(drum: false, note: d, vel: 0)
        }
        if !active.values.contains(where: { $0.sounding == a.sounding }) && !doubled.values.contains(a.sounding) {
            release(a.sounding)
            record(drum: false, note: a.sounding, vel: 0)
        }
        if let dv = doubledVisual.removeValue(forKey: src),
           !active.values.contains(where: { $0.visual == dv }), !doubledVisual.values.contains(dv) { pressedVisual.remove(dv) }
        if !active.values.contains(where: { $0.visual == a.visual }) && !doubledVisual.values.contains(a.visual) { pressedVisual.remove(a.visual) }
        if active.isEmpty && rhythmPlaying && syncStop {
            stopRhythm()
            syncStartArmed = true
            flash("Sync Stop — rhythm waits for your next note")
        }
    }

    func mouseDown(_ visual: Int) { if active[.mouse(visual)] == nil { noteOn(.mouse(visual), visual: visual, snap: layout == .twoRow && scaleLock) } }
    func mouseUp(_ visual: Int) { noteOff(.mouse(visual)) }

    /// Let go of every held key (e.g. when the window loses focus). Sustain lock stays as it is.
    func releaseKeys() {
        let wasSyncStop = syncStop
        syncStop = false                    // don't let a focus change stop the band
        for k in Array(active.keys) { noteOff(k) }
        syncStop = wasSyncStop
        if spaceMode == .hold { sustainHeld = false; updateSustain() }
        pressedPads.removeAll()
    }

    /// Esc: silence notes that are only ringing because of sustain. Sustain lock stays ON.
    func releaseSustained() {
        let held = Set(active.values.map { $0.sounding }).union(doubled.values)
        for s in [sound.main, sound.layer] {
            s.sendController(64, withValue: 0, onChannel: 0)
            for n in 0...127 where !held.contains(UInt8(n)) { s.stopNote(UInt8(n), onChannel: 0) }
        }
        updateSustain()
        flash(sustainOn ? "Released ringing notes — sustain still ON" : "Released ringing notes")
    }

    func panic() { releaseKeys(); sound.allNotesOff(); updateSustain(); flash("All notes off") }

    private func updateSustain() { sound.setSustain(sustainOn) }

    func shiftOctave(_ d: Int) {
        let o = max(0, min(6, octave + d))
        guard o != octave else { return }
        releaseKeys(); octave = o; flash("Octave \(o)  (lowest key \(noteName(lowNote)))")
    }

    func shiftTranspose(_ d: Int) {
        let t = max(-12, min(12, transpose + d))
        guard t != transpose else { return }
        releaseKeys(); transpose = t; flash("Transpose \(t > 0 ? "+" : "")\(t)")
    }

    func isInScale(visual: Int) -> Bool {
        guard scale != Scales.off else { return false }
        return Scales.contains(visual, scale: scale, root: root)
    }

    // MARK: - Drums

    func hitPad(_ i: Int, vel: UInt8? = nil) {
        guard pads.indices.contains(i) else { return }
        let v = vel ?? UInt8(velocity)
        sound.hitDrum(pads[i], velocity: v)
        meters.hit("drums", v)
        pressedPads.insert(i)
        record(drum: true, note: pads[i], vel: v)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in self?.pressedPads.remove(i) }
    }

    func releasePad(_ i: Int) { pressedPads.remove(i) }
    func setPad(_ i: Int, note: UInt8) { pads[i] = note; sound.hitDrum(note, velocity: 100) }
    func resetPads() { pads = GMDrums.defaultPads }

    // MARK: - Arranger

    func startRhythm(intro: Bool? = nil) {
        guard !rhythmPlaying else { return }
        if let s = imported {
            let withIntro = (intro ?? introOn) && !s.intros.isEmpty
            stylePlayer.start(intro: withIntro)
            rhythmPlaying = true
            flash("▶ \(s.name) · \(withIntro ? "Intro → " : "")Main \(styleMain) · \(Int(bpm)) BPM")
        } else {
            sequencer.start(); rhythmPlaying = true
            flash("▶ \(rhythm.name) \(rhythm.meter) · Main \(variation == 0 ? "A" : "B") · \(Int(bpm)) BPM")
        }
    }

    func stopRhythm() {
        guard rhythmPlaying else { return }
        if usingImported { stylePlayer.stop() } else { sequencer.stop() }
        rhythmPlaying = false
    }

    /// Main A-D (imported) or A/B (built-in). While playing, a fill leads into it.
    func selectMain(_ letter: String) {
        if let s = imported {
            guard s.mains.contains(letter) else { flash("This style has no Main \(letter)"); return }
            stylePlayer.selectMain(letter)
            styleMain = letter
            flash(rhythmPlaying ? "Fill → Main \(letter)" : "Main \(letter)")
        } else if letter == "A" || letter == "B" {
            selectVariation(letter == "A" ? 0 : 1)
        } else {
            flash("Built-in rhythms have Main A and B — import a style for C and D")
        }
    }

    // MARK: - Opening files (menu, drag & drop, Finder "Open With")

    func open(_ urls: [URL]) {
        let known = urls.filter { FilePanels.all.contains($0.pathExtension.lowercased()) }
        if known.isEmpty {
            flash(urls.isEmpty ? "Nothing chosen" : "Can't use \(urls[0].lastPathComponent) — pick a style, .pad, .sf2 or .mid file")
            return
        }
        let styles = urls.filter { StyleLibrary.extensions.contains($0.pathExtension.lowercased()) }
        if !styles.isEmpty { importStyles(styles) }
        let banks = urls.filter { ["sf2", "dls"].contains($0.pathExtension.lowercased()) }
        if !banks.isEmpty { importBanks(banks) }
        let pads = urls.filter { $0.pathExtension.lowercased() == "pad" }
        if !pads.isEmpty { importPads(pads) }
        let rgts = urls.filter { $0.pathExtension.lowercased() == "rgt" }
        if !rgts.isEmpty { importRegistrations(rgts) }
        if let mid = urls.first(where: { ["mid", "midi", "kar", "smf"].contains($0.pathExtension.lowercased()) }) {
            openMidi(mid, autoplay: true)
        }
    }

    func openMidi(_ url: URL, autoplay: Bool) {
        do {
            try midiPlayer.load(url)
            midiFileName = url.deletingPathExtension().lastPathComponent
            refreshLabels()
            flash("MIDI: \(midiFileName!) · \(Int(midiPlayer.duration))s · sound: \(instrument.name)")
            if autoplay { toggleMidi() }
        } catch {
            flash("Couldn't open MIDI file: \(error.localizedDescription)")
        }
    }

    func toggleMidi() {
        if midiPlayer.isPlaying { midiPlayer.stop(); midiPlaying = false; flash("MIDI stopped"); return }
        midiPlayer.play(); midiPlaying = true; flash("▶ \(midiFileName ?? "MIDI") on \(instrument.name)")
    }

    func closeMidi() { midiPlayer.unload(); midiPlaying = false; midiFileName = nil; midiNotes = []; refreshLabels() }

    // MARK: - Imported styles

    func importStyles(_ urls: [URL]) {
        var last: URL?
        var failed: [String] = []
        for u in urls where StyleLibrary.extensions.contains(u.pathExtension.lowercased()) {
            do {
                _ = try YamahaStyle.load(u)            // validate before copying
                last = try StyleLibrary.importFile(u)
            } catch { failed.append(u.lastPathComponent) }
        }
        importedFiles = StyleLibrary.list()
        if let last { selectImported(last) }
        let ok = urls.count - failed.count
        if !failed.isEmpty { flash("Imported \(ok) · couldn't read: " + failed.prefix(3).joined(separator: ", ")) }
        else if ok > 1 { flash("Imported \(ok) styles") }
        else if last == nil { flash("No Yamaha style files (.sty .prs .sst .bcs .pst) found") }
    }

    func selectImported(_ url: URL) {
        do {
            let s = try YamahaStyle.load(url)
            let was = rhythmPlaying
            stopRhythm()
            stylePlayer.load(s)
            imported = s
            styleMain = s.mains.first ?? "A"
            mutedParts = []
            stylePlayer.setChord(chordMode == .off ? nil : chord)
            if let r = stylePlayer.styleReverb { reverb = r }
            partLevels = [:]
            partOverride = [:]
            applyStyleLevels()
            rebuildParts()
            stylePlayer.setKeyShift(styleKey)
            bpm = s.tempo
            flash("Loaded \(s.name) · \(s.meter) · Main \(s.mains.joined(separator: "/"))"
                  + (s.intros.isEmpty ? "" : " · Intro \(s.intros.joined(separator: "/"))"))
            if was { startRhythm() }
        } catch {
            flash("Couldn't open \(url.lastPathComponent): \(error.localizedDescription)")
        }
    }

    func useBuiltIn(_ r: RhythmStyle) {
        let was = rhythmPlaying
        stopRhythm()
        if imported != nil { stylePlayer.unload(); imported = nil; styleSection = ""; parts = []; mutedParts = [] }
        rhythm = r
        if was { startRhythm() }
    }

    func removeImported(_ url: URL) {
        if imported?.url == url { useBuiltIn(rhythm) }
        try? FileManager.default.removeItem(at: url)
        importedFiles = StyleLibrary.list()
    }

    func toggleMute(_ part: UInt8) {
        let on = !mutedParts.contains(part)
        if on { mutedParts.insert(part) } else { mutedParts.remove(part) }
        stylePlayer.setMuted(part, on)
        flash("\(stylePartNames[part] ?? "Part") \(on ? "muted" : "on")")
    }

    /// Solo: hear only this part (click again to hear everything).
    func solo(_ part: UInt8) {
        let others = parts.filter { $0.present && $0.id != part }.map(\.id)
        let isSolo = !mutedParts.contains(part) && others.allSatisfy { mutedParts.contains($0) }
        for p in parts where p.present {
            let mute = isSolo ? false : p.id != part
            if mute != mutedParts.contains(p.id) {
                if mute { mutedParts.insert(p.id) } else { mutedParts.remove(p.id) }
                stylePlayer.setMuted(p.id, mute)
            }
        }
        flash(isSolo ? "All parts on" : "Solo: \(stylePartNames[part] ?? "")")
    }

    func partVoiceName(_ part: UInt8) -> String {
        guard let v = stylePlayer.voice(forPart: part)?.voice else { return "—" }
        if let o = partOverride[part] { return o }
        if v.isDrum { return v.msb == 126 ? "World Kit → Standard" : (GMNames.kits[v.program] ?? "Standard Kit") }
        return Instruments.all.first { $0.program == v.program }?.name ?? GMNames.all[Int(v.program) & 127]
    }

    func setPartVoice(_ part: UInt8, _ i: Instrument) {
        stylePlayer.setVoice(part: part, program: i.program)
        partOverride[part] = i.name
        applyStyleLevels()
        rebuildParts()
        flash("\(stylePartNames[part] ?? "Part") → \(i.name)")
    }

    func toggleRhythm() {
        if rhythmPlaying { stopRhythm(); flash("■ Rhythm stopped") } else { syncStartArmed = false; startRhythm() }
    }

    func toggleSyncStart() {
        if rhythmPlaying { stopRhythm(); syncStartArmed = true }
        else { syncStartArmed.toggle() }
        flash(syncStartArmed ? "Sync Start armed — rhythm starts with your first note" : "Sync Start off")
    }

    func toggleSyncStop() {
        syncStop.toggle()
        flash(syncStop ? "Sync Stop ON — rhythm stops when you let go of all keys" : "Sync Stop OFF")
    }

    func fill(_ kind: Int) {
        guard rhythmPlaying else { flash("Start the rhythm first (Enter)"); return }
        if let s = imported {
            if !s.sections.keys.contains(where: { $0.hasPrefix("Fill In") }) { flash("This style has no fills"); return }
            stylePlayer.fill(kind)
            return
        }
        sequencer.fill(kind)
        flash(kind == 1 ? (rhythm.usesKebero ? "Fill 1 — kebero roll" : "Fill 1 — snare roll") : "Fill 2 — tom run")
    }

    func toggleVariation() {
        if let s = imported {
            let mains = s.mains
            let i = mains.firstIndex(of: styleMain) ?? 0
            selectMain(mains[(i + 1) % max(1, mains.count)])
            return
        }
        if rhythmPlaying {
            let to = 1 - (variationTarget ?? variation)
            if to == variation && variationTarget != nil { return }   // already heading back; ignore double taps
            sequencer.fill(1, switchVariation: true)
            variationTarget = to
            flash("Fill → Main \(to == 0 ? "A" : "B") on the next bar")
        } else {
            sequencer.setVariation(1 - variation); variation = 1 - variation
            flash("Main \(variation == 0 ? "A" : "B")")
        }
    }

    func selectVariation(_ v: Int) {
        guard v != (variationTarget ?? variation) else { return }
        toggleVariation()
    }

    func ending() {
        guard rhythmPlaying else { return }
        if usingImported { stylePlayer.ending() } else { sequencer.ending() }
        syncStartArmed = false
        flash("Ending…")
    }

    func stepStyle(_ d: Int) {
        if let cur = imported, let i = importedFiles.firstIndex(of: cur.url) {
            selectImported(importedFiles[(i + d + importedFiles.count) % importedFiles.count]); return
        }
        guard let i = Rhythms.all.firstIndex(of: rhythm) else { return }
        useBuiltIn(Rhythms.all[(i + d + Rhythms.all.count) % Rhythms.all.count])
        flash("Rhythm: \(rhythm.name) (\(rhythm.meter))")
    }

    func nudgeTempo(_ d: Double) { bpm = max(40, min(320, bpm + d)); flash("Tempo \(Int(bpm))") }

    func tapTempo() {
        let now = Date()
        taps = taps.filter { now.timeIntervalSince($0) < 2.5 } + [now]
        guard taps.count >= 2 else { flash("Tap tempo… keep tapping \\"); return }
        let gaps = zip(taps.dropFirst(), taps).map { $0.timeIntervalSince($1) }
        bpm = max(40, min(320, (60 / (gaps.reduce(0, +) / Double(gaps.count))).rounded()))
        flash("Tempo \(Int(bpm)) (tap)")
    }

    // MARK: - Recorder

    private func record(drum: Bool, note: UInt8, vel: UInt8) {
        guard isRecording else { return }
        events.append(Event(t: Date().timeIntervalSince(recordStart), drum: drum, note: note, vel: vel))
        recordedCount = events.count
    }

    func toggleRecord() {
        if isRecording { isRecording = false; flash("Recorded \(events.filter { $0.vel > 0 }.count) notes") }
        else { stopPlayback(); events = []; recordedCount = 0; recordStart = Date(); isRecording = true; flash("● Recording…") }
    }

    func togglePlayback() {
        if isPlayingBack { stopPlayback(); return }
        guard !events.isEmpty else { flash("Nothing recorded yet"); return }
        if isRecording { toggleRecord() }
        isPlayingBack = true
        for ev in events {
            let item = DispatchWorkItem { [weak self] in
                guard let self else { return }
                if ev.drum { if ev.vel > 0 { self.sound.hitDrum(ev.note, velocity: ev.vel) } }
                else if ev.vel > 0 {
                    self.sound.main.startNote(ev.note, withVelocity: ev.vel, onChannel: 0)
                    if self.layerOn { self.sound.layer.startNote(ev.note, withVelocity: ev.vel, onChannel: 0) }
                } else {
                    self.sound.main.stopNote(ev.note, onChannel: 0); self.sound.layer.stopNote(ev.note, onChannel: 0)
                }
            }
            playbackItems.append(item)
            DispatchQueue.main.asyncAfter(deadline: .now() + ev.t, execute: item)
        }
        let end = DispatchWorkItem { [weak self] in self?.isPlayingBack = false; self?.playbackItems = [] }
        playbackItems.append(end)
        DispatchQueue.main.asyncAfter(deadline: .now() + (events.last?.t ?? 0) + 0.3, execute: end)
        flash("▶ Playing recording")
    }

    private func stopPlayback() {
        playbackItems.forEach { $0.cancel() }
        playbackItems = []
        if isPlayingBack { sound.allNotesOff(); updateSustain() }
        isPlayingBack = false
    }

    func flash(_ s: String) { status = s }

    // MARK: - MIDI keyboard input

    private func setupMIDI() {
        let st = MIDIClientCreateWithBlock("EthioKeys" as CFString, &midiClient) { [weak self] notif in
            if notif.pointee.messageID == .msgSetupChanged {
                DispatchQueue.main.async { self?.connectMIDISources() }
            }
        }
        guard st == noErr else { return }
        MIDIInputPortCreateWithProtocol(midiClient, "Input" as CFString, ._1_0, &midiPort) { [weak self] list, _ in
            for packet in list.unsafeSequence() {
                for word in packet.words() {
                    guard word >> 28 == 0x2 else { continue }
                    let s = UInt8((word >> 16) & 0xF0)
                    let d1 = Int((word >> 8) & 0x7F)
                    let d2 = UInt8(word & 0x7F)
                    DispatchQueue.main.async { self?.midiMessage(s, d1, d2) }
                }
            }
        }
        connectMIDISources()
    }

    private func connectMIDISources() {
        var names: [String] = []
        for i in 0..<MIDIGetNumberOfSources() {
            let src = MIDIGetSource(i)
            MIDIPortConnectSource(midiPort, src, nil)
            var cf: Unmanaged<CFString>?
            if MIDIObjectGetStringProperty(src, kMIDIPropertyDisplayName, &cf) == noErr, let s = cf?.takeRetainedValue() {
                names.append(s as String)
            }
        }
        midiStatus = names.isEmpty ? "No MIDI device" : "MIDI: " + names.joined(separator: ", ")
    }

    private func midiMessage(_ st: UInt8, _ d1: Int, _ d2: UInt8) {
        switch st {
        case 0x90 where d2 > 0: noteOn(.midi(d1), visual: d1, snap: scaleLock, vel: d2)
        case 0x80, 0x90: noteOff(.midi(d1))
        case 0xB0 where d1 == 64: sustainHeld = d2 >= 64; updateSustain()
        case 0xB0 where d1 == 1: modulation = Double(d2) / 127
        case 0xE0: setBend(Double(Int(d2) << 7 | d1 - 8192) / 8192)
        default: break
        }
    }
}
