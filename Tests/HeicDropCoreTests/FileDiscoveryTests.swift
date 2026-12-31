import Foundation
import XCTest
@testable import HeicDropCore

final class FileDiscoveryTests: XCTestCase {
    private var tempDir: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        let base = FileManager.default.temporaryDirectory
        tempDir = base.appendingPathComponent("HeicDropTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let tempDir {
            try? FileManager.default.removeItem(at: tempDir)
        }
        try super.tearDownWithError()
    }

    private func createFile(at relativePath: String) throws -> URL {
        let url = tempDir.appendingPathComponent(relativePath)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        FileManager.default.createFile(atPath: url.path, contents: Data())
        return url
    }

    func testDiscoverFiltersNestedMixedFolderAndDeduplicates() throws {
        let fileA = try createFile(at: "a.heic")
        let fileB = try createFile(at: "B.HEIC")
        let fileC = try createFile(at: "sub/c.heif")
        _ = try createFile(at: "sub/d.jpg")
        _ = try createFile(at: ".hidden.heic")
        _ = try createFile(at: "notes.txt")

        let result = FileDiscovery.discover(from: [tempDir, fileA])

        let expected = [fileA, fileB, fileC]
            .map { $0.standardizedFileURL.resolvingSymlinksInPath() }
            .sorted { $0.path < $1.path }

        XCTAssertEqual(result.heicFiles, expected)
        XCTAssertEqual(result.ignoredCount, 2)
    }

    func testDiscoverSingleNonHeicFileReportsIgnored() throws {
        let png = try createFile(at: "photo.png")

        let result = FileDiscovery.discover(from: [png])

        XCTAssertTrue(result.heicFiles.isEmpty)
        XCTAssertEqual(result.ignoredCount, 1)
    }

    func testDiscoverSkipsDirectHiddenFiles() throws {
        let hiddenHeic = try createFile(at: ".secret.heic")
        let hiddenTxt = try createFile(at: ".secret.txt")

        let result = FileDiscovery.discover(from: [hiddenHeic, hiddenTxt])

        XCTAssertTrue(result.heicFiles.isEmpty)
        XCTAssertEqual(result.ignoredCount, 0)
    }

    func testDiscoverDeduplicatesSymlinksAndDirectIgnoredFiles() throws {
        let fileA = try createFile(at: "a.heic")
        let notes = try createFile(at: "notes.txt")
        let symlinkA = tempDir.appendingPathComponent("link_to_a.heic")
        try FileManager.default.createSymbolicLink(at: symlinkA, withDestinationURL: fileA)

        let result = FileDiscovery.discover(from: [tempDir, symlinkA, notes])

        let expected = [fileA.standardizedFileURL.resolvingSymlinksInPath()]
        XCTAssertEqual(result.heicFiles, expected)
        XCTAssertEqual(result.ignoredCount, 1)
    }
}
