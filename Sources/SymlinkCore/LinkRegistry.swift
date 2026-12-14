import Foundation

public struct LinkRegistry {
    private let defaults: UserDefaults
    private let key = "managedLinks.v1"

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    private var entries: [String: String] {
        defaults.dictionary(forKey: key) as? [String: String] ?? [:]
    }

    private var created: [String: String] {
        get { defaults.dictionary(forKey: "createdLinks.v1") as? [String: String] ?? [:] }
        nonmutating set { defaults.set(newValue, forKey: "createdLinks.v1") }
    }

    private func identity(_ path: String) -> String? {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: path),
              let inode = attrs[.systemFileNumber] as? NSNumber,
              let date = attrs[.creationDate] as? Date else { return nil }
        return "\(inode)-\(date.timeIntervalSince1970)"
    }

    public func save(_ link: SymbolicLink, name: String, createdByApp: Bool = false) {
        if createdByApp { created[link.id] = identity(link.id) }
        var saved = entries
        saved[link.id] = name.trimmingCharacters(in: .whitespacesAndNewlines)
        defaults.set(saved, forKey: key)
    }

    public func forget(_ link: SymbolicLink) {
        var saved = entries
        created[link.id] = nil
        saved.removeValue(forKey: link.id)
        defaults.set(saved, forKey: key)
    }

    public func load(merging scanned: [SymbolicLink] = []) -> [SymbolicLink] {
        var links = Dictionary(scanned.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let origins = created
        for (path, label) in entries {
            let url = URL(fileURLWithPath: path, isDirectory: false)
            guard var link = links[path] ?? (try? SymlinkService.inspect(url)) else { continue }
            link.createdByApp = origins[path].map { $0 == identity(path) } ?? false
            link.displayName = label.isEmpty ? (link.destination as NSString).lastPathComponent : label
            links[path] = link
        }
        return links.values.sorted { $0.id.localizedStandardCompare($1.id) == .orderedAscending }
    }
}
