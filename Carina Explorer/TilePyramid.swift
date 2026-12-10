import Foundation
import ImageIO
import CoreGraphics

/// Describes the pre-sliced tile pyramid in the app bundle (produced by Scripts/make_tiles.py)
/// and loads and caches individual tiles. Used from CATiledLayer's background drawing threads,
/// so it is deliberately not main-actor isolated.
nonisolated final class TilePyramid: @unchecked Sendable {
    static let shared = TilePyramid()

    /// Full-resolution image size in pixels.
    let imageSize = CGSize(width: 45680, height: 28406)
    /// Tile edge length in pixels at every level.
    let tileSize = 512
    /// Number of levels; level `k` is the full image downscaled by 2^k.
    let levelCount = 6

    private let tileDirectory: URL
    private let cache = NSCache<NSString, CGImage>()

    private init() {
        let resources = Bundle.main.resourceURL ?? Bundle.main.bundleURL
        // Xcode may either flatten the Tiles folder into the bundle root or keep it as a folder.
        let folder = resources.appendingPathComponent("Tiles", isDirectory: true)
        tileDirectory = FileManager.default.fileExists(atPath: folder.path) ? folder : resources
        cache.totalCostLimit = 256 << 20
    }

    var overviewURL: URL {
        tileDirectory.appendingPathComponent("carina_overview.jpg")
    }

    /// The pyramid level whose pixels are at least as dense as `scale` screen pixels per image pixel.
    func level(forScale scale: CGFloat) -> Int {
        guard scale < 1 else { return 0 }
        return min(levelCount - 1, Int(floor(-log2(scale) + 0.001)))
    }

    func tile(level: Int, column: Int, row: Int) -> CGImage? {
        let key = "\(level)_\(column)_\(row)" as NSString
        if let cached = cache.object(forKey: key) {
            return cached
        }
        let url = tileDirectory.appendingPathComponent("carina_L\(level)_\(column)_\(row).jpg")
        let options = [kCGImageSourceShouldCacheImmediately: true] as CFDictionary
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, options) else {
            return nil
        }
        cache.setObject(image, forKey: key, cost: image.bytesPerRow * image.height)
        return image
    }
}
