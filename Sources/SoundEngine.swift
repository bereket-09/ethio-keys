import AVFoundation
import AudioToolbox

/// Wraps AVAudioEngine with three General-MIDI samplers (main sound, layer sound, drum kit)
/// using the macOS built-in GS sound bank, routed through a reverb.
final class SoundEngine {
    let engine = AVAudioEngine()
    let main = AVAudioUnitSampler()
    let layer = AVAudioUnitSampler()
    let drums = AVAudioUnitSampler()
    private let submix = AVAudioMixerNode()
    let reverb = AVAudioUnitReverb()
    /// Master boost (above 100%) and a limiter so loud settings don't distort.
    let boost = AVAudioUnitEQ(numberOfBands: 0)
    let limiter = AVAudioUnitEffect(audioComponentDescription: AudioComponentDescription(
        componentType: kAudioUnitType_Effect, componentSubType: kAudioUnitSubType_PeakLimiter,
        componentManufacturer: kAudioUnitManufacturer_Apple, componentFlags: 0, componentFlagsMask: 0))

    /// Level 0...2 (1 = 100%) → sampler gain in dB.
    static func dB(_ level: Double) -> Float {
        level < 0.01 ? -90 : Float(max(-40, min(12, 20 * log10(level))))
    }
    func setMaster(_ level: Double) {
        engine.mainMixerNode.outputVolume = Float(min(1, level))
        boost.globalGain = level > 1 ? Float(20 * log10(level)) : 0
    }

    static let builtInBank = URL(fileURLWithPath:
        "/System/Library/Components/CoreAudio.component/Contents/Resources/gs_instruments.dls")
    let bankAvailable = FileManager.default.fileExists(atPath: SoundEngine.builtInBank.path)
    /// The sound bank in use: a SoundFont (.sf2) / DLS chosen by the user, or the macOS built-in GS bank.
    private(set) var bankURL = SoundEngine.builtInBank
    /// What every sampler has loaded, so a bank change can reload them all.
    private var loaded: [ObjectIdentifier: (sampler: AVAudioUnitSampler, program: UInt8, percussion: Bool)] = [:]
    private let loadLock = NSLock()
    /// Programs the custom bank lacked (they fell back to the built-in sound).
    private(set) var missing: Set<String> = []

    /// Switch every sampler to another bank (nil = macOS built-in). Returns false if the file can't be used.
    @discardableResult
    func useBank(_ url: URL?) -> Bool {
        let target = url ?? Self.builtInBank
        let probe = AVAudioUnitSampler()
        engine.attach(probe)
        defer { engine.detach(probe) }
        let ok = (try? probe.loadSoundBankInstrument(at: target, program: 0,
                    bankMSB: UInt8(kAUSampler_DefaultMelodicBankMSB), bankLSB: UInt8(kAUSampler_DefaultBankLSB))) != nil
        guard ok || url == nil else { return false }
        bankURL = target
        missing = []
        let all = loadLock.withLock { Array(loaded.values) }
        for l in all { load(l.sampler, program: l.program, percussion: l.percussion) }
        return true
    }

    init() {
        for n in [main, layer, drums, submix, reverb, boost, limiter] as [AVAudioNode] { engine.attach(n) }
        for s in [main, layer, drums] {
            engine.connect(s, to: submix, fromBus: 0, toBus: submix.nextAvailableInputBus, format: nil)
        }
        engine.connect(submix, to: reverb, format: nil)
        engine.connect(reverb, to: boost, format: nil)
        engine.connect(boost, to: limiter, format: nil)
        engine.connect(limiter, to: engine.mainMixerNode, format: nil)
        reverb.loadFactoryPreset(.mediumHall)
        reverb.wetDryMix = 18
        layer.volume = 0
        setLowLatency()
        do { try engine.start() } catch { NSLog("Audio engine failed to start: \(error)") }
        loadMain(program: 0)
        loadLayer(program: 48)
        loadDrumKit(program: 0)
    }

