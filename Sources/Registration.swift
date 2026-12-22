import Foundation

/// One registration memory button from a Yamaha .RGT bank.
struct Registration: Hashable {
    var name: String = ""
    var style: String?          // file name of the style it uses (e.g. "Wello...nice 2.S837.STY")
    var pad: String?            // Multi Pad bank file name
    var voices: [String] = []   // Right 1 / 2 / 3 voice names (e.g. "HyperBrass")
    var title: String {
        if !name.isEmpty && name != "NewRegist" { return name }
        if let s = style { return RegistrationBank.baseName(s) }
        return voices.first ?? "—"
    }
    var isEmpty: Bool { style == nil && pad == nil && voices.isEmpty }
}

/// Yamaha registration bank (.RGT, "SpfF…RGST"): up to 8 buttons. It stores only *names* of the
/// style / pad / voices, which we match against the app's own libraries.
struct RegistrationBank {
    let name: String
    let url: URL
    var buttons: [Registration]

    static func load(_ url: URL) throws -> RegistrationBank {
        let d = SafeBytes(try Data(contentsOf: url))
        guard String(bytes: d.slice(0, 4), encoding: .isoLatin1) == "SpfF" else { throw StyleError.notMIDI }
        func u16(_ i: Int) -> Int { Int(d[i]) << 8 | Int(d[i + 1]) }
        func text(_ s: ArraySlice<UInt8>) -> String {
            let b = Array(s.drop(while: { $0 == 0 }))
            return (String(bytes: b, encoding: .utf8) ?? String(bytes: b, encoding: .isoLatin1) ?? "")
                .trimmingCharacters(in: .whitespaces.union(.controlCharacters))
        }
        func file(_ s: ArraySlice<UInt8>) -> String {
            let t = text(s).replacingOccurrences(of: "\\", with: "/")
            return String(t.split(separator: "/").last ?? Substring(t))
        }
        var buttons: [Registration] = []
        var p = 0
        while p + 6 <= d.count && buttons.count < 8 {
            guard d[p] == 0x42, d[p+1] == 0x48, d[p+2] == 0x64 else { p += 1; continue }   // "BHd"
            let idx = d[p + 3], len = u16(p + 4), start = p + 6, end = min(d.count, start + len)
            p = max(end, p + 6)
            guard idx == 0 else { continue }          // 0 = a registration button, others are headers
            var r = Registration(), q = start
            while q + 6 <= end, d[q] == 0x47, d[q+1] == 0x50, d[q+2] == 0x6D {          // "GPm"
                let t = d[q + 3], l = u16(q + 4), v = d.slice(q + 6, min(end, q + 6 + l))
                switch t {
                case 1: r.name = text(v)
                case 9: r.style = file(v)
                case 37: r.pad = file(v)
                case 66, 67, 68: r.voices.append(baseName(file(v)))
                default: break
                }
                q += 6 + l
            }
            if r.style?.isEmpty == true { r.style = nil }
            if r.pad?.isEmpty == true { r.pad = nil }
            buttons.append(r)
        }
        guard !buttons.isEmpty else { throw StyleError.notMIDI }
        return RegistrationBank(name: baseName(url.lastPathComponent), url: url, buttons: buttons)
    }

    /// "Wello...nice 2.S837.STY" → "Wello...nice 2"
    static func baseName(_ file: String) -> String {
        // drop download-copy suffixes like " (3)(1) (1)"
        let clean = file.replacingOccurrences(of: "\\s*\\(\\d+\\)", with: "", options: .regularExpression)
        var parts = clean.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
        let tag = try! NSRegularExpression(pattern: "^(S|T)\\d{3}$|^(sty|prs|sst|bcs|pst|pad|rgt|vce|liv|swv|sar|clv|s\\d+)$",
                                           options: .caseInsensitive)
        while parts.count > 1, let l = parts.last,
              tag.firstMatch(in: l, range: NSRange(l.startIndex..., in: l)) != nil { parts.removeLast() }
        return parts.joined(separator: ".").trimmingCharacters(in: .whitespaces)
    }

    /// Loose key for matching names across PCs: lowercase letters and digits only.
    static func key(_ s: String) -> String {
        String(baseName(s).lowercased().unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }.map(Character.init))
    }

    /// Best library file for a name from a registration (exact, then one name containing the other).
    static func match(_ wanted: String, in files: [URL]) -> URL? {
        let k = key(wanted)
        guard !k.isEmpty else { return nil }
        if let u = files.first(where: { key($0.lastPathComponent) == k }) { return u }
        return files.first { let f = key($0.lastPathComponent); return f.count >= 4 && (f.contains(k) || k.contains(f)) }
    }

    /// Yamaha voice name → closest General MIDI program.
    static func gmProgram(for voice: String) -> UInt8? {
        let v = voice.lowercased()
        let table: [(String, UInt8)] = [
            ("grand", 0), ("concert", 0), ("piano", 0), ("rhodes", 4), ("tine", 4), ("ep", 4), ("dx", 5), ("clav", 7),
            ("vibra", 11), ("marimba", 12), ("organ", 16), ("jazzorg", 17), ("rock", 18), ("accord", 21), ("harmonica", 22),
            ("nylon", 24), ("steel", 25), ("jazzgt", 26), ("guitar", 27), ("mute", 28), ("overdrive", 29), ("dist", 30),
            ("slap", 36), ("fretless", 35), ("bass", 33), ("violin", 40), ("cello", 42), ("harp", 46), ("strings", 48),
            ("string", 48), ("choir", 52), ("aah", 52), ("voice", 53), ("trumpet", 56), ("trombone", 57), ("tuba", 58),
            ("horn", 60), ("fall", 61), ("brass", 61), ("soprano", 64), ("alto", 65), ("tenor", 66), ("sax", 66),
            ("bari", 67), ("oboe", 68), ("clarinet", 71), ("piccolo", 72), ("flute", 73), ("pan", 75), ("whistle", 78),
            ("ocarina", 79), ("square", 80), ("saw", 81), ("lead", 81), ("oxygen", 81), ("synth", 81), ("pad", 89),
            ("sitar", 104), ("kalimba", 108), ("bagpipe", 109), ("fiddle", 110), ("shanai", 111), ("krar", 107), ("masinko", 110),
        ]
        return table.first { v.contains($0.0) }?.1
    }
}

enum RegistrationLibrary {
    static var folder: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("EthioKeys/Registrations", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }
    static func list() -> [URL] {
        ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension.lowercased() == "rgt" }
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
