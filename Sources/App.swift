import SwiftUI
import AppKit

@main
struct EthioKeysApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject private var model = PianoModel()

    var body: some Scene {
        Window("Ethio Keys", id: "main") {
            ContentView(m: model)
                .frame(minWidth: 1240, minHeight: 720)
                .preferredColorScheme(.dark)
        }
        .defaultSize(width: 1340, height: 860)
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(after: .newItem) {
                Button("Import Files…") { FilePanels.importAny(model) }.keyboardShortcut("i", modifiers: .command)
                Button("Import Folder…") { FilePanels.importFolder(model) }.keyboardShortcut("i", modifiers: [.command, .shift])
                Button("Open MIDI File…") { FilePanels.openMidi(model) }.keyboardShortcut("o", modifiers: .command)
                Button("Show / Hide Mixer") { model.showMixer.toggle() }.keyboardShortcut("m", modifiers: [.command, .shift])
                Button("Show Style Library in Finder") { NSWorkspace.shared.open(StyleLibrary.folder) }
            }
            CommandMenu("Play") {
                Button("Start / Stop Rhythm  (Enter)") { model.toggleRhythm() }
                Button("Sync Start  (1)") { model.toggleSyncStart() }
                Button("Fill 1  (4)") { model.fill(1) }
                Button("Fill 2  (8)") { model.fill(2) }
                Button("Main A / B  (-)") { model.toggleVariation() }
                Button("Ending  (Delete)") { model.ending() }
                Divider()
                Button("Record") { model.toggleRecord() }.keyboardShortcut("r", modifiers: [.command, .option])
                Button("Play Recording") { model.togglePlayback() }.keyboardShortcut("p", modifiers: [.command, .option])
                Divider()
                Button("All Notes Off (Panic)") { model.panic() }.keyboardShortcut(".", modifiers: .command)
            }
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var pendingURLs: [URL] = []
    func application(_ application: NSApplication, open urls: [URL]) {
        if let m = PianoModel.shared { m.open(urls) } else { pendingURLs += urls }
    }
    func applicationDidFinishLaunching(_ n: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        if !pendingURLs.isEmpty {
            let u = pendingURLs; pendingURLs = []
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { PianoModel.shared?.open(u) }
        }
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ s: NSApplication) -> Bool { true }
}

// MARK: - Palette

enum Palette {
    static let bg = Color(red: 0.067, green: 0.075, blue: 0.09)
    static let card = Color(red: 0.11, green: 0.12, blue: 0.145)
    static let line = Color.white.opacity(0.07)
    static let green = Color(red: 0.03, green: 0.62, blue: 0.27)
    static let yellow = Color(red: 0.99, green: 0.84, blue: 0.10)
    static let red = Color(red: 0.88, green: 0.16, blue: 0.18)
    static let dim = Color.white.opacity(0.55)
}

// MARK: - Main view

struct ContentView: View {
    @ObservedObject var m: PianoModel

    var body: some View {
        VStack(spacing: 12) {
            header
            HStack(alignment: .top, spacing: 12) {
                soundCard
                keysCard
                scaleCard
                rhythmCard
                arrangerCard
            }
            .fixedSize(horizontal: false, vertical: true)
            if m.showMixer { MixerPanel(m: m).transition(.move(edge: .top).combined(with: .opacity)) }
            PadBar(m: m)
            if !m.registrationFiles.isEmpty { RegistrationBar(m: m) }
            Group {
                if m.drumMode { DrumPadGrid(m: m, lights: m.lights) } else {
                    HStack(spacing: 8) { WheelsPanel(m: m); PianoKeyboard(m: m, lights: m.lights) }
                }
            }
            .frame(minHeight: m.showMixer ? (m.registrationFiles.isEmpty ? 150 : 96) : 200, maxHeight: .infinity)
            footer
        }
        .padding(16)
        .background(Palette.bg)
        .onDrop(of: [.fileURL], isTargeted: nil) { providers in
            for p in providers {
                _ = p.loadObject(ofClass: URL.self) { url, _ in
                    if let url { DispatchQueue.main.async { m.open([url]) } }
                }
            }
            return true
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 12) {
            HStack(spacing: 3) {
                ForEach([Palette.green, Palette.yellow, Palette.red], id: \.self) { c in
                    RoundedRectangle(cornerRadius: 2).fill(c).frame(width: 5, height: 22)
                }
            }
            VStack(alignment: .leading, spacing: 0) {
                Text("Ethio Keys").font(.system(size: 20, weight: .bold, design: .rounded))
                Text("ኢትዮ ኪቦርድ · virtual piano & rhythm").font(.system(size: 11)).foregroundColor(Palette.dim)
            }
            Spacer()
            Text(m.status)
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .lineLimit(1)
                .padding(.horizontal, 12).padding(.vertical, 6)
                .background(Capsule().fill(Palette.card))
            Spacer()
            if let name = m.midiFileName {
                HStack(spacing: 6) {
                    Button(action: m.toggleMidi) { Image(systemName: m.midiPlaying ? "stop.fill" : "play.fill") }
                        .buttonStyle(.borderless)
                    Text("MIDI: " + name).font(.system(size: 11, weight: .semibold)).lineLimit(1).frame(maxWidth: 160)
                    Button(action: m.closeMidi) { Image(systemName: "xmark.circle.fill") }.buttonStyle(.borderless)
                }
                .padding(.horizontal, 8).padding(.vertical, 4)
                .background(Capsule().fill(Color.purple.opacity(0.25)))
            }
            Button { withAnimation(.easeOut(duration: 0.18)) { m.showMixer.toggle() } } label: {
                Label("Mixer", systemImage: "slider.vertical.3").font(.system(size: 11, weight: .bold))
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .background(Capsule().fill(m.showMixer ? Palette.yellow.opacity(0.9) : Color.white.opacity(0.08)))
                    .foregroundColor(m.showMixer ? .black : .white)
            }.buttonStyle(.plain).help("Show / hide the mixer (⌘⇧M)")
            Button { FilePanels.importAny(m) } label: {
                Label("Import", systemImage: "square.and.arrow.down").font(.system(size: 11, weight: .bold))
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .background(Capsule().fill(Color.white.opacity(0.08)))
                    .foregroundColor(.white)
            }.buttonStyle(.plain).help("Import styles, Multi Pads, SoundFonts (.sf2) or MIDI files (⌘I) — or drag them onto the window")
            if m.chordMode != .off {
                HStack(spacing: 6) {
                    Text("CHORD").font(.system(size: 9, weight: .heavy)).foregroundColor(.black.opacity(0.6))
                    Text(m.chord?.name ?? "—").font(.system(size: 15, weight: .heavy, design: .rounded))
                        .foregroundColor(.black).frame(minWidth: 44)
                }
                .padding(.horizontal, 10).padding(.vertical, 3)
                .background(Capsule().fill(Color.cyan.opacity(0.85)))
                .help(m.chordMode == .lower ? "Play chords on the lower row (tinted keys)" : "Chords from all keys")
            }
            Pill(text: m.drumMode ? "DRUM MODE" : "PIANO", color: m.drumMode ? Palette.red : Palette.green)
            Pill(text: m.sustainOn ? "SUSTAIN ON" : "sustain off", color: m.sustainOn ? Palette.yellow : .gray.opacity(0.5))
            Menu {
                Button((m.octaveDouble == 0 ? "✓ " : "") + "Off") { m.octaveDouble = 0 }
                Button((m.octaveDouble == 12 ? "✓ " : "") + "Add octave up  (C4 → C4 + C5)") { m.octaveDouble = 12 }
                Button((m.octaveDouble == -12 ? "✓ " : "") + "Add octave down  (C4 → C4 + C3)") { m.octaveDouble = -12 }
            } label: {
                Text(m.octaveDouble == 0 ? "octave ×2 off" : "OCTAVE ×2 " + (m.octaveDouble > 0 ? "↑" : "↓"))
                    .font(.system(size: 10, weight: .bold)).tracking(0.5)
            } primaryAction: { m.toggleOctaveDouble() }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(Capsule().fill((m.octaveDouble != 0 ? Color.orange : Color.gray).opacity(m.octaveDouble != 0 ? 0.3 : 0.22)))
            .overlay(Capsule().stroke((m.octaveDouble != 0 ? Color.orange : Color.gray.opacity(0.5)).opacity(0.8)))
            .help("Octave Double: every key also plays the same note an octave up (or down). Press ' to toggle; click the arrow side for up/down.")
            if m.syncStartArmed { Pill(text: "SYNC START", color: Palette.yellow) }
            Pill(text: "MAIN \(m.currentMain)" + (m.targetMain.map { " → " + $0 } ?? ""), color: .blue)
            Text(m.midiStatus).font(.system(size: 11)).foregroundColor(Palette.dim).lineLimit(1).frame(maxWidth: 150)
        }
    }

