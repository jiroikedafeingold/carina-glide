#if os(iOS) || os(tvOS)
import UIKit

/// Shows the full-resolution (level 0) tiles as plain layers at the deepest zooms.
///
/// CATiledLayer renders at screen-pixel densities of contentsScale / 2^n. On a 3x display those
/// are 3, 1.5, 0.75 screen pixels per image pixel, so at the deepest zooms it enlarges each tile
/// 1.5x and the GPU shrinks it back, and the two resamples visibly soften fine stars. Here the
/// GPU maps each tile straight onto the screen in one step, which at full zoom is exactly one
/// image pixel per screen pixel. Elsewhere, and on 2x displays where the steps line up, the
/// overlay stays empty and CATiledLayer does all the drawing.
final class NativeTileOverlay {
    private let pyramid: TilePyramid
    private let container = CALayer()
    private var tiles: [Int: CALayer] = [:]
    private let loadQueue = DispatchQueue(label: "NativeTileOverlay", qos: .userInitiated, attributes: .concurrent)

    init(pyramid: TilePyramid) {
        self.pyramid = pyramid
        container.anchorPoint = .zero
        container.frame = CGRect(origin: .zero, size: pyramid.imageSize)
    }

    /// `contentLayer` is in image pixels, above the tiled image.
    func install(in contentLayer: CALayer) {
        contentLayer.addSublayer(container)
    }

    /// - Parameters:
    ///   - screenPixelsPerImagePixel: the on-screen density right now.
    ///   - displayScale: the tiled layer's contentsScale.
    ///   - visibleImageRect: the part of the image on screen, in image pixels.
    func update(screenPixelsPerImagePixel density: CGFloat, displayScale: CGFloat, visibleImageRect: CGRect) {
        // The density CATiledLayer renders at: the smallest of displayScale / 2^n that is at
        // least the on-screen density. It needs help only when that is above 1 (an enlarged tile).
        let pointsScale = density / displayScale
        let renderDensity = displayScale * pow(2, ceil(log2(max(pointsScale, .leastNonzeroMagnitude))))
        guard renderDensity > 1.001, !visibleImageRect.isNull else {
            removeAll()
            return
        }

        let size = CGFloat(pyramid.tileSize)
        let columns = Int(ceil(pyramid.imageSize.width / size))
        let rows = Int(ceil(pyramid.imageSize.height / size))
        let area = visibleImageRect.insetBy(dx: -size / 2, dy: -size / 2)
        let firstColumn = max(0, Int(floor(area.minX / size)))
        let lastColumn = min(columns - 1, Int(floor(area.maxX / size)))
        let firstRow = max(0, Int(floor(area.minY / size)))
        let lastRow = min(rows - 1, Int(floor(area.maxY / size)))
        guard firstColumn <= lastColumn, firstRow <= lastRow else {
            removeAll()
            return
        }

        var wanted = Set<Int>()
        for row in firstRow...lastRow {
            for column in firstColumn...lastColumn {
                wanted.insert(row * columns + column)
            }
        }
        for (key, layer) in tiles where !wanted.contains(key) {
            layer.removeFromSuperlayer()
            tiles[key] = nil
        }
        for key in wanted where tiles[key] == nil {
            let column = key % columns
            let row = key / columns
            let layer = CALayer()
            layer.actions = ["contents": NSNull(), "position": NSNull(), "bounds": NSNull(), "hidden": NSNull()]
            layer.frame = CGRect(x: CGFloat(column) * size, y: CGFloat(row) * size,
                                 width: min(size, pyramid.imageSize.width - CGFloat(column) * size),
                                 height: min(size, pyramid.imageSize.height - CGFloat(row) * size))
            layer.contentsGravity = .resize
            layer.isHidden = true
            container.addSublayer(layer)
            tiles[key] = layer
            loadQueue.async { [weak self, pyramid] in
                let image = pyramid.tile(level: 0, column: column, row: row)
                DispatchQueue.main.async {
                    // The tile may have scrolled away and been removed while loading.
                    guard let self, let layer = self.tiles[key], let image else { return }
                    CATransaction.begin()
                    CATransaction.setDisableActions(true)
                    layer.contents = image
                    layer.isHidden = false
                    CATransaction.commit()
                }
            }
        }
    }

    private func removeAll() {
        guard !tiles.isEmpty else { return }
        tiles.values.forEach { $0.removeFromSuperlayer() }
        tiles.removeAll()
    }
}
#endif
