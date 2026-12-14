import XCTest
@testable import SymlinkCore

final class SymlinkServiceTests: XCTestCase {
    func testScanRelativeBrokenAndLibraryExclusion() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at: root.appendingPathComponent("Library"), withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }
        try Data("test".utf8).write(to: root.appendingPathComponent("target"))
        try fm.createSymbolicLink(atPath: root.appendingPathComponent("relative").path, withDestinationPath: "target")
        try fm.createSymbolicLink(atPath: root.appendingPathComponent("broken").path, withDestinationPath: "missing")
        try fm.createSymbolicLink(atPath: root.appendingPathComponent("Library/hidden").path, withDestinationPath: "../target")
        let result = SymlinkService.scan(home: root, includeLibrary: false)
        XCTAssertEqual(result.links.count, 2)
        XCTAssertEqual(result.links.first { $0.name == "relative" }?.destinationExists, true)
        XCTAssertEqual(result.links.first { $0.name == "broken" }?.destinationExists, false)
        XCTAssertEqual(SymlinkService.scan(home: root, includeLibrary: true).links.count, 3)
    }

    func testSafeRemovalAndNoOverwrite() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }
        let target = root.appendingPathComponent("target")
        try fm.createDirectory(at: target, withIntermediateDirectories: true)
        let child = target.appendingPathComponent("keep")
        try Data("keep".utf8).write(to: child)
        let link = try SymlinkService.create(name: "link", directory: root, target: target)
        XCTAssertThrowsError(try SymlinkService.create(name: "link", directory: root, target: target))
        try SymlinkService.remove(link.url)
        XCTAssertFalse(SymlinkService.isSymbolicLink(link.url))
        XCTAssertTrue(fm.fileExists(atPath: child.path))
        XCTAssertThrowsError(try SymlinkService.remove(target))
        XCTAssertTrue(fm.fileExists(atPath: child.path))
        let broken = try SymlinkService.create(name: "broken", directory: root, target: root.appendingPathComponent("absent"))
        try SymlinkService.remove(broken.url)
        XCTAssertFalse(SymlinkService.isSymbolicLink(broken.url))
        XCTAssertThrowsError(try SymlinkService.create(name: "../escape", directory: root, target: target))
    }
}
