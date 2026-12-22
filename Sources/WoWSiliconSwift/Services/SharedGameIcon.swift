import Foundation

// One local icon for the entire profile list. Never run a client or copy
// artwork into the app bundle. Call off the main thread on first display.
enum SharedGameIcon {
    static func load(from versions: [GameVersion]) -> Data? {
        if let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
            let local = support.appendingPathComponent(MigrationService.currentDirectoryName)
                .appendingPathComponent("Game.ico")
            if let data = try? Data(contentsOf: local), data.starts(with: [0, 0, 1, 0]) { return data }
        }
        for version in versions where version.isWorldOfWarcraft {
            guard let file = version.gameExecutableURL, file.pathExtension.lowercased() == "exe",
                  let icon = try? extract(from: file) else { continue }
            return icon
        }
        return nil
    }

    // Classic WoW clients carry a 48×48 32-bit DIB in their RT_ICON table.
    // Read just the PE headers and resource records needed for that image.
    static func extract(from file: URL) throws -> Data? {
        guard try file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else { return nil }
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        func read(_ offset: Int, _ count: Int) throws -> Data {
            guard offset >= 0, count > 0, count <= 65536 else { throw CocoaError(.fileReadCorruptFile) }
            try handle.seek(toOffset: UInt64(offset))
            guard let data = try handle.read(upToCount: count), data.count == count else {
                throw CocoaError(.fileReadCorruptFile)
            }
            return data
        }

        let dos = try read(0, 64)
        guard dos.word(0) == 0x5a4d else { return nil }
        let pe = dos.dword(60)
        let header = try read(pe, 24)
        let count = header.word(6)
        guard header.dword(0) == 0x4550, (1...96).contains(count) else { return nil }
        let optional = try read(pe + 24, header.word(20))
        guard optional.count >= 120 else { return nil }
        let directory: Int
        switch optional.word(0) {
        case 0x10b: directory = 96
        case 0x20b: directory = 112
        default: return nil
        }
        guard optional.count >= directory + 24, optional.dword(directory - 4) >= 3 else { return nil }
        let rva = optional.dword(directory + 16)
        let sections = try read(pe + 24 + optional.count, count * 40)
        for section in stride(from: 0, to: sections.count, by: 40) {
            let delta = rva - sections.dword(section + 12)
            let available = sections.dword(section + 16) - delta
            guard delta >= 0, available > 0 else { continue }
            let root = sections.dword(section + 20) + delta
            let size = min(available, optional.dword(directory + 20))
            func resource(_ offset: Int, _ length: Int) throws -> Data {
                guard offset >= 0, offset + length <= size else { throw CocoaError(.fileReadCorruptFile) }
                return try read(root + offset, length)
            }
            func entries(_ offset: Int, directories: Bool) throws -> [(id: Int, offset: Int)] {
                let table = try resource(offset, 16)
                let n = table.word(12) + table.word(14)
                guard (1...1024).contains(n) else { return [] }
                let data = try resource(offset + 16, n * 8)
                return stride(from: 0, to: data.count, by: 8).compactMap { i in
                    let target = data.dword(i + 4)
                    guard (target & 0x80000000 != 0) == directories else { return nil }
                    return (data.dword(i), target & 0x7fffffff)
                }
            }
            guard let icons = try entries(0, directories: true).first(where: { $0.id == 3 }) else { return nil }
            for icon in try entries(icons.offset, directories: true).prefix(64) {
                guard let lang = try entries(icon.offset, directories: false).first else { continue }
                let record = try resource(lang.offset, 16)
                let length = record.dword(4)
                // BITMAPINFOHEADER, BGRA pixels and a 32-bit-aligned 1-bit mask.
                guard length == 40 + 48 * 48 * 4 + 48 * 8 else { continue }
                let bitmap = try resource(record.dword(0) - rva, length)
                guard bitmap.dword(0) == 40, bitmap.dword(4) == 48, bitmap.dword(8) == 96,
                      bitmap.word(12) == 1, bitmap.word(14) == 32, bitmap.dword(16) == 0 else { continue }
                // ICONDIR and one ICONDIRENTRY. Pixel data starts at byte 22.
                var ico = Data([0, 0, 1, 0, 1, 0, 48, 48, 0, 0, 1, 0, 32, 0])
                ico.append(record[4..<8])
                ico.append(contentsOf: [22, 0, 0, 0])
                ico.append(bitmap)
                return ico
            }
        }
        return nil
    }
}

private extension Data {
    func word(_ offset: Int) -> Int {
        Int(self[offset]) | (Int(self[offset + 1]) << 8)
    }

    func dword(_ offset: Int) -> Int {
        word(offset) | (word(offset + 2) << 16)
    }
}
