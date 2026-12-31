import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

public struct ConversionOptions: Sendable {
    public let jpegQuality: Double
    public let deleteSourceOnSuccess: Bool

    public init(jpegQuality: Double = 0.90, deleteSourceOnSuccess: Bool = false) {
        self.jpegQuality = jpegQuality
        self.deleteSourceOnSuccess = deleteSourceOnSuccess
    }
}

public enum ConversionOutcome: Sendable, Equatable {
    case converted(source: URL, destination: URL, trashedSource: Bool)
    case skippedExisting(source: URL, destination: URL)
    case failed(source: URL, reason: String)
}

public struct ImageConverter: Sendable {
    private let trashHandler: @Sendable (URL) throws -> Void

    public static let defaultTrashHandler: @Sendable (URL) throws -> Void = { url in
        try FileManager.default.trashItem(at: url, resultingItemURL: nil)
    }

    public init(trashHandler: @escaping @Sendable (URL) throws -> Void = ImageConverter.defaultTrashHandler) {
        self.trashHandler = trashHandler
    }

    public func convert(sourceURL: URL, options: ConversionOptions) -> ConversionOutcome {
        let fileManager = FileManager.default

        // 1. Compute destination URL in the same directory with .jpg extension.
        let destinationURL = sourceURL.deletingPathExtension().appendingPathExtension("jpg")

        // 2. Skip if destination already exists (never overwrite, never trash source).
        if fileManager.fileExists(atPath: destinationURL.path) {
            return .skippedExisting(source: sourceURL, destination: destinationURL)
        }

        // 3. Open and validate the source image and read its metadata properties.
        guard let imageSource = CGImageSourceCreateWithURL(sourceURL as CFURL, nil) else {
            return .failed(source: sourceURL, reason: "Impossible d'ouvrir l'image source.")
        }
        guard CGImageSourceGetCount(imageSource) > 0,
              CGImageSourceCreateImageAtIndex(imageSource, 0, nil) != nil else {
            return .failed(source: sourceURL, reason: "Impossible de décoder l'image source.")
        }
        let sourceProperties = (CGImageSourceCopyPropertiesAtIndex(imageSource, 0, nil) as? [CFString: Any]) ?? [:]

        // 4. Create sibling temp URL in the same directory and always clean up on exit if still present.
        let directoryURL = sourceURL.deletingLastPathComponent()
        let stem = sourceURL.deletingPathExtension().lastPathComponent
        let tempURL = directoryURL.appendingPathComponent(".\(stem).\(UUID().uuidString).heicdrop.tmp")
        defer {
            if fileManager.fileExists(atPath: tempURL.path) {
                try? fileManager.removeItem(at: tempURL)
            }
        }

        // 5. Write JPEG preserving EXIF, orientation, and color profile.
        guard let destination = CGImageDestinationCreateWithURL(
            tempURL as CFURL,
            UTType.jpeg.identifier as CFString,
            1,
            nil
        ) else {
            return .failed(source: sourceURL, reason: "Impossible de créer le fichier JPEG temporaire.")
        }

        let clampedQuality = min(max(options.jpegQuality, 0.5), 1.0)
        var mergedProperties = sourceProperties
        mergedProperties[kCGImageDestinationLossyCompressionQuality] = clampedQuality

        CGImageDestinationAddImageFromSource(destination, imageSource, 0, mergedProperties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            return .failed(source: sourceURL, reason: "Échec de l'encodage JPEG.")
        }

        // 6. Verify temp file is non-empty, readable via ImageIO, and has valid pixel dimensions.
        guard verifyJPEG(at: tempURL) else {
            return .failed(source: sourceURL, reason: "Le fichier JPEG converti est invalide.")
        }

        // 7. Atomically move temp file into final destination, respecting collisions.
        do {
            try fileManager.moveItem(at: tempURL, to: destinationURL)
        } catch let error as NSError {
            if (error.domain == NSCocoaErrorDomain && error.code == CocoaError.fileWriteFileExists.rawValue)
                || fileManager.fileExists(atPath: destinationURL.path) {
                return .skippedExisting(source: sourceURL, destination: destinationURL)
            }
            return .failed(source: sourceURL, reason: "Impossible d'enregistrer le fichier JPEG : \(error.localizedDescription)")
        }

        // 8. Only after verified move succeeds, optionally move the source to Trash.
        var trashedSource = false
        if options.deleteSourceOnSuccess {
            do {
                try trashHandler(sourceURL)
                trashedSource = true
            } catch {
                trashedSource = false
            }
        }

        return .converted(source: sourceURL, destination: destinationURL, trashedSource: trashedSource)
    }

    private func verifyJPEG(at url: URL) -> Bool {
        guard let resourceValues = try? url.resourceValues(forKeys: [.fileSizeKey]),
              let fileSize = resourceValues.fileSize,
              fileSize > 0 else {
            return false
        }

        guard let verifySource = CGImageSourceCreateWithURL(url as CFURL, nil),
              CGImageSourceGetCount(verifySource) > 0,
              let properties = CGImageSourceCopyPropertiesAtIndex(verifySource, 0, nil) as? [CFString: Any],
              let pixelWidth = properties[kCGImagePropertyPixelWidth] as? Int,
              let pixelHeight = properties[kCGImagePropertyPixelHeight] as? Int,
              pixelWidth > 0,
              pixelHeight > 0,
              CGImageSourceCreateImageAtIndex(verifySource, 0, nil) != nil else {
            return false
        }

        return true
    }
}