    // MARK: Cards

    private func instrumentMenu(_ current: Instrument, _ set: @escaping (Instrument) -> Void) -> some View {
        Menu {
            ForEach(Instruments.groups, id: \.self) { g in
                Section(g) {
                    ForEach(Instruments.all.filter { $0.group == g }) { i in Button(i.name) { set(i) } }
                }
            }
        } label: { Text(current.name).frame(maxWidth: .infinity, alignment: .leading) }
        .menuStyle(.borderlessButton)
    }

    private var soundCard: some View {
        Card(title: "Sound") {
            instrumentMenu(m.instrument) { m.instrument = $0 }
                .padding(6).background(RoundedRectangle(cornerRadius: 6).fill(Color.white.opacity(0.06)))
            HStack {
                Toggle("Layer", isOn: $m.layerOn).toggleStyle(.switch).controlSize(.mini).fixedSize()
                instrumentMenu(m.layerInstrument) { m.layerInstrument = $0 }.font(.system(size: 11)).disabled(!m.layerOn)
            }
            LabeledSlider(label: "Layer mix", value: $m.layerLevel, range: 0...1).disabled(!m.layerOn)
            HStack(spacing: 6) {
                Text("Sounds").font(.system(size: 11)).foregroundColor(Palette.dim)
                Menu {
                    Button((m.bankName == "macOS built-in" ? "✓ " : "") + "macOS built-in") { m.selectBank(nil) }
                    if !m.bankFiles.isEmpty { Divider() }
                    ForEach(m.bankFiles, id: \.self) { u in
                        let n = u.deletingPathExtension().lastPathComponent
                        Button((m.bankName == n ? "✓ " : "") + n) { m.selectBank(u) }
                    }
                    Divider()
                    Button("Import SoundFont (.sf2)…") { FilePanels.importBank(m) }
                    Button("Show SoundFonts folder") { NSWorkspace.shared.open(SoundBankLibrary.folder) }
                } label: { Text(m.bankName).font(.system(size: 11, weight: .semibold)).lineLimit(1) }
                .menuStyle(.borderlessButton)
                .help("Sound bank used by every instrument: load a General MIDI SoundFont for better sounds")
            }
            LabeledSlider(label: "Reverb", value: $m.reverb, range: 0...80)
            LabeledSlider(label: "Velocity", value: $m.velocity, range: 20...127)
        }
        .frame(width: 215)
    }

    private var keysCard: some View {
        Card(title: "Keys") {
            Picker("", selection: $m.layout) {
                ForEach(Layout.allCases) { Text($0.rawValue).tag($0) }
            }.labelsHidden().controlSize(.small)
            StepperRow(label: "Octave", value: "\(m.octave)", hint: "← →",
                       minus: { m.shiftOctave(-1) }, plus: { m.shiftOctave(1) })
            StepperRow(label: "Transpose", value: (m.transpose > 0 ? "+" : "") + "\(m.transpose)", hint: "↓ ↑",
                       minus: { m.shiftTranspose(-1) }, plus: { m.shiftTranspose(1) })
            Divider().overlay(Palette.line)
            HStack {
                Toggle("Sustain", isOn: $m.sustainLatch).toggleStyle(.switch).controlSize(.small).fixedSize()
                Spacer()
                Button("Release (Esc)") { m.releaseSustained() }.controlSize(.small)
            }
            Picker("Space", selection: $m.spaceMode) {
                ForEach(SpaceMode.allCases) { Text($0.rawValue).tag($0) }
            }.controlSize(.small)
            HStack {
                Toggle("Labels", isOn: $m.showKeyLabels).toggleStyle(.switch).controlSize(.mini).fixedSize()
                Toggle("Notes", isOn: $m.showNoteNames).toggleStyle(.switch).controlSize(.mini).fixedSize()
            }
        }
        .frame(width: 235)
    }

