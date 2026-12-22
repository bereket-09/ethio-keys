import Foundation

/// Byte buffer for parsing untrusted files: out-of-range reads give 0 and ranges are clamped,
/// so a damaged or truncated file can never crash the app.
struct SafeBytes {
    let a: [UInt8]
    init(_ data: Data) { a = [UInt8](data) }
    var count: Int { a.count }
    subscript(_ i: Int) -> UInt8 { i >= 0 && i < a.count ? a[i] : 0 }
    /// Bytes from `from` up to `to`, clamped (never traps, even if to < from).
    func slice(_ from: Int, _ to: Int) -> ArraySlice<UInt8> {
        let lo = Swift.max(0, Swift.min(from, a.count))
        let hi = Swift.max(lo, Swift.min(to, a.count))
        return a[lo..<hi]
    }
}

/// Read a MIDI variable-length number, capped so arithmetic on it can't overflow.
@inline(__always) func clampVLQ(_ v: Int) -> Int { Swift.min(Swift.max(v, 0), 0x0FFF_FFFF) }