    private func load(_ s: AVAudioUnitSampler, program: UInt8, percussion: Bool) {
        loadLock.withLock { loaded[ObjectIdentifier(s)] = (s, program, percussion) }
        let msb = UInt8(percussion ? kAUSampler_DefaultPercussionBankMSB : kAUSampler_DefaultMelodicBankMSB)
        let lsb = UInt8(kAUSampler_DefaultBankLSB)
        // Try the chosen bank, then its standard kit / piano, then the macOS bank.
        var attempts: [(URL, UInt8)] = [(bankURL, program)]
        if bankURL != Self.builtInBank {
            if percussion && program != 0 { attempts.append((bankURL, 0)) }
            attempts.append((Self.builtInBank, program))
        }
        if percussion && program != 0 { attempts.append((Self.builtInBank, 0)) }
        for (i, a) in attempts.enumerated() {
            guard a.0 != Self.builtInBank || bankAvailable else { continue }
            if (try? s.loadSoundBankInstrument(at: a.0, program: a.1, bankMSB: msb, bankLSB: lsb)) != nil {
                if i > 0 && bankURL != Self.builtInBank && a.0 == Self.builtInBank {
                    missing.insert((percussion ? "kit " : "program ") + "\(program)")
                }
                return
            }
        }
        NSLog("Could not load program \(program)")
    }

    // Extra samplers for imported style parts
    func makeSampler() -> AVAudioUnitSampler {
        let s = AVAudioUnitSampler()
        engine.attach(s)
        engine.connect(s, to: submix, fromBus: 0, toBus: submix.nextAvailableInputBus, format: nil)
        return s
    }
    func removeSampler(_ s: AVAudioUnitSampler) {
        loadLock.withLock { loaded[ObjectIdentifier(s)] = nil }
        engine.disconnectNodeOutput(s)
        engine.detach(s)
    }
    func loadInstrument(_ s: AVAudioUnitSampler, program: UInt8, percussion: Bool) {
        load(s, program: program, percussion: percussion)
    }

    func loadMain(program: UInt8) { load(main, program: program, percussion: false) }
    func loadLayer(program: UInt8) { load(layer, program: program, percussion: false) }
    func loadDrumKit(program: UInt8) { load(drums, program: program, percussion: true) }

    func setSustain(_ on: Bool) {
        for s in [main, layer] { s.sendController(64, withValue: on ? 127 : 0, onChannel: 0) }
    }

    func allNotesOff() {
        for s in [main, layer] {
            s.sendController(64, withValue: 0, onChannel: 0)
            s.sendController(123, withValue: 0, onChannel: 0)
            for n in 0...127 { s.stopNote(UInt8(n), onChannel: 0) }
        }
    }

    func hitDrum(_ note: UInt8, velocity: UInt8) {
        drums.startNote(note, withVelocity: velocity, onChannel: 9)
        let d = drums
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.8) { d.stopNote(note, onChannel: 9) }
    }

    /// Ask the output device for a small buffer (128 frames ≈ 2.7 ms at 48 kHz) so notes start right away.
    /// macOS's default is usually 512 frames (≈ 11 ms).
    private(set) var bufferFrames: UInt32 = 0
    private func setLowLatency() {
        guard let au = engine.outputNode.audioUnit else { return }
        var frames: UInt32 = 128
        AudioUnitSetProperty(au, kAudioDevicePropertyBufferFrameSize, kAudioUnitScope_Global, 0,
                             &frames, UInt32(MemoryLayout<UInt32>.size))
        var got: UInt32 = 0, size = UInt32(MemoryLayout<UInt32>.size)
        AudioUnitGetProperty(au, kAudioDevicePropertyBufferFrameSize, kAudioUnitScope_Global, 0, &got, &size)
        bufferFrames = got
        NSLog("EthioKeys audio buffer: \(got) frames")
    }
}