    private var scaleCard: some View {
        Card(title: "Kignit · ቅኝት") {
            Picker("", selection: $m.scale) {
                ForEach(Scales.all) { s in Text(s.name).tag(s) }
            }.labelsHidden()
            Picker("Root", selection: $m.root) {
                ForEach(0..<12, id: \.self) { i in Text(noteNames[i]).tag(i) }
            }.disabled(m.scale == Scales.off)
            Toggle("Lock keys to scale", isOn: $m.scaleLock).toggleStyle(.switch).controlSize(.small)
                .disabled(m.scale == Scales.off)
            Text(m.scale.note).font(.system(size: 11)).foregroundColor(Palette.dim)
                .fixedSize(horizontal: false, vertical: true)
            if m.scale != Scales.off {
                Text(m.scale.intervals.map { noteNames[(m.root + $0) % 12] }.joined(separator: " · "))
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundColor(Palette.yellow)
                if m.degreeMode {
                    Text("3-Row: every key steps through the kignit").font(.system(size: 10)).foregroundColor(Palette.dim)
                }
            }
        }
        .frame(width: 200)
    }

    private var rhythmCard: some View {
        Card(title: "Rhythm · \(m.styleMeter)") {
            Menu {
                Section("Imported styles") {
                    ForEach(m.importedFiles, id: \.self) { u in
                        Button((m.imported?.url == u ? "✓ " : "") + u.deletingPathExtension().lastPathComponent) { m.selectImported(u) }
                    }
                    Button("Import files…  (⌘I)") { FilePanels.importAny(m) }
                }
                ForEach(Rhythms.groups, id: \.self) { g in
                    Section(g) {
                        ForEach(Rhythms.all.filter { $0.group == g }) { r in
                            Button((!m.usingImported && m.rhythm == r ? "✓ " : "") + r.name) { m.useBuiltIn(r) }
                        }
                    }
                }
            } label: {
                Text((m.usingImported ? "★ " : "") + m.styleName).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
            }
            .menuStyle(.borderlessButton)
            .padding(5).background(RoundedRectangle(cornerRadius: 6).fill(Color.white.opacity(0.06)))
            Button(action: m.toggleRhythm) {
                Label(m.rhythmPlaying ? "Stop  (Enter)" : "Play  (Enter)", systemImage: m.rhythmPlaying ? "stop.fill" : "play.fill")
                    .frame(maxWidth: .infinity)
            }
            .tint(m.rhythmPlaying ? Palette.red : Palette.green)
            .buttonStyle(.borderedProminent)
            LabeledSlider(label: "Tempo \(Int(m.bpm))", value: $m.bpm, range: 40...320)
            LabeledSlider(label: "Drums", value: $m.drumVolume, range: 0...2)
            Picker("Kit", selection: $m.drumKit) {
                ForEach(Instruments.drumKits.indices, id: \.self) { i in Text(Instruments.drumKits[i].name).tag(i) }
            }.controlSize(.small)
            if m.usingImported {
                HStack(spacing: 6) {
                    Text(m.styleSection.isEmpty ? "Stopped" : m.styleSection)
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .foregroundColor(m.fillActive ? Palette.red : Palette.yellow).lineLimit(1)
                    Spacer()
                    ForEach(0..<(m.imported?.beatsPerBar ?? 4), id: \.self) { b in
                        Circle().fill(b == m.styleBeat ? Palette.yellow : Color.white.opacity(0.2)).frame(width: 8, height: 8)
                    }
                }
                AccompKeyRow(m: m)
            } else {
            HStack(spacing: 3) {
                ForEach(0..<m.rhythm.steps, id: \.self) { s in
                    Circle()
                        .fill(s == m.currentStep ? (m.fillActive ? Palette.red : Palette.yellow)
                              : (s % m.rhythm.stepsPerBeat == 0 ? Color.white.opacity(0.35) : Color.white.opacity(0.12)))
                        .frame(width: 8, height: 8)
                }
            }
            }
            HStack {
                Button(action: m.toggleRecord) {
                    Label(m.isRecording ? "Stop" : "Rec", systemImage: m.isRecording ? "stop.circle.fill" : "record.circle")
                }.foregroundColor(m.isRecording ? Palette.red : nil)
                Button(action: m.togglePlayback) {
                    Label(m.isPlayingBack ? "Stop" : "Play take", systemImage: m.isPlayingBack ? "stop.fill" : "play")
                }.disabled(m.recordedCount == 0 && !m.isPlayingBack)
            }.controlSize(.small)
        }
        .frame(width: 235)
    }

