import XCTest
@testable import SymlinkCore

final class LocalizationTests: XCTestCase {
    func testRegionalPreferencesAndFallback() {
        for tag in ["es-ES", "en-US", "ar-SA", "hi-IN", "bn-BD", "fr-CA", "zh-Hans-CN", "de-AT", "pt-BR", "it-IT"] {
            XCTAssertEqual(AppLanguage.resolve(tag), String(tag.prefix(2)))
        }
        XCTAssertEqual(AppLanguage.resolve("sv-SE"), "en")
        XCTAssertTrue(L("Scanning %@…", "/tmp/100%").contains("/tmp/100%"))
    }

    func testCatalogsMatchEnglish() throws {
        func catalog(_ language: String) throws -> [String: String] {
            let url = try XCTUnwrap(AppLanguage.resources.url(forResource: language, withExtension: "lproj"))
            return try PropertyListDecoder().decode([String: String].self, from: Data(contentsOf: url.appendingPathComponent("Localizable.strings")))
        }
        let english = try catalog("en")
        for code in AppLanguage.resources.localizations {
            let values = try catalog(code)
            XCTAssertEqual(Set(values.keys), Set(english.keys))
            for (key, value) in values {
                XCTAssertFalse(value.isEmpty)
                XCTAssertEqual(key.components(separatedBy: "%@").count, value.components(separatedBy: "%@").count, key)
            }
        }
    }
}
