import Foundation

public struct SymbolicLink: Identifiable, Hashable, Sendable {
    public var id: String { url.path }
    public let url: URL
    public let destination: String
    public let destinationExists: Bool
    public internal(set) var createdByApp = false
    var displayName: String? = nil
    public var name: String { displayName ?? url.lastPathComponent }
}

public struct ScanResult: Sendable {
    public let links: [SymbolicLink]
    public let inaccessiblePaths: [String]
    public let cancelled: Bool
}

public enum LinkError: LocalizedError {
    case notSymbolicLink
    case invalidName
    public var errorDescription: String? {
        switch self {
        case .notSymbolicLink: return "La ruta ya no es un enlace simbólico. No se ha eliminado nada."
        case .invalidName: return "Introduce un nombre válido, sin barras y distinto de . o .. ."
        }
    }
}

public enum SymlinkService {
    public static func isSymbolicLink(_ url: URL) -> Bool {
        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
        return attributes?[.type] as? FileAttributeType == .typeSymbolicLink
    }

    public static func inspect(_ url: URL) throws -> SymbolicLink {
        let destination = try FileManager.default.destinationOfSymbolicLink(atPath: url.path)
        let resolved = (destination as NSString).isAbsolutePath
            ? URL(fileURLWithPath: destination)
            : url.deletingLastPathComponent().appendingPathComponent(destination)
        return SymbolicLink(url: url, destination: resolved.standardizedFileURL.path,
                            destinationExists: FileManager.default.fileExists(atPath: resolved.path))
    }

    public static func scan(home: URL, includeLibrary: Bool) -> ScanResult {
        let manager = FileManager.default
        var inaccessible: [String] = []
        var links: [SymbolicLink] = []
        let library = home.appendingPathComponent("Library").standardizedFileURL.path
        guard let enumerator = manager.enumerator(
            at: home, includingPropertiesForKeys: [.isSymbolicLinkKey], options: [],
            errorHandler: { url, _ in inaccessible.append(url.path); return true }
        ) else { return ScanResult(links: [], inaccessiblePaths: [home.path], cancelled: false) }
        for case let url as URL in enumerator {
            if Task.isCancelled { break }
            if !includeLibrary && url.standardizedFileURL.path == library {
                enumerator.skipDescendants()
                continue
            }
            if isSymbolicLink(url) {
                // DirectoryEnumerator does not descend into symbolic links.
                do { links.append(try inspect(url)) }
                catch { inaccessible.append(url.path) }
            }
        }
        return ScanResult(links: links.sorted { $0.url.path.localizedStandardCompare($1.url.path) == .orderedAscending },
                          inaccessiblePaths: inaccessible, cancelled: Task.isCancelled)
    }

    @discardableResult
    public static func create(name: String, directory: URL, target: URL) throws -> SymbolicLink {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? target.lastPathComponent : name
        guard !name.isEmpty, name != ".", name != "..", !name.contains("/"), !name.contains("\0") else {
            throw LinkError.invalidName
        }
        let url = directory.appendingPathComponent(name)
        // createSymbolicLink fails if an item already exists, including a broken link.
        try FileManager.default.createSymbolicLink(atPath: url.path, withDestinationPath: target.path)
        return try inspect(url)
    }

    public static func remove(_ url: URL) throws {
        guard isSymbolicLink(url) else { throw LinkError.notSymbolicLink }
        // Never resolve the URL: remove only the directory entry for the symlink.
        try FileManager.default.removeItem(at: url)
    }
}