    private var arrangerCard: some View {
        Card(title: "Arranger") {
            HStack(spacing: 6) {
                ArrButton(title: "Sync Start", key: "1", on: m.syncStartArmed) { m.toggleSyncStart() }
                ArrButton(title: "Sync Stop", key: "`", on: m.syncStop) { m.syncStop.toggle() }
            }
            HStack(spacing: 4) {
                ForEach(["A", "B", "C", "D"], id: \.self) { l in
                    let i = ["A", "B", "C", "D"].firstIndex(of: l)! + 1
                    ArrButton(title: m.targetMain == l ? "\(l) ◂" : "Main \(l)", key: "⇧\(i)",
                              on: m.currentMain == l, pending: m.targetMain == l) { m.selectMain(l) }
                        .disabled(!m.availableMains.contains(l))
                        .opacity(m.availableMains.contains(l) ? 1 : 0.35)
                }
            }
            if m.usingImported && !(m.imported?.intros.isEmpty ?? true) {
                Toggle("Start with Intro  (⇧Enter = once)", isOn: $m.introOn).toggleStyle(.switch).controlSize(.mini)
            }
            HStack(spacing: 6) {
                ArrButton(title: m.usingImported ? "Fill 1" : (m.rhythm.usesKebero ? "Fill 1 kebero" : "Fill 1"), key: m.layout == .threeRow ? "3 / 4" : "4",
                          on: m.fillKind == 1) { m.fill(1) }
                ArrButton(title: m.usingImported ? "Fill 2 break" : "Fill 2 toms", key: "8", on: m.fillKind == 2) { m.fill(2) }
            }
            HStack(spacing: 6) {
                ArrButton(title: "Ending", key: "Delete", on: false) { m.ending() }
                ArrButton(title: "Tap tempo", key: "\\", on: false) { m.tapTempo() }
            }
            HStack(spacing: 8) {
                Text("Chords").font(.system(size: 11, weight: .semibold))
                Picker("", selection: $m.chordMode) {
                    ForEach(PianoModel.ChordMode.allCases) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.segmented).labelsHidden().controlSize(.small)
                Toggle("Hear", isOn: $m.leftSound).toggleStyle(.switch).controlSize(.mini)
                    .help("Also play the chord keys on the piano (off = they only steer the style)")
                    .disabled(m.chordMode != .lower)
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 12) {
            if m.drumMode {
                Hint("Q-row · A-row · Z-row", "drum pads")
                Hint("right-click pad", "change sound")
            } else if m.layout == .twoRow {
                Hint("Z S X D C…", "lower")
                Hint("Q 2 W 3 E…", "upper")
            } else {
                Hint("Z · A · Q rows", "3 octaves")
                Hint("Shift", "sharp")
            }
            Hint("Enter", "start/stop")
            Hint("Space", m.spaceMode == .toggle ? "sustain on/off" : "hold sustain")
            Hint("Esc", "release")
            Hint("'", "octave ×2")
            Hint("Tab", "drums")
            Hint("← →", "octave")
            Hint("↓ ↑", "transpose")
            Hint("⇧← →", "style")
            Hint("⇧↓ ↑", "tempo")
            Spacer(minLength: 0)
        }
    }
}

// MARK: - Piano keyboard

struct PianoKeyboard: View {
    @ObservedObject var m: PianoModel
    @ObservedObject var lights: KeyLights

    var body: some View {
        GeometryReader { geo in
            let notes = Array(m.lowNote...m.highNote)
            let whites = notes.filter { !isBlack($0) }
            let w = geo.size.width / CGFloat(max(1, whites.count))
            let h = geo.size.height
            ZStack(alignment: .topLeading) {
                HStack(spacing: 0) {
                    ForEach(whites, id: \.self) { n in key(n, black: false, width: w, height: h) }
                }
                ForEach(notes.filter { isBlack($0) }, id: \.self) { n in
                    let idx = whites.firstIndex(of: n - 1) ?? 0
                    key(n, black: true, width: w * 0.62, height: h * 0.62)
                        .offset(x: CGFloat(idx + 1) * w - w * 0.31)
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Palette.line))
    }

    @ViewBuilder
    private func key(_ n: Int, black: Bool, width: CGFloat, height: CGFloat) -> some View {
        let fromFile = lights.midi.contains(n) && !lights.pressed.contains(n)
        let pressed = lights.pressed.contains(n) || fromFile
        let inScale = m.isInScale(visual: n)
        let label = m.showKeyLabels ? m.keyLabels[n] : nil

        ZStack(alignment: .bottom) {
            RoundedRectangle(cornerRadius: black ? 4 : 5)
                .fill(fill(black: black, pressed: pressed, inScale: inScale))
                .overlay(RoundedRectangle(cornerRadius: black ? 4 : 5).fill(Color.purple.opacity(fromFile ? 0.75 : 0)))
                .overlay(RoundedRectangle(cornerRadius: black ? 4 : 5)
                    .fill(Color.cyan.opacity(m.inChordZone(n) && !pressed ? (black ? 0.18 : 0.13) : 0)))
                .overlay(RoundedRectangle(cornerRadius: black ? 4 : 5).stroke(Color.black.opacity(0.55), lineWidth: 1))
                .shadow(color: .black.opacity(black ? 0.5 : 0), radius: 2, y: 2)
            VStack(spacing: 2) {
                if let label {
                    Text(label)
                        .font(.system(size: black ? 9 : 12, weight: .bold, design: .rounded))
                        .minimumScaleFactor(0.6).lineLimit(1)
                        .foregroundColor(black ? .white.opacity(0.9) : .black.opacity(0.75))
                }
                if m.showNoteNames || (n % 12 == 0 && !black) {
                    Text(noteName(n)).font(.system(size: 9, weight: .medium))
                        .foregroundColor(black ? .white.opacity(0.6) : .black.opacity(0.45))
                }
            }
            .padding(.bottom, 6).padding(.horizontal, 1)
        }
        .frame(width: width, height: height)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { _ in m.mouseDown(n) }
            .onEnded { _ in m.mouseUp(n) })
    }

    private func fill(black: Bool, pressed: Bool, inScale: Bool) -> LinearGradient {
        let colors: [Color]
        if pressed {
            colors = [Palette.yellow, Palette.yellow.opacity(0.75)]
        } else if inScale {
            colors = black ? [Color(red: 0.05, green: 0.35, blue: 0.17), Color(red: 0.02, green: 0.22, blue: 0.1)]
                           : [Color(red: 0.86, green: 0.97, blue: 0.89), Color(red: 0.72, green: 0.92, blue: 0.78)]
        } else {
            colors = black ? [Color(white: 0.2), Color(white: 0.05)] : [Color(white: 0.99), Color(white: 0.88)]
        }
        return LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom)
    }
}

// MARK: - Drum pads (Tab mode)

struct DrumPadGrid: View {
    @ObservedObject var m: PianoModel
    @ObservedObject var lights: KeyLights
    private let rowTitles = ["Q row · cymbals & shakers", "A row · kebero & toms", "Z row · kicks & snares"]

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Text("\(Instruments.drumKits[m.drumKit].name) kit  ·  right-click a pad to change its sound")
                    .font(.system(size: 11)).foregroundColor(Palette.dim)
                Spacer()
                Button("Reset pads") { m.resetPads() }.controlSize(.small)
                Button("Back to piano (Tab)") { m.drumMode = false }.controlSize(.small)
            }
            ForEach(0..<3, id: \.self) { row in
                HStack(spacing: 8) {
                    Text(rowTitles[row]).font(.system(size: 9, weight: .bold)).foregroundColor(Palette.dim)
                        .frame(width: 70, alignment: .leading).lineLimit(3)
                    ForEach(0..<8, id: \.self) { col in
                        let i = row * 8 + col
                        PadView(name: GMDrums.name(m.pads[i]), keyHint: KeyMap.names[KeyMap.drumKeys[i]] ?? "",
                                lit: lights.pads.contains(i), row: row)
                            .onTapGesture { m.hitPad(i) }
                            .contextMenu {
                                ForEach(GMDrums.groups, id: \.0) { group in
                                    Menu(group.0) {
                                        ForEach(group.1, id: \.self) { n in
                                            Button(GMDrums.name(n) + (m.pads[i] == n ? "  ✓" : "")) { m.setPad(i, note: n) }
                                        }
                                    }
                                }
                            }
                    }
                }
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 10).fill(Palette.card))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Palette.line))
    }
}

