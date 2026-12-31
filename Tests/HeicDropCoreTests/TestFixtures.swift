import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

enum TestFixtures {
    enum FixtureError: Error, LocalizedError {
        case contextCreationFailed
        case imageCreationFailed
        case destinationCreationFailed
        case destinationFinalizeFailed

        var errorDescription: String? {
            switch self {
            case .contextCreationFailed: return "Failed to create CGContext for HEIC fixture"
            case .imageCreationFailed: return "Failed to create CGImage for HEIC fixture"
            case .destinationCreationFailed: return "Failed to create HEIC CGImageDestination"
            case .destinationFinalizeFailed: return "Failed to finalize HEIC CGImageDestination"
            }
        }
    }

    static func createSampleHEIC(
        at url: URL,
        width: Int = 32,
        height: Int = 24,
        orientation: Int = 6,
        exifUserComment: String? = "HeicDropTest"
    ) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )

        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            throw FixtureError.contextCreationFailed
        }

        context.setFillColor(red: 0.2, green: 0.5, blue: 0.8, alpha: 1.0)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.setFillColor(red: 0.9, green: 0.3, blue: 0.2, alpha: 1.0)
        context.fill(CGRect(x: 2, y: 2, width: max(1, width / 2), height: max(1, height / 2)))

        guard let cgImage = context.makeImage() else {
            throw FixtureError.imageCreationFailed
        }

        guard let destination = CGImageDestinationCreateWithURL(
            url as CFURL,
            UTType.heic.identifier as CFString,
            1,
            nil
        ) else {
            throw FixtureError.destinationCreationFailed
        }

        var properties: [String: Any] = [
            kCGImagePropertyOrientation as String: orientation
        ]
        if let exifUserComment {
            properties[kCGImagePropertyExifDictionary as String] = [
                kCGImagePropertyExifUserComment as String: exifUserComment
            ]
        }

        CGImageDestinationAddImage(destination, cgImage, properties as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            throw FixtureError.destinationFinalizeFailed
        }
    }
}
