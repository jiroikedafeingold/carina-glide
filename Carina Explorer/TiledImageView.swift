#if os(iOS) || os(tvOS)
import UIKit

/// Draws the tile pyramid through a CATiledLayer. The view's coordinate space is image pixels:
/// its bounds equal the full-resolution image size, and zooming is done by transforming it.
final class TiledImageView: UIView {
    override class var layerClass: AnyClass { PyramidTileLayer.self }

    private let pyramid: TilePyramid

    init(pyramid: TilePyramid) {
        self.pyramid = pyramid
        super.init(frame: CGRect(origin: .zero, size: pyramid.imageSize))
        (layer as? PyramidTileLayer)?.pyramid = pyramid
        // Tiles that have not been drawn yet stay transparent so the overview shows through.
        isOpaque = false
        backgroundColor = .clear
        // Re-tile when the window moves to a display with a different scale (for example
        // between iPhone Duo's displays or onto an external display).
        registerForTraitChanges([UITraitDisplayScale.self]) { (view: TiledImageView, _) in
            view.configureTiling()
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil { configureTiling() }
    }

    private func configureTiling() {
        guard let tiledLayer = layer as? CATiledLayer else { return }
        let displayScale = traitCollection.displayScale
        tiledLayer.contentsScale = displayScale
        // CATiledLayer renders levels at displayScale / 2^n screen pixels per image pixel
        // (3, 1.5, 0.75, ... on a 3x display). Sizing the layer tile to 512 * 3 / 4 = 384 pixels
        // makes each tile request cover exactly one 512-pixel pyramid tile at those levels.
        let edge = CGFloat(pyramid.tileSize) * displayScale / pow(2, ceil(log2(displayScale)))
        tiledLayer.tileSize = CGSize(width: edge, height: edge)
        tiledLayer.setNeedsDisplay()
    }
}

/// CATiledLayer subclass that fills each requested tile from the pyramid. Core Animation calls
/// `draw(in:)` concurrently on background threads, so this type is not main-actor isolated.
nonisolated final class PyramidTileLayer: CATiledLayer {
    override class func fadeDuration() -> CFTimeInterval { 0.1 }

    /// Set once, before the first draw.
    var pyramid: TilePyramid?

    override init() {
        super.init()
        levelsOfDetail = 8
        levelsOfDetailBias = 0
    }

    override init(layer: Any) {
        super.init(layer: layer)
        pyramid = (layer as? PyramidTileLayer)?.pyramid
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
    }

    override func draw(in ctx: CGContext) {
        guard let pyramid else { return }
        let screenPixelsPerImagePixel = abs(ctx.ctm.a)
        let level = pyramid.level(forScale: screenPixelsPerImagePixel)
        let factor = CGFloat(1 << level)
        // Image pixels covered by one pyramid tile at this level.
        let span = CGFloat(pyramid.tileSize) * factor

        let imageRect = CGRect(origin: .zero, size: pyramid.imageSize)
        let region = ctx.boundingBoxOfClipPath.intersection(imageRect)
        guard !region.isNull, !region.isEmpty else { return }

        let firstColumn = Int(floor(region.minX / span))
        let lastColumn = Int(ceil(region.maxX / span)) - 1
        let firstRow = Int(floor(region.minY / span))
        let lastRow = Int(ceil(region.maxY / span)) - 1

        for row in firstRow...lastRow {
            for column in firstColumn...lastColumn {
                guard let image = pyramid.tile(level: level, column: column, row: row) else { continue }
                let tileRect = CGRect(x: CGFloat(column) * span,
                                      y: CGFloat(row) * span,
                                      width: CGFloat(image.width) * factor,
                                      height: CGFloat(image.height) * factor)
                // The layer context has a top-left origin while Core Graphics draws images
                // bottom-up, so flip each tile into place.
                ctx.saveGState()
                ctx.translateBy(x: tileRect.minX, y: tileRect.maxY)
                ctx.scaleBy(x: 1, y: -1)
                ctx.draw(image, in: CGRect(origin: .zero, size: tileRect.size))
                ctx.restoreGState()
            }
        }
    }
}
#endif