struct PadView: View {
    let name: String, keyHint: String
    let lit: Bool
    let row: Int
    var body: some View {
        let tint = [Palette.yellow, Palette.green, Palette.red][row]
        VStack(spacing: 4) {
            Text(keyHint).font(.system(size: 18, weight: .heavy, design: .rounded))
            Text(name).font(.system(size: 11, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7)
                .foregroundColor(.white.opacity(0.75))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: 10).fill(lit ? tint.opacity(0.85) : tint.opacity(0.12)))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(lit ? Color.white : tint.opacity(0.4), lineWidth: lit ? 2 : 1))
        .contentShape(Rectangle())
        .animation(.easeOut(duration: 0.1), value: lit)
    }
}

// MARK: - Small components

struct Card<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased()).font(.system(size: 10, weight: .bold)).tracking(1).foregroundColor(Palette.dim)
            content
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(RoundedRectangle(cornerRadius: 12).fill(Palette.card))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Palette.line))
    }
}

struct ArrButton: View {
    let title: String, key: String, on: Bool
    var pending = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(spacing: 1) {
                Text(title).font(.system(size: 11, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                Text(key).font(.system(size: 9, weight: .bold, design: .monospaced)).foregroundColor(Palette.dim)
            }
            .frame(maxWidth: .infinity, minHeight: 34)
            .background(RoundedRectangle(cornerRadius: 7).fill(on ? Palette.green.opacity(0.55) : Color.white.opacity(0.07)))
            .overlay(RoundedRectangle(cornerRadius: 7).stroke(pending ? Palette.yellow : (on ? Palette.green : Palette.line),
                                                              lineWidth: pending ? 2 : 1))
        }
        .buttonStyle(.plain)
    }
}

struct LabeledSlider: View {
    let label: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    var body: some View {
        HStack(spacing: 6) {
            Text(label).font(.system(size: 11)).foregroundColor(Palette.dim).frame(width: 70, alignment: .leading)
            Slider(value: $value, in: range).controlSize(.small)
        }
    }
}

struct StepperRow: View {
    let label: String, value: String, hint: String
    let minus: () -> Void, plus: () -> Void
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 0) {
                Text(label).font(.system(size: 12)).fixedSize()
                Text(hint).font(.system(size: 10)).foregroundColor(Palette.dim)
            }
            Spacer()
            Button(action: minus) { Image(systemName: "minus").frame(width: 14, height: 14) }.buttonStyle(.bordered).controlSize(.small)
            Text(value).font(.system(size: 16, weight: .bold, design: .rounded)).frame(minWidth: 30)
            Button(action: plus) { Image(systemName: "plus").frame(width: 14, height: 14) }.buttonStyle(.bordered).controlSize(.small)
        }
    }
}

struct Pill: View {
    let text: String, color: Color
    var body: some View {
        Text(text).font(.system(size: 10, weight: .bold)).tracking(0.5).fixedSize()
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(Capsule().fill(color.opacity(0.22)))
            .overlay(Capsule().stroke(color.opacity(0.7)))
    }
}

struct Hint: View {
    let keys: String, what: String
    init(_ k: String, _ w: String) { keys = k; what = w }
    var body: some View {
        HStack(spacing: 4) {
            Text(keys).font(.system(size: 10, weight: .bold, design: .monospaced)).fixedSize()
                .padding(.horizontal, 5).padding(.vertical, 2)
                .background(RoundedRectangle(cornerRadius: 4).fill(Color.white.opacity(0.08)))
            Text(what).font(.system(size: 10)).foregroundColor(Palette.dim).fixedSize()
        }
    }
}


// MARK: - File panels

enum FilePanels {
    /// Every file type the app understands (matched case-insensitively).
    static let all: Set<String> = StyleLibrary.extensions.union(["pad", "sf2", "dls", "mid", "midi", "kar", "smf", "rgt"])

    final class Filter: NSObject, NSOpenSavePanelDelegate {
        let exts: Set<String>
        init(_ e: Set<String>) { exts = e }
        func panel(_ sender: Any, shouldEnable url: URL) -> Bool {
            if (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true { return true }
            return exts.contains(url.pathExtension.lowercased())
        }
    }
    private static var keep: Filter?

    /// Shows an open panel (after the menu closes, so it always appears) and hands back the chosen URLs.
    static func choose(_ title: String, exts: Set<String>, folders: Bool = false, multiple: Bool = true,
                       start: URL? = nil, done: @escaping ([URL]) -> Void) {
        DispatchQueue.main.async {
            let p = NSOpenPanel()
            p.title = title; p.message = title
            p.allowsMultipleSelection = multiple
            p.canChooseDirectories = folders; p.canChooseFiles = !folders
            if !folders { keep = Filter(exts); p.delegate = keep }
            p.directoryURL = start ?? FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first?
                .appendingPathComponent("Telegram Desktop")
            NSApp.activate(ignoringOtherApps: true)
            p.begin { r in keep = nil; if r == .OK { done(p.urls) } }
        }
    }

