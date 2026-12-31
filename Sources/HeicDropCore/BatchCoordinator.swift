import Foundation

public struct BatchProgress: Sendable {
    public let completed: Int
    public let total: Int
    public let latestOutcome: ConversionOutcome

    public init(completed: Int, total: Int, latestOutcome: ConversionOutcome) {
        self.completed = completed
        self.total = total
        self.latestOutcome = latestOutcome
    }
}

public struct BatchSummary: Sendable {
    public let outcomes: [ConversionOutcome]
    public let ignoredCount: Int

    public init(outcomes: [ConversionOutcome], ignoredCount: Int) {
        self.outcomes = outcomes
        self.ignoredCount = ignoredCount
    }

    public var convertedCount: Int {
        outcomes.reduce(into: 0) { count, outcome in
            if case .converted = outcome {
                count += 1
            }
        }
    }

    public var skippedCount: Int {
        outcomes.reduce(into: 0) { count, outcome in
            if case .skippedExisting = outcome {
                count += 1
            }
        }
    }

    public var failedCount: Int {
        outcomes.reduce(into: 0) { count, outcome in
            if case .failed = outcome {
                count += 1
            }
        }
    }
}

public actor BatchCoordinator {
    public static var defaultMaxConcurrency: Int {
        min(max(ProcessInfo.processInfo.activeProcessorCount, 2), 6)
    }

    private let converter: ImageConverter
    private let maxConcurrency: Int

    public init(
        converter: ImageConverter = ImageConverter(),
        maxConcurrency: Int = BatchCoordinator.defaultMaxConcurrency
    ) {
        self.converter = converter
        self.maxConcurrency = max(1, maxConcurrency)
    }

    public func process(
        urls: [URL],
        options: ConversionOptions,
        onProgress: @escaping @Sendable (BatchProgress) -> Void
    ) async -> BatchSummary {
        let discovery = FileDiscovery.discover(from: urls)
        let files = discovery.heicFiles

        guard !files.isEmpty else {
            return BatchSummary(outcomes: [], ignoredCount: discovery.ignoredCount)
        }

        let converter = self.converter
        let limit = min(maxConcurrency, files.count)
        let total = files.count

        var outcomes: [ConversionOutcome] = []
        outcomes.reserveCapacity(total)

        await withTaskGroup(of: ConversionOutcome.self) { group in
            var nextIndex = 0

            while nextIndex < limit {
                let fileURL = files[nextIndex]
                nextIndex += 1
                group.addTask {
                    converter.convert(sourceURL: fileURL, options: options)
                }
            }

            var completed = 0
            for await outcome in group {
                outcomes.append(outcome)
                completed += 1
                onProgress(
                    BatchProgress(
                        completed: completed,
                        total: total,
                        latestOutcome: outcome
                    )
                )

                if nextIndex < files.count {
                    let fileURL = files[nextIndex]
                    nextIndex += 1
                    group.addTask {
                        converter.convert(sourceURL: fileURL, options: options)
                    }
                }
            }
        }

        return BatchSummary(outcomes: outcomes, ignoredCount: discovery.ignoredCount)
    }
}
