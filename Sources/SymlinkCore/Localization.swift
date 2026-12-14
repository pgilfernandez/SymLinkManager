import Foundation

public enum AppLanguage {
    static let resources: Bundle = {
        if Bundle.main.bundleURL.pathExtension == "app",
           Bundle.main.path(forResource: "en", ofType: "lproj") != nil {
            return .main
        }
        return .module
    }()

    static func resolve(_ tag: String) -> String {
        let code = Locale.Language(identifier: tag).languageCode?.identifier ?? "en"
        return resources.localizations.contains(code) ? code : "en"
    }

    public static let current = resolve(Locale.preferredLanguages.first ?? "en")
    static let bundle = resources.url(forResource: current, withExtension: "lproj")
        .flatMap(Bundle.init(url:)) ?? resources
}

public func L(_ key: String, _ arguments: Any...) -> String {
    let format = AppLanguage.bundle.localizedString(forKey: key, value: key, table: nil)
    guard !arguments.isEmpty else { return format }
    return String(format: format, arguments: arguments.map { String(describing: $0) })
}
