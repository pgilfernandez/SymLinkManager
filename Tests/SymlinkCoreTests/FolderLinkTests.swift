import XCTest
@testable import SymlinkCore

final class FolderLinkTests: XCTestCase {
    func testExchange() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? fm.removeItem(at: root) }
        let a = root.appendingPathComponent("15_PHP", isDirectory: true)
        let b = root.appendingPathComponent("htdocs", isDirectory: true)
        for folder in [a,b] { try fm.createDirectory(at: folder, withIntermediateDirectories: true) }
        XCTAssertThrowsError(try FolderLink(original: a, link: a))
        XCTAssertThrowsError(try FolderLink(original: root, link: b))
        let back = try SymlinkService.create(name: "MAMP", directory: a, target: b)
        XCTAssertThrowsError(try FolderLink(original: a, link: b))
        try SymlinkService.remove(back.url)
        let old = try FolderLink(original: a, link: b)
        let data = Data("hello".utf8)
        try data.write(to: b.appendingPathComponent(".htaccess"))
        XCTAssertThrowsError(try old.apply())
        let keep = a.appendingPathComponent("keep")
        try data.write(to: keep)
        try fm.createSymbolicLink(at: b.appendingPathComponent("pointer"), withDestinationURL: keep)
        let plan = try FolderLink(original: a, link: b)
        let result = try plan.apply()
        XCTAssertNil(result.warning)
        XCTAssertEqual(try fm.contentsOfDirectory(atPath: root.path).sorted(), ["15_PHP", "htdocs"])
        XCTAssertEqual(try fm.contentsOfDirectory(atPath: b.path), ["keep"])
        XCTAssertEqual(try Data(contentsOf: keep), data)
        try data.write(to: b.appendingPathComponent("index.php"))
        XCTAssertEqual(try Data(contentsOf: a.appendingPathComponent("index.php")), data)
        try SymlinkService.remove(result.link.url)
        XCTAssertTrue(fm.fileExists(atPath: a.path))
    }
}
