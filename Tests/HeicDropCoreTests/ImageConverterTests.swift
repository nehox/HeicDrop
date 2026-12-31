import Foundation
import ImageIO
import XCTest
@testable import HeicDropCore

private final class TrashRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var urls: [URL] = []

    var trashedURLs: [URL] {
        lock.lock()
        defer { lock.unlock() }
        return urls
    }

    func recordAndRemove(_ url: URL) throws {
        lock.lock()
        urls.append(url)
        lock.unlock()
        try FileManager.default.removeItem(at: url)
    }
}

final class ImageConverterTests: XCTestCase {
    private var tempDir: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        let base = FileManager.default.temporaryDirectory
        tempDir = base.appendingPathComponent("HeicDropConverterTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let tempDir {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: tempDir.path)
            try? FileManager.default.removeItem(at: tempDir)
        }
        try super.tearDownWithError()
    }

    func testConvertsValidHeicInSameDirectoryAndPreservesMetadata() throws {
        let sourceURL = tempDir.appendingPathComponent("vacation.HEIC")
        let expectedDestination = tempDir.appendingPathComponent("vacation.jpg")
        try TestFixtures.createSampleHEIC(
            at: sourceURL,
            width: 32,
            height: 24,
            orientation: 6,
            exifUserComment: "HeicDropTest"
        )

        let converter = ImageConverter()
        let outcome = converter.convert(
            sourceURL: sourceURL,
            options: ConversionOptions(jpegQuality: 0.90, deleteSourceOnSuccess: false)
        )

        XCTAssertEqual(
            outcome,
            .converted(source: sourceURL, destination: expectedDestination, trashedSource: false)
        )
        XCTAssertTrue(FileManager.default.fileExists(atPath: sourceURL.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: expectedDestination.path))

        guard let destSource = CGImageSourceCreateWithURL(expectedDestination as CFURL, nil) else {
            return XCTFail("Destination JPG is not readable via CGImageSource")
        }
        XCTAssertGreaterThan(CGImageSourceGetCount(destSource), 0)
        XCTAssertNotNil(CGImageSourceCreateImageAtIndex(destSource, 0, nil))

        let properties = CGImageSourceCopyPropertiesAtIndex(destSource, 0, nil) as? [String: Any]
        XCTAssertNotNil(properties)
        XCTAssertEqual(properties?[kCGImagePropertyOrientation as String] as? Int, 6)

        let exif = properties?[kCGImagePropertyExifDictionary as String] as? [String: Any]
        XCTAssertEqual(exif?[kCGImagePropertyExifUserComment as String] as? String, "HeicDropTest")
    }

    func testTrashesSourceOnlyWhenEnabledAndConversionSucceeds() throws {
        let sourceURL = tempDir.appendingPathComponent("portrait.heic")
        let expectedDestination = tempDir.appendingPathComponent("portrait.jpg")
        try TestFixtures.createSampleHEIC(at: sourceURL)

        let recorder = TrashRecorder()
        let converter = ImageConverter(trashHandler: { url in
            try recorder.recordAndRemove(url)
        })

        let outcome = converter.convert(
            sourceURL: sourceURL,
            options: ConversionOptions(jpegQuality: 0.90, deleteSourceOnSuccess: true)
        )

        XCTAssertEqual(
            outcome,
            .converted(source: sourceURL, destination: expectedDestination, trashedSource: true)
        )
        XCTAssertEqual(recorder.trashedURLs, [sourceURL])
        XCTAssertFalse(FileManager.default.fileExists(atPath: sourceURL.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: expectedDestination.path))
    }

    func testSkipsExistingJpgAndNeverTrashesSource() throws {
        let sourceURL = tempDir.appendingPathComponent("photo.HEIC")
        let existingJpg = tempDir.appendingPathComponent("photo.jpg")
        try TestFixtures.createSampleHEIC(at: sourceURL)
        let sentinelData = Data("sentinel".utf8)
        try sentinelData.write(to: existingJpg)

        let recorder = TrashRecorder()
        let converter = ImageConverter(trashHandler: { url in
            try recorder.recordAndRemove(url)
        })

        let outcome = converter.convert(
            sourceURL: sourceURL,
            options: ConversionOptions(deleteSourceOnSuccess: true)
        )

        XCTAssertEqual(outcome, .skippedExisting(source: sourceURL, destination: existingJpg))
        XCTAssertEqual(try Data(contentsOf: existingJpg), sentinelData)
        XCTAssertTrue(FileManager.default.fileExists(atPath: sourceURL.path))
        XCTAssertTrue(recorder.trashedURLs.isEmpty)
    }

    func testCorruptHeicFailsCleanlyWithoutLeftoverFilesOrTrashing() throws {
        let sourceURL = tempDir.appendingPathComponent("broken.heic")
        let expectedDestination = tempDir.appendingPathComponent("broken.jpg")
        try Data("not a valid heic image".utf8).write(to: sourceURL)

        let recorder = TrashRecorder()
        let converter = ImageConverter(trashHandler: { url in
            try recorder.recordAndRemove(url)
        })

        let outcome = converter.convert(
            sourceURL: sourceURL,
            options: ConversionOptions(deleteSourceOnSuccess: true)
        )

        if case .failed(let failedSource, let reason) = outcome {
            XCTAssertEqual(failedSource, sourceURL)
            XCTAssertFalse(reason.isEmpty)
        } else {
            XCTFail("Expected .failed outcome, got \(outcome)")
        }

        XCTAssertTrue(FileManager.default.fileExists(atPath: sourceURL.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: expectedDestination.path))
        XCTAssertTrue(recorder.trashedURLs.isEmpty)

        let remainingFiles = try FileManager.default.contentsOfDirectory(atPath: tempDir.path)
        XCTAssertEqual(remainingFiles, ["broken.heic"])
    }

    func testReadOnlyDirectoryFailsCleanlyWithoutTrashingSource() throws {
        let readOnlyDir = tempDir.appendingPathComponent("readonly", isDirectory: true)
        try FileManager.default.createDirectory(at: readOnlyDir, withIntermediateDirectories: true)
        let sourceURL = readOnlyDir.appendingPathComponent("locked.heic")
        try TestFixtures.createSampleHEIC(at: sourceURL)

        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: readOnlyDir.path)
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: readOnlyDir.path)
        }

        let recorder = TrashRecorder()
        let converter = ImageConverter(trashHandler: { url in
            try recorder.recordAndRemove(url)
        })

        let outcome = converter.convert(
            sourceURL: sourceURL,
            options: ConversionOptions(deleteSourceOnSuccess: true)
        )

        if case .failed(let failedSource, let reason) = outcome {
            XCTAssertEqual(failedSource, sourceURL)
            XCTAssertFalse(reason.isEmpty)
        } else {
            XCTFail("Expected .failed outcome, got \(outcome)")
        }

        XCTAssertTrue(FileManager.default.fileExists(atPath: sourceURL.path))
        XCTAssertTrue(recorder.trashedURLs.isEmpty)
    }
}