    static func importAny(_ m: PianoModel) {
        choose("Import styles, Multi Pads, SoundFonts or MIDI files", exts: all) { m.open($0) }
    }
    static func importStyles(_ m: PianoModel) { importAny(m) }
    static func importFolder(_ m: PianoModel) {
        choose("Import everything in a folder", exts: all, folders: true, multiple: false) { urls in
            guard let dir = urls.first else { return }
            var found: [URL] = []
            if let e = FileManager.default.enumerator(at: dir, includingPropertiesForKeys: nil) {
                for case let u as URL in e where all.contains(u.pathExtension.lowercased())
                    && !["mid", "midi", "kar", "smf"].contains(u.pathExtension.lowercased()) { found.append(u) }
            }
            if found.isEmpty { m.flash("No styles, pads or SoundFonts in \(dir.lastPathComponent)") } else { m.open(found) }
        }
    }
    static func importBank(_ m: PianoModel) {
        choose("Choose a SoundFont (.sf2)", exts: ["sf2", "dls"], start: FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first) {
            m.open($0)
        }
    }
    static func openMidi(_ m: PianoModel) {
        choose("Open a MIDI file", exts: ["mid", "midi", "kar", "smf"], multiple: false,
               start: FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first) { m.open($0) }
    }
}

// MARK: - Accompaniment key row (rhythm card)

struct AccompKeyRow: View {
    @ObservedObject var m: PianoModel
    private let keyNames = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
    var body: some View {
        HStack(spacing: 6) {
            Button { withAnimation(.easeOut(duration: 0.18)) { m.showMixer.toggle() } } label: {
                Label("Mixer", systemImage: "slider.vertical.3")
            }.controlSize(.small)
            Spacer()
            Text("Key").font(.system(size: 10)).foregroundColor(Palette.dim)
            Button { m.styleKey = max(-6, m.styleKey - 1) } label: { Image(systemName: "minus") }.controlSize(.mini)
            Text(keyNames[(m.styleKey % 12 + 12) % 12]).font(.system(size: 11, weight: .bold)).frame(width: 22)
            Button { m.styleKey = min(6, m.styleKey + 1) } label: { Image(systemName: "plus") }.controlSize(.mini)
        }
    }
}

// MARK: - Mixer drawer

struct MixerPanel: View {
    @ObservedObject var m: PianoModel

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("MIX").font(.system(size: 11, weight: .heavy)).foregroundColor(Palette.dim)
                    Spacer()
                    Button("Keys on top", action: m.keysOnTop).controlSize(.small)
                        .help("Make your playing clearly louder than the style")
                    Button("Reset", action: m.resetMix).controlSize(.small)
                }
                HStack(spacing: 6) {
                    Strip(title: "Master", color: .white, value: $m.volume)
                    Strip(title: "Keyboard", color: Palette.green, value: $m.keysLevel, meters: m.meters, meterKeys: ["keys"])
                    Strip(title: "Style", color: Palette.yellow, value: $m.styleLevel, meters: m.meters,
                          meterKeys: (8...15).map { "part\($0)" } + (0...3).map { "pad\($0)" })
                    Strip(title: m.usingImported ? "Pads" : "Drums", color: Palette.red, value: $m.drumVolume,
                          meters: m.meters, meterKeys: ["drums"])
                }
            }
            .padding(12).frame(width: 400)
            .background(RoundedRectangle(cornerRadius: 12).fill(Palette.card))

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("STYLE PARTS").font(.system(size: 11, weight: .heavy)).foregroundColor(Palette.dim)
                    if let s = m.imported {
                        Text("· " + s.name).font(.system(size: 11)).foregroundColor(Palette.dim).lineLimit(1)
                    }
                    Spacer()
                    Text("click a name to solo · M mutes").font(.system(size: 10)).foregroundColor(Palette.dim)
                }
                if m.parts.isEmpty {
                    Spacer()
                    HStack { Spacer()
                        Text("Pick an imported Yamaha style (★) to mix its 8 parts here.")
                            .font(.system(size: 12)).foregroundColor(Palette.dim)
                        Spacer() }
                    Spacer()
                } else {
                    HStack(spacing: 6) {
                        ForEach(m.parts) { p in PartStrip(m: m, part: p) }
                    }
                }
            }
            .padding(12).frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 12).fill(Palette.card))
        }
        .frame(height: 196)
    }
}

/// A channel strip with a vertical fader (0–200%). Double-click the fader to reset to 100%.
struct Strip: View {
    let title: String
    let color: Color
    @Binding var value: Double
    var meters: Meters? = nil
    var meterKeys: [String] = []
    var body: some View {
        VStack(spacing: 5) {
            Text(title).font(.system(size: 11, weight: .bold)).lineLimit(1)
            HStack(spacing: 2) {
                Fader(value: $value, color: color)
                if let meters { MeterBar(meters: meters, keys: meterKeys, color: color) }
            }.frame(height: 112).padding(.horizontal, 6)
            Text("\(Int((value * 100).rounded()))%").font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundColor(value > 1.001 ? Palette.yellow : Palette.dim)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.04)))
    }
}

struct PartStrip: View {
    @ObservedObject var m: PianoModel
    let part: StylePart
    var muted: Bool { m.mutedParts.contains(part.id) }
    var level: Binding<Double> {
        Binding(get: { m.partLevels[part.id] ?? 1 }, set: { m.setPartLevel(part.id, $0) })
    }
    var color: Color {
        switch part.id { case 8, 9: return Palette.red; case 10: return .orange; case 11, 12: return .cyan
        case 13: return .purple; default: return Palette.green }
    }
    var body: some View {
        VStack(spacing: 4) {
            Button { m.solo(part.id) } label: {
                Text(part.name).font(.system(size: 11, weight: .bold)).lineLimit(1)
            }.buttonStyle(.plain).help("Solo \(part.name)")
            if part.isDrum {
                Text(part.voice).font(.system(size: 9)).foregroundColor(Palette.dim).lineLimit(1).frame(height: 16)
            } else {
                Menu {
                    ForEach(Instruments.groups, id: \.self) { g in
                        Section(g) {
                            ForEach(Instruments.all.filter { $0.group == g }) { i in
                                Button(i.name) { m.setPartVoice(part.id, i) }
                            }
                        }
                    }
                } label: {
                    Text(part.voice).font(.system(size: 9)).lineLimit(1)
                }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).frame(height: 16)
                .help("Change this part's instrument")
            }
            HStack(spacing: 2) {
                Fader(value: level, color: muted ? Color.gray : color).opacity(muted ? 0.45 : 1)
                MeterBar(meters: m.meters, keys: ["part\(part.id)"], color: color)
            }.frame(height: 84).padding(.horizontal, 4)
            Button { m.toggleMute(part.id) } label: {
                Text("M").font(.system(size: 10, weight: .heavy))
                    .frame(width: 26, height: 18)
                    .background(RoundedRectangle(cornerRadius: 4).fill(muted ? Palette.red : Color.white.opacity(0.08)))
                    .foregroundColor(muted ? .white : Palette.dim)
            }.buttonStyle(.plain).help(muted ? "Unmute" : "Mute")
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.white.opacity(0.04)))
        .opacity(part.present ? 1 : 0.3)
        .disabled(!part.present)
        .help(part.present ? "" : "This style doesn't use \(part.name)")
    }
}

