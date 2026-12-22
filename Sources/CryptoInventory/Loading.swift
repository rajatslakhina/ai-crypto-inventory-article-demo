import Foundation

public enum LoadError: Error, Equatable {
    case notADirectory(String)
    case noSwiftFiles(String)
    case unreadable(String)
    case invalidInventory(String)
}

public enum SourceLoader {
    /// Reads every `.swift` file under `root`, skipping hidden folders and
    /// `.build`. Paths are relative to `root`, with `/` separators, sorted.
    public static func swiftFiles(under root: URL) throws -> [SourceFile] {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: root.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            throw LoadError.notADirectory(root.path)
        }
        let base = root.standardizedFileURL.resolvingSymlinksInPath().path
        let prefix = base.hasSuffix("/") ? base : base + "/"
        guard let walker = FileManager.default.enumerator(
            at: root, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles]
        ) else { throw LoadError.unreadable(root.path) }

        var files: [SourceFile] = []
        for case let url as URL in walker {
            if url.lastPathComponent == ".build" { walker.skipDescendants(); continue }
            guard url.pathExtension == "swift" else { continue }
            let full = url.standardizedFileURL.resolvingSymlinksInPath().path
            guard full.hasPrefix(prefix) else { continue }
            guard let text = try? String(contentsOf: url, encoding: .utf8) else {
                throw LoadError.unreadable(full)
            }
            files.append(SourceFile(path: String(full.dropFirst(prefix.count)), text: text))
        }
        guard !files.isEmpty else { throw LoadError.noSwiftFiles(root.path) }
        return files.sorted { $0.path < $1.path }
    }
}

public enum InventoryLoader {
    /// Decodes the agent's JSON. Unknown keys are ignored; a missing
    /// required key or an unknown enum value is an error, never a skip.
    public static func decode(_ data: Data) throws -> Inventory {
        do {
            return try JSONDecoder().decode(Inventory.self, from: data)
        } catch {
            throw LoadError.invalidInventory(String(describing: error))
        }
    }
}
