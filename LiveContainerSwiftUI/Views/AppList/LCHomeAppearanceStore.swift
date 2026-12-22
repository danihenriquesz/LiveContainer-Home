// LiveContainer Home • 2026-12-22
// Host-only presentation data. No LCAppInfo, container, executable or guest URL
// is needed to read, save, move or remove an override.
import Foundation

struct LCHomeAppearance: Codable, Equatable {
    var name: String?
    var icon: UUID?

    static let limit = 60
    static func alias(_ input: String, original: String) -> String? {
        let cleaned = input.components(separatedBy: .controlCharacters.subtracting(.init(charactersIn: "\u{200D}")))
            .joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        let result = String(cleaned.prefix(limit)).trimmingCharacters(in: .whitespacesAndNewlines)
        return result.isEmpty || result == original ? nil : result
    }

    // Same installation across launches, updates and containers. Different
    // copies (even with identical bundle IDs) have different relative paths.
    static func key(bundleID: String, path: String?, shared: Bool) -> String? {
        guard let path, !path.isEmpty, !bundleID.isEmpty else { return nil }
        return "\(shared ? "shared" : "local")/\(bundleID.utf8.count):\(bundleID)/\(path)"
    }
}

final class LCHomeAppearanceStore {
    enum IconEdit { case keep, original, png(Data) }
    private let folder: URL
    private var index: URL { folder.appendingPathComponent("index.plist") }
    private var values: [String: LCHomeAppearance] = [:]
    private var readError: Error?

    init(root: URL) {
        folder = root.appendingPathComponent("LCHomeAppearance.v1", isDirectory: true)
        load()
    }

    private func load() {
        do {
            values = try PropertyListDecoder().decode([String: LCHomeAppearance].self, from: Data(contentsOf: index))
            readError = nil
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            readError = nil
        } catch {
            // Do not overwrite an unreadable index with an empty dictionary.
            readError = error
        }
    }

    subscript(key: String?) -> LCHomeAppearance {
        key.flatMap { values[$0] } ?? LCHomeAppearance()
    }

    private func url(_ id: UUID) -> URL {
        folder.appendingPathComponent(id.uuidString).appendingPathExtension("png")
    }

    func imageData(_ id: UUID) -> Data? {
        try? Data(contentsOf: url(id))
    }

    private func write(_ data: Data, to file: URL) throws {
        #if os(iOS)
        try data.write(to: file, options: [.atomic, .completeFileProtection])
        #else
        try data.write(to: file, options: .atomic)
        #endif
    }

    private func prepare() throws {
        if readError != nil { load() }
        if let readError { throw readError }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    private func commit(_ updated: [String: LCHomeAppearance]) throws {
        guard updated != values else { return }
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        try write(encoder.encode(updated), to: index)
        let obsolete = Set(values.values.compactMap(\.icon)).subtracting(updated.values.compactMap(\.icon))
        values = updated
        for id in obsolete { try? FileManager.default.removeItem(at: url(id)) }
    }

    func save(key: String, name: String?, icon: IconEdit) throws {
        try prepare()
        var look = self[key]
        look.name = name
        var staged: URL?
        switch icon {
        case .keep: break
        case .original: look.icon = nil
        case .png(let bytes):
            guard !bytes.isEmpty, bytes.count <= 2_000_000 else { throw CocoaError(.fileReadCorruptFile) }
            let id = UUID()
            try write(bytes, to: url(id))
            staged = url(id)
            look.icon = id
        }
        var updated = values
        updated[key] = look == LCHomeAppearance() ? nil : look
        do {
            try commit(updated)
        } catch {
            if let staged { try? FileManager.default.removeItem(at: staged) }
            throw error
        }
    }

    func move(from source: String, to destination: String) throws {
        guard source != destination else { return }
        try prepare()
        var updated = values
        updated[destination] = updated.removeValue(forKey: source)
        try commit(updated)
    }
}