struct Fader: View {
    @Binding var value: Double
    var color: Color
    var maxValue: Double = 2
    var body: some View {
        GeometryReader { g in
            let h = g.size.height
            let y = h * (1 - CGFloat(min(maxValue, max(0, value)) / maxValue))
            ZStack(alignment: .top) {
                RoundedRectangle(cornerRadius: 3).fill(Color.white.opacity(0.10))
                    .frame(width: 6).frame(maxWidth: .infinity)
                RoundedRectangle(cornerRadius: 3).fill(color.opacity(0.85))
                    .frame(width: 6, height: max(0, h - y)).offset(y: y).frame(maxWidth: .infinity, alignment: .center)
                Rectangle().fill(Color.white.opacity(0.35)).frame(width: 16, height: 1)      // 100% mark
                    .offset(y: h / 2).frame(maxWidth: .infinity)
                RoundedRectangle(cornerRadius: 3).fill(Color(white: 0.85))
                    .overlay(Rectangle().fill(Color.black.opacity(0.5)).frame(height: 1))
                    .frame(width: 26, height: 12).offset(y: y - 6)
                    .shadow(color: .black.opacity(0.5), radius: 2, y: 1)
                    .frame(maxWidth: .infinity)
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { d in
                let v = Double(1 - d.location.y / h) * maxValue
                value = (min(maxValue, max(0, v)) * 20).rounded() / 20
            })
            .onTapGesture(count: 2) { value = 1 }
        }
    }
}

// MARK: - Multi Pad bar

struct PadBar: View {
    @ObservedObject var m: PianoModel
    private let keys = ["F1", "F2", "F3", "F4"]
    var body: some View {
        HStack(spacing: 8) {
            Text("MULTI PAD").font(.system(size: 10, weight: .heavy)).foregroundColor(Palette.dim)
            Menu {
                ForEach(m.padFiles, id: \.self) { u in
                    Button((m.padBank?.url == u ? "✓ " : "") + u.deletingPathExtension().lastPathComponent) { m.selectPadBank(u) }
                }
                Divider()
                Button("Import pad banks…") { FilePanels.importAny(m) }
            } label: {
                Text(m.padBank?.name ?? "Choose bank…").lineLimit(1).frame(width: 150, alignment: .leading)
            }
            .menuStyle(.borderlessButton).frame(width: 170)
            .padding(.horizontal, 6).padding(.vertical, 3)
            .background(RoundedRectangle(cornerRadius: 6).fill(Color.white.opacity(0.06)))

            ForEach(0..<4, id: \.self) { k in
                let pad = m.padBank?.pads[k]
                let on = m.activePads.contains(k)
                let empty = pad?.isEmpty ?? true
                Button { m.pad(k) } label: {
                    HStack(spacing: 6) {
                        Text(keys[k]).font(.system(size: 9, weight: .heavy, design: .monospaced))
                            .foregroundColor(on ? .black.opacity(0.6) : Palette.dim)
                        Text(pad?.name ?? "Pad \(k + 1)").font(.system(size: 11, weight: .semibold)).lineLimit(1)
                        Spacer(minLength: 0)
                        if pad?.repeats == true { Image(systemName: "repeat").font(.system(size: 9)) }
                        if pad?.chordMatch == true { Text("♪").font(.system(size: 10, weight: .bold)) }
                    }
                    .padding(.horizontal, 10).frame(maxWidth: .infinity, minHeight: 28)
                    .background(RoundedRectangle(cornerRadius: 7).fill(on ? Color.orange : Color.white.opacity(0.07)))
                    .overlay(alignment: .bottom) {
                        MeterLine(meters: m.meters, key: "pad\(k)").padding(.horizontal, 6).padding(.bottom, 2)
                    }
                    .foregroundColor(on ? .black : .white)
                }
                .buttonStyle(.plain)
                .disabled(empty).opacity(empty ? 0.4 : 1)
                .help(pad.map { ($0.repeats ? "Loops until pressed again. " : "Plays once. ") + ($0.chordMatch ? "Follows your chord." : "") } ?? "")
            }
            Button { m.stopPads() } label: {
                Label("Stop  F5", systemImage: "stop.fill").font(.system(size: 11))
            }.controlSize(.small).disabled(m.activePads.isEmpty)
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 10).fill(Palette.card))
    }
}

// MARK: - Pitch bend & modulation wheels

struct WheelsPanel: View {
    @ObservedObject var m: PianoModel
    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                VStack(spacing: 4) {
                    BendWheel(value: m.bend, onChange: m.setBend, onRelease: { m.glideBend(to: 0) })
                    Text("BEND").font(.system(size: 8, weight: .heavy)).foregroundColor(Palette.dim)
                }
                VStack(spacing: 4) {
                    ModWheel(value: $m.modulation)
                    Text("MOD").font(.system(size: 8, weight: .heavy)).foregroundColor(Palette.dim)
                }
            }
            Menu {
                ForEach([1, 2, 3, 4, 5, 7, 12], id: \.self) { r in
                    Button((m.bendRange == r ? "✓ " : "") + "±\(r) semitone" + (r == 1 ? "" : "s")) { m.bendRange = r }
                }
            } label: { Text("±\(m.bendRange)").font(.system(size: 10, weight: .bold)) }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).frame(width: 40)
            .help("Bend range")
            Text("⌥ L↓ R↑").font(.system(size: 8, weight: .semibold)).foregroundColor(Palette.dim)
                .help("Hold left Option to bend down, right Option to bend up")
        }
        .padding(8)
        .frame(width: 84)
        .background(RoundedRectangle(cornerRadius: 10).fill(Palette.card))
    }
}

