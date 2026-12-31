import Foundation
import os
import XCTest
@testable import HeicDropCore

final class BatchCoordinatorTests: XCTestCase {
    private var tempDir: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("HeicDropBatchTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let tempDir, FileManager.default.fileExists(atPath: tempDir.path) {
            try? FileManager.default.removeItem(at: tempDir)
        }
        try super.tearDownWithError()
    }

    func testProcessesMixedBatchInParallelAndReportsProgress() async throws {
        // 3 clean valid HEIC files (including 1 inside a subdirectory)
        let clean1 = tempDir.appendingPathComponent("clean1.heic")
        let clean2 = tempDir.appendingPathComponent("clean2.heic")
        let subDir = tempDir.appendingPathComponent("nested", isDirectory: true)
        let clean3 = subDir.appendingPathComponent("clean3.heic")

        try TestFixtures.createSampleHEIC(at: clean1)
        try TestFixtures.createSampleHEIC(at: clean2)
        try TestFixtures.createSampleHEIC(at: clean3)

        // 1 valid HEIC file with a pre-existing .jpg of the same stem (collision)
        let collidingHEIC = tempDir.appendingPathComponent("colliding.heic")
        let collidingJPG = tempDir.appendingPathComponent("colliding.jpg")
        try TestFixtures.createSampleHEIC(at: collidingHEIC)
        let originalJPGData = Data("pre-existing-jpeg".utf8)
        try originalJPGData.write(to: collidingJPG)

        // 1 corrupt .heic file (invalid bytes)
        let corruptHEIC = tempDir.appendingPathComponent("corrupt.heic")
        try Data("not a valid heic image".utf8).write(to: corruptHEIC)

        // 1 .txt file (ignored)
        let txtFile = tempDir.appendingPathComponent("readme.txt")
        try Data("ignore me".utf8).write(to: txtFile)

        let coordinator = BatchCoordinator()
        let recordedProgress = OSAllocatedUnfairLock<[BatchProgress]>(initialState: [])

        let summary = await coordinator.process(
            urls: [clean1, clean2, subDir, collidingHEIC, corruptHEIC, txtFile],
            options: ConversionOptions(jpegQuality: 0.90, deleteSourceOnSuccess: false),
            onProgress: { progress in
                recordedProgress.withLock { $0.append(progress) }
            }
        )

        XCTAssertEqual(summary.convertedCount, 3)
        XCTAssertEqual(summary.skippedCount, 1)
        XCTAssertEqual(summary.failedCount, 1)
        XCTAssertEqual(summary.ignoredCount, 1)
        XCTAssertEqual(summary.outcomes.count, 5)

        // Verify expected outputs exist and colliding JPEG was untouched
        XCTAssertTrue(FileManager.default.fileExists(atPath: clean1.deletingPathExtension().appendingPathExtension("jpg").path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: clean2.deletingPathExtension().appendingPathExtension("jpg").path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: clean3.deletingPathExtension().appendingPathExtension("jpg").path))
        XCTAssertEqual(try Data(contentsOf: collidingJPG), originalJPGData)

        let progressEvents = recordedProgress.withLock { $0 }
        XCTAssertEqual(progressEvents.count, 5)
        XCTAssertEqual(progressEvents.map(\.completed), [1, 2, 3, 4, 5])
        XCTAssertTrue(progressEvents.allSatisfy { $0.total == 5 })
        XCTAssertEqual(progressEvents.last?.completed, 5)
        XCTAssertEqual(progressEvents.last?.total, 5)
    }

    func testEmptyInputAndNoHeicFilesFinishCleanlyWithoutHanging() async throws {
        let coordinator = BatchCoordinator()
        let progressCount = OSAllocatedUnfairLock<Int>(initialState: 0)

        let emptySummary = await coordinator.process(
            urls: [],
            options: ConversionOptions(),
            onProgress: { _ in
                progressCount.withLock { $0 += 1 }
            }
        )

        XCTAssertEqual(emptySummary.outcomes.count, 0)
        XCTAssertEqual(emptySummary.convertedCount, 0)
        XCTAssertEqual(emptySummary.skippedCount, 0)
        XCTAssertEqual(emptySummary.failedCount, 0)
        XCTAssertEqual(emptySummary.ignoredCount, 0)
        XCTAssertEqual(progressCount.withLock { $0 }, 0)

        let txtFile = tempDir.appendingPathComponent("only.txt")
        try Data("plain text".utf8).write(to: txtFile)

        let ignoredOnlySummary = await coordinator.process(
            urls: [txtFile],
            options: ConversionOptions(),
            onProgress: { _ in
                progressCount.withLock { $0 += 1 }
            }
        )

        XCTAssertEqual(ignoredOnlySummary.outcomes.count, 0)
        XCTAssertEqual(ignoredOnlySummary.convertedCount, 0)
        XCTAssertEqual(ignoredOnlySummary.skippedCount, 0)
        XCTAssertEqual(ignoredOnlySummary.failedCount, 0)
        XCTAssertEqual(ignoredOnlySummary.ignoredCount, 1)
        XCTAssertEqual(progressCount.withLock { $0 }, 0)
    }
}
