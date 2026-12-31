import Foundation

public struct DiscoveryResult: Sendable, Equatable {
    public let heicFiles: [URL]
    public let ignoredCount: Int

    public init(heicFiles: [URL], ignoredCount: Int) {
        self.heicFiles = heicFiles
        self.ignoredCount = ignoredCount
    }
}

public enum FileDiscovery {
    public static let supportedExtensions: Set<String> = ["heic", "heif"]

    public static func discover(from urls: [URL]) -> DiscoveryResult {
        let fileManager = FileManager.default
        var seenFiles: Set<URL> = []
        var heicFiles: [URL] = []
        var ignoredCount = 0

        func classifyRegularFile(_ resolvedURL: URL) {
            guard seenFiles.insert(resolvedURL).inserted else { return }
            let ext = resolvedURL.pathExtension.lowercased()
            if supportedExtensions.contains(ext) {
                heicFiles.append(resolvedURL)
            } else {
                ignoredCount += 1
            }
        }

        for url in urls {
            let resolved = url.standardizedFileURL.resolvingSymlinksInPath()
            guard let values = try? resolved.resourceValues(forKeys: [.isDirectoryKey, .isRegularFileKey]) else {
                continue
            }

            if values.isDirectory == true {
                guard let enumerator = fileManager.enumerator(
                    at: resolved,
                    includingPropertiesForKeys: [.isRegularFileKey, .isDirectoryKey],
                    options: [.skipsHiddenFiles]
                ) else {
                    continue
                }

                for case let childURL as URL in enumerator {
                    let resolvedChild = childURL.standardizedFileURL.resolvingSymlinksInPath()
                    guard let childValues = try? resolvedChild.resourceValues(forKeys: [.isRegularFileKey]),
                          childValues.isRegularFile == true else {
                        continue
                    }
                    classifyRegularFile(resolvedChild)
                }
            } else if values.isRegularFile == true {
                if url.lastPathComponent.hasPrefix(".") || resolved.lastPathComponent.hasPrefix(".") {
                    continue
                }
                classifyRegularFile(resolved)
            }
        }

        heicFiles.sort { $0.path < $1.path }
        return DiscoveryResult(heicFiles: heicFiles, ignoredCount: ignoredCount)
    }
}
