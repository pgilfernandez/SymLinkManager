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

    public func save(_ link: SymbolicLink, name: String) {
        var saved = entries
        saved[link.id] = name.trimmingCharacters(in: .whitespacesAndNewlines)
        defaults.set(saved, forKey: key)
    }

    public func forget(_ link: SymbolicLink) {
        var saved = entries
        saved.removeValue(forKey: link.id)
        defaults.set(saved, forKey: key)
    }

    public func load(merging scanned: [SymbolicLink] = []) -> [SymbolicLink] {
        var links = Dictionary(scanned.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for (path, label) in entries {
            let url = URL(fileURLWithPath: path, isDirectory: false)
            guard var link = links[path] ?? (try? SymlinkService.inspect(url)) else { continue }
            link.displayName = label.isEmpty ? (link.destination as NSString).lastPathComponent : label
            links[path] = link
        }
        return links.values.sorted { $0.id.localizedStandardCompare($1.id) == .orderedAscending }
    }
}
