import Foundation
import Combine

/// Which keys / pads are lit. Kept apart from the main model so a key press only redraws the keyboard,
/// not the whole window (keeps key handling on the main thread fast).
final class KeyLights: ObservableObject {
    @Published var pressed: Set<Int> = []
    @Published var pads: Set<Int> = []
    @Published var midi: Set<Int> = []
}

/// Live activity levels for the mixer (LED-style: jump up on a note, fall back smoothly).
/// Players call `hit` from any thread; the display updates ~30 times a second.
final class Meters: ObservableObject {
    @Published private(set) var level: [String: Double] = [:]
    private var pending: [String: Double] = [:]
    private let lock = NSLock()
    private var timer: Timer?

    init() {
        timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30, repeats: true) { [weak self] _ in self?.tick() }
    }

    func hit(_ key: String, _ velocity: UInt8) {
        let v = 0.25 + 0.75 * Double(velocity) / 127
        lock.withLock { pending[key] = Swift.max(pending[key] ?? 0, v) }
    }

    func value(_ key: String) -> Double { level[key] ?? 0 }
    func max(_ keys: [String]) -> Double { keys.map { level[$0] ?? 0 }.max() ?? 0 }

    private func tick() {
        let hits = lock.withLock { () -> [String: Double] in let h = pending; pending = [:]; return h }
        guard !hits.isEmpty || !level.isEmpty else { return }
        var next: [String: Double] = [:]
        for (k, v) in level where v * 0.84 > 0.03 { next[k] = v * 0.84 }
        for (k, v) in hits { next[k] = Swift.max(next[k] ?? 0, v) }
        level = next
    }
}
