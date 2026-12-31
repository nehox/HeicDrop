import Foundation
import HeicDropCore
import Observation

@MainActor
@Observable
public final class AppState {
    public static let deleteSourceKey = "heicdrop.deleteSourceOnSuccess"
    public static let jpegQualityKey = "heicdrop.jpegQuality"

    @ObservationIgnored
    private let defaults: UserDefaults

    @ObservationIgnored
    private let coordinator: BatchCoordinator

    @ObservationIgnored
    private var pendingBatches: [[URL]] = []

    @ObservationIgnored
    private var processingTask: Task<Void, Never>?

    public var deleteSourceOnSuccess: Bool {
        didSet {
            defaults.set(deleteSourceOnSuccess, forKey: Self.deleteSourceKey)
        }
    }

    public var jpegQuality: Double {
        didSet {
            let clamped = min(max(jpegQuality, 0.50), 1.00)
            if clamped != jpegQuality {
                jpegQuality = clamped
                return
            }
            defaults.set(clamped, forKey: Self.jpegQualityKey)
        }
    }

    public private(set) var isProcessing: Bool = false
    public private(set) var completedCount: Int = 0
    public private(set) var totalCount: Int = 0
    public private(set) var ignoredCount: Int = 0
    public private(set) var outcomes: [ConversionOutcome] = []

    public var convertedCount: Int {
        outcomes.reduce(into: 0) { count, outcome in
            if case .converted = outcome {
                count += 1
            }
        }
    }

    public var skippedExistingCount: Int {
        outcomes.reduce(into: 0) { count, outcome in
            if case .skippedExisting = outcome {
                count += 1
            }
        }
    }

    public var totalIgnoredCount: Int {
        skippedExistingCount + ignoredCount
    }

    public var failedCount: Int {
        outcomes.reduce(into: 0) { count, outcome in
            if case .failed = outcome {
                count += 1
            }
        }
    }

    public var hasHistory: Bool {
        !outcomes.isEmpty || ignoredCount > 0
    }

    public init(
        defaults: UserDefaults = .standard,
        coordinator: BatchCoordinator = BatchCoordinator()
    ) {
        self.defaults = defaults
        self.coordinator = coordinator

        self.deleteSourceOnSuccess = defaults.object(forKey: Self.deleteSourceKey) as? Bool ?? false

        if defaults.object(forKey: Self.jpegQualityKey) != nil {
            let stored = defaults.double(forKey: Self.jpegQualityKey)
            self.jpegQuality = min(max(stored, 0.50), 1.00)
        } else {
            self.jpegQuality = 0.90
        }
    }

    public func enqueue(urls: [URL]) {
        guard !urls.isEmpty else { return }
        pendingBatches.append(urls)
        startProcessingIfNeeded()
    }

    public func clearHistory() {
        guard !isProcessing else { return }
        outcomes.removeAll()
        ignoredCount = 0
        completedCount = 0
        totalCount = 0
    }

    private func startProcessingIfNeeded() {
        guard !isProcessing else { return }
        isProcessing = true

        processingTask = Task { [weak self] in
            guard let self else { return }
            await self.drainQueue()
        }
    }

    private func drainQueue() async {
        while !pendingBatches.isEmpty {
            let batch = pendingBatches.removeFirst()
            completedCount = 0
            totalCount = 0

            let options = ConversionOptions(
                jpegQuality: jpegQuality,
                deleteSourceOnSuccess: deleteSourceOnSuccess
            )

            let (stream, continuation) = AsyncStream<BatchProgress>.makeStream()
            let coordinator = self.coordinator

            let batchTask = Task {
                let summary = await coordinator.process(urls: batch, options: options) { progress in
                    continuation.yield(progress)
                }
                continuation.finish()
                return summary
            }

            for await progress in stream {
                completedCount = progress.completed
                totalCount = progress.total
                outcomes.append(progress.latestOutcome)
            }

            let summary = await batchTask.value
            ignoredCount += summary.ignoredCount
        }

        isProcessing = false
        processingTask = nil
    }
}
