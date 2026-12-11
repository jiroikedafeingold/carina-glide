import Foundation
import ImageIO
import CoreGraphics

/// Describes one image's pre-sliced tile pyramid (produced by Scripts/make_tiles.py) and loads
/// and caches individual tiles. Used from CATiledLayer's background drawing threads, so it is
/// deliberately not main-actor isolated.
nonisolated final class TilePyramid: @unchecked Sendable {
    /// The image's ID, which is also the prefix of its tile file names.
    let imageID: String
    /// Full-resolution image size in pixels.
    let imageSize: CGSize
    /// Tile edge length in pixels at every level.
    let tileSize = 512
    /// Number of levels; level `k` is the full image downscaled by 2^k.
    let levelCount = 6

    /// Reads one of the image's files by name, or returns nil if it isn't on this device.
    typealias Loader = @Sendable (String) -> Data?

    private let load: Loader
    private let cache = NSCache<NSString, CGImage>()

    /// `load` reads each file by name. Downloaded images are read through the asset pack
    /// manager from their own pack, not by folder path.
    init(imageID: String, imageSize: CGSize, load: @escaping Loader) {
        self.imageID = imageID
        self.imageSize = imageSize
        self.load = load
        cache.totalCostLimit = 256 << 20
    }

    /// For tiles that all sit in one folder, such as the built-in Carina tiles.
    convenience init(imageID: String, imageSize: CGSize, directory: URL) {
        self.init(imageID: imageID, imageSize: imageSize) {
            try? Data(contentsOf: directory.appendingPathComponent($0), options: .mappedIfSafe)
        }
    }

    /// Where the built-in Carina tiles live in the app bundle.
    static var builtInDirectory: URL {
        let resources = Bundle.main.resourceURL ?? Bundle.main.bundleURL
        // Xcode may either flatten the Tiles folder into the bundle root or keep it as a folder.
        let folder = resources.appendingPathComponent("Tiles", isDirectory: true)
        return FileManager.default.fileExists(atPath: folder.path) ? folder : resources
    }

    /// The low-resolution picture of the whole image (JPEG data).
    var overviewData: Data? {
        load("\(imageID)_overview.jpg")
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
        let options = [kCGImageSourceShouldCacheImmediately: true] as CFDictionary
        guard let data = load("\(imageID)_L\(level)_\(column)_\(row).jpg"),
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, options) else {
            return nil
        }
        cache.setObject(image, forKey: key, cost: image.bytesPerRow * image.height)
        return image
    }
}