/// Spring-loaded wheel: drag up/down, it glides back to centre when you let go.
struct BendWheel: View {
    var value: Double
    var onChange: (Double) -> Void
    var onRelease: () -> Void
    var body: some View {
        GeometryReader { g in
            let h = g.size.height
            ZStack {
                RoundedRectangle(cornerRadius: 6).fill(LinearGradient(colors: [Color(white: 0.08), Color(white: 0.2), Color(white: 0.08)],
                                                                      startPoint: .top, endPoint: .bottom))
                Rectangle().fill(Color.white.opacity(0.25)).frame(height: 1)
                RoundedRectangle(cornerRadius: 3).fill(value == 0 ? Color(white: 0.75) : Palette.yellow)
                    .frame(height: 8).padding(.horizontal, 3)
                    .offset(y: -CGFloat(value) * (h / 2 - 8))
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { d in onChange(Double((h / 2 - d.location.y) / (h / 2 - 8))) }
                .onEnded { _ in onRelease() })
        }
        .frame(width: 26)
    }
}

struct ModWheel: View {
    @Binding var value: Double
    var body: some View {
        GeometryReader { g in
            let h = g.size.height
            ZStack(alignment: .bottom) {
                RoundedRectangle(cornerRadius: 6).fill(LinearGradient(colors: [Color(white: 0.08), Color(white: 0.2), Color(white: 0.08)],
                                                                      startPoint: .top, endPoint: .bottom))
                RoundedRectangle(cornerRadius: 5).fill(Color.cyan.opacity(0.35)).frame(height: CGFloat(value) * h)
                RoundedRectangle(cornerRadius: 3).fill(Color(white: 0.75)).frame(height: 8).padding(.horizontal, 3)
                    .offset(y: -CGFloat(value) * (h - 8))
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { d in
                value = max(0, min(1, Double(1 - d.location.y / h)))
            })
            .onTapGesture(count: 2) { value = 0 }
        }
        .frame(width: 26)
    }
}

// MARK: - Activity meters

/// Vertical LED meter: lights up when the part plays and falls back smoothly.
struct MeterBar: View {
    @ObservedObject var meters: Meters
    let keys: [String]
    var color: Color = .green
    var body: some View {
        let v = meters.max(keys)
        GeometryReader { g in
            let segs = 12
            let gap: CGFloat = 2
            let h = (g.size.height - gap * CGFloat(segs - 1)) / CGFloat(segs)
            VStack(spacing: gap) {
                ForEach((0..<segs).reversed(), id: \.self) { i in
                    let lit = v * Double(segs) > Double(i)
                    RoundedRectangle(cornerRadius: 1)
                        .fill(lit ? segColor(i, segs) : Color.white.opacity(0.06))
                        .frame(height: h)
                }
            }
        }
        .frame(width: 6)
        .animation(.linear(duration: 0.05), value: v)
    }
    private func segColor(_ i: Int, _ n: Int) -> Color {
        i >= n - 2 ? Palette.red : (i >= n - 4 ? Palette.yellow : color)
    }
}

/// Thin horizontal meter under a pad button.
struct MeterLine: View {
    @ObservedObject var meters: Meters
    let key: String
    var body: some View {
        GeometryReader { g in
            Capsule().fill(Color.white.opacity(0.85))
                .frame(width: g.size.width * CGFloat(meters.value(key)), height: 2)
        }.frame(height: 2)
    }
}

// MARK: - Registration memory (.rgt)

struct RegistrationBar: View {
    @ObservedObject var m: PianoModel
    var body: some View {
        HStack(spacing: 8) {
            Text("REGIST").font(.system(size: 10, weight: .heavy)).foregroundColor(Palette.dim)
                .frame(width: 58, alignment: .leading)
            Menu {
                ForEach(m.registrationFiles, id: \.self) { u in
                    Button((m.registrationBank?.url == u ? "✓ " : "") + RegistrationBank.baseName(u.lastPathComponent)) {
                        m.selectRegistrationBank(u)
                    }
                }
                Divider()
                Button("Import registration banks…") { FilePanels.importAny(m) }
                Button("Show Registrations folder") { NSWorkspace.shared.open(RegistrationLibrary.folder) }
            } label: {
                Text(m.registrationBank?.name ?? "Choose bank…").lineLimit(1).frame(width: 150, alignment: .leading)
            }
            .menuStyle(.borderlessButton).frame(width: 170)
            .padding(.horizontal, 6).padding(.vertical, 3)
            .background(RoundedRectangle(cornerRadius: 6).fill(Color.white.opacity(0.06)))

            ForEach(0..<8, id: \.self) { i in
                let r = m.registrationBank?.buttons.indices.contains(i) == true ? m.registrationBank!.buttons[i] : nil
                let on = m.activeRegistration == i
                let hasStyle = r.map { m.regStyle($0) != nil || $0.style == nil } ?? false
                Button { m.recallRegistration(i) } label: {
                    VStack(spacing: 1) {
                        HStack(spacing: 4) {
                            Text("\(i + 1)").font(.system(size: 9, weight: .heavy, design: .monospaced))
                            if r != nil && !hasStyle { Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 8)) }
                        }
                        Text(r?.title ?? "—").font(.system(size: 10, weight: .semibold)).lineLimit(1)
                    }
                    .padding(.horizontal, 4).frame(maxWidth: .infinity, minHeight: 30)
                    .background(RoundedRectangle(cornerRadius: 7).fill(on ? Color.purple : Color.white.opacity(r == nil ? 0.03 : 0.07)))
                    .foregroundColor(r == nil ? Palette.dim : (hasStyle || on ? .white : Color.white.opacity(0.55)))
                }
                .buttonStyle(.plain)
                .disabled(r == nil || r!.isEmpty)
                .help(r.map { reg in
                    var t = ["Registration \(i + 1)"]
                    if let s = reg.style { t.append("Style: \(RegistrationBank.baseName(s))" + (m.regStyle(reg) == nil ? "  (not on this Mac)" : "  ✓")) }
                    if let p = reg.pad { t.append("Pad: \(RegistrationBank.baseName(p))" + (m.regPad(reg) == nil ? "  (not on this Mac)" : "  ✓")) }
                    if !reg.voices.isEmpty { t.append("Voices: " + reg.voices.joined(separator: ", ")) }
                    return t.joined(separator: "\n")
                } ?? "")
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 10).fill(Palette.card))
    }
}
