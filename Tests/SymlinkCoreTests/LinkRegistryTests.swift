import XCTest
@testable import SymlinkCore

final class LinkRegistryTests: XCTestCase {
    func testRestoreWithoutScanningAndMerge() throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        let target = root.appendingPathComponent("Project")
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: root)
        }
        let registry = LinkRegistry(defaults: defaults)
        let link = try SymlinkService.create(name: "htdocs", directory: root, target: target)
        registry.save(link, name: "Course")
        let restored = LinkRegistry(defaults: defaults)
        XCTAssertEqual(restored.load().first?.name, "Course")
        XCTAssertEqual(restored.load().first?.createdByApp, false)
        registry.save(link, name: "Course", createdByApp: true)
        XCTAssertEqual(restored.load(merging: [link]).first?.createdByApp, true)
        XCTAssertEqual(restored.load(merging: [link]).count, 1)
        registry.save(link, name: "")
        XCTAssertEqual(restored.load().first?.name, "Project")
        XCTAssertEqual(restored.load().first?.createdByApp, true)
        try FileManager.default.removeItem(at: target)
        XCTAssertEqual(restored.load().first?.destinationExists, false)
        registry.forget(link)
        XCTAssertTrue(restored.load().isEmpty)
        let other = try SymlinkService.create(name: "", directory: root, target: root.appendingPathComponent("Missing"))
        XCTAssertEqual(other.url.lastPathComponent, "Missing")
        registry.save(other, name: "")
        try SymlinkService.remove(other.url)
        XCTAssertTrue(restored.load().isEmpty)
    }
}
