#if os(iOS) || os(tvOS)
import UIKit

/// Old-map ornaments in the black, unmapped margins of the mosaic, in faded ink.
///
/// - Zoomed out: "Here be dragons" inscriptions, a small sea serpent and wave flourishes drawn in
///   image coordinates inside the largest margins. They fade out as you zoom in.
/// - Zoomed in: when a large blank area fills part of the screen, a small screen-sized
///   "Here be dragons" fades in there, pinned to that spot of the image so it pans with it.
final class UnchartedLabels {
    private let ink = UIColor(red: 0.86, green: 0.79, blue: 0.62, alpha: 0.4)
    private let fontName = "Baskerville-Italic"

    // MARK: Zoomed-out ornaments

    /// Glyph height in image pixels; about 12 points on screen at the fully zoomed-out view.
    private let fontSize: CGFloat = 400
    /// Stroke width in image pixels; about 1.2 points on screen when fully zoomed out.
    private let lineWidth: CGFloat = 36
    /// Bitmap pixels per image pixel for the zoomed-out text, which is only seen at roughly
    /// 0.03 to 0.08 screen points per image pixel.
    private let backingScale: CGFloat = 0.25
    /// Zoom, in doublings past fully zoomed out, at which the zoomed-out ornaments have faded.
    private let fadeOutDoublings: CGFloat = 1.3

    /// Placements inside the largest pure-black margins, found by scanning the overview image:
    /// the top-left corner (about 3,000 x 4,600 px) and the tall strip down the right edge
    /// (about 2,100 x 16,200 px).
    private let cornerTextCenter = CGPoint(x: 1_500, y: 2_000)
    private let serpentOrigin = CGPoint(x: 350, y: 3_650)
    private let stripTextCenter = CGPoint(x: 44_600, y: 14_200)

    /// Fades with zoom.
    private let overviewOrnaments = CALayer()
    /// Breathes very slowly, like light catching old ink.
    private let overviewInk = CALayer()

    // MARK: Zoomed-in inscription

    /// The deep-zoom inscription appears only past this many doublings beyond fully zoomed out.
    private let deepZoomDoublings: CGFloat = 2.2
    /// Size of the deep-zoom inscription in screen points, plus clear space required around it.
    private let deepLabelSize = CGSize(width: 190, height: 58)
    private let deepLabelClearance: CGFloat = 28
    /// Grid spacing, in points, used to look for blank space on screen.
    private let searchStep: CGFloat = 22
    /// After the inscription fades out, wait this long before placing another.
    private let deepCooldown: CFTimeInterval = 1.2

    private let deepLabel = CALayer()
    /// The image point the deep inscription is pinned to while it is shown.
    private var deepAnchor: CGPoint?
    private var deepHiddenAt: CFTimeInterval = 0
    /// Searching for blank space runs at most this often.
    private let searchInterval: CFTimeInterval = 0.2
    private var lastSearch: CFTimeInterval = 0
    private var blankMask: BlankMask?

    /// Whether an image point lies in a blank, unmapped area (false until the map has loaded).
    func isBlank(_ imagePoint: CGPoint) -> Bool {
        blankMask?.isBlank(imagePoint) ?? false
    }

    // MARK: - Setup

    /// `contentLayer` is in image pixels; `overlayLayer` is in view points above the content.
    /// The zoomed-out ornaments are hand-placed in the Carina mosaic's margins, so they are drawn
    /// only when `isCarina`; the zoomed-in inscription finds blank space in any image.
    func install(contentLayer: CALayer, overlayLayer: CALayer, displayScale: CGFloat,
                 overview: Data?, imageSize: CGSize, isCarina: Bool) {
        if isCarina {
            installOverviewOrnaments(in: contentLayer)
        }

        buildDeepLabel(displayScale: displayScale)
        deepLabel.opacity = 0
        overlayLayer.addSublayer(deepLabel)

        if !UIAccessibility.isReduceMotionEnabled {
            for layer in [overviewInk, deepLabel.sublayers?.first].compactMap({ $0 }) {
                let breathe = CABasicAnimation(keyPath: "opacity")
                breathe.fromValue = 1.0
                breathe.toValue = 0.82
                breathe.duration = 5
                breathe.autoreverses = true
                breathe.repeatCount = .infinity
                breathe.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                breathe.isRemovedOnCompletion = false
                layer.add(breathe, forKey: "breathe")
            }
        }

        // The overview of the whole mosaic doubles as a map of where it is blank.
        Task.detached(priority: .utility) {
            let mask = overview.flatMap { BlankMask(overview: $0, imageSize: imageSize) }
            await MainActor.run { self.blankMask = mask }
        }
    }

    /// Adds the "Here be dragons" text, serpent and waves at fixed spots in Carina's margins.
    private func installOverviewOrnaments(in contentLayer: CALayer) {
        overviewOrnaments.addSublayer(overviewInk)
        contentLayer.addSublayer(overviewOrnaments)
        addText(String(localized: "Here be\ndragons", comment: "Old-map inscription, two lines, drawn in uncharted areas"),
                center: cornerTextCenter, angle: -0.12, to: overviewInk,
                size: fontSize, scale: backingScale)
        addText(String(localized: "Here be dragons", comment: "Old-map inscription drawn in uncharted areas"),
                center: stripTextCenter, angle: .pi / 2, to: overviewInk,
                size: fontSize, scale: backingScale)
        addStroke(serpentPath(origin: serpentOrigin), width: lineWidth, to: overviewInk)
        for offset in [-2_650.0, 2_650.0] {
            addStroke(wavePath(from: CGPoint(x: stripTextCenter.x - 360, y: stripTextCenter.y + offset),
                               width: 720, amplitude: 55, waves: 3),
                      width: lineWidth, to: overviewInk)
        }
    }

    /// Keeps the screen-space inscription sharp on the current display.
    func setDisplayScale(_ scale: CGFloat) {
        deepLabel.sublayers?.first?.sublayers?.forEach { $0.contentsScale = scale }
    }

    // MARK: - Per-change update

    /// - Parameters:
    ///   - imageToView: maps image pixels to view points.
    ///   - rotation: the image's on-screen rotation, so the deep inscription turns with it.
    func update(scale: CGFloat, minScale: CGFloat, imageToView: CGAffineTransform,
                rotation: CGFloat, viewBounds: CGRect) {
        let doublings = log2(max(scale / minScale, 1))

        let overviewOpacity = Float(max(0, 1 - doublings / fadeOutDoublings))
        if overviewOrnaments.opacity != overviewOpacity {
            overviewOrnaments.opacity = overviewOpacity
            overviewOrnaments.isHidden = overviewOpacity == 0
        }

        updateDeepLabel(deep: doublings >= deepZoomDoublings, imageToView: imageToView,
                        rotation: rotation, viewBounds: viewBounds)
    }

    private func updateDeepLabel(deep: Bool, imageToView: CGAffineTransform, rotation: CGFloat,
                                 viewBounds: CGRect) {
        guard let mask = blankMask else { return }
        let viewToImage = imageToView.inverted()
        let isBlank = { (viewPoint: CGPoint) in mask.isBlank(viewPoint.applying(viewToImage)) }

        if let anchor = deepAnchor {
            let center = anchor.applying(imageToView)
            deepLabel.position = center
            deepLabel.setAffineTransform(CGAffineTransform(rotationAngle: rotation - 0.05))
            let stillFits = deep && viewBounds.insetBy(dx: 8, dy: 8).contains(center)
                && labelArea(around: center).allSatisfy(isBlank)
            if !stillFits {
                fadeDeepLabel(to: 0)
                deepAnchor = nil
                deepHiddenAt = CACurrentMediaTime()
            }
            return
        }

        let now = CACurrentMediaTime()
        guard deep, now - deepHiddenAt > deepCooldown, now - lastSearch > searchInterval else { return }
        lastSearch = now
        guard let spot = blankSpot(in: viewBounds, isBlank: isBlank) else { return }
        deepAnchor = spot.applying(viewToImage)
        deepLabel.position = spot
        deepLabel.setAffineTransform(CGAffineTransform(rotationAngle: rotation - 0.05))
        fadeDeepLabel(to: 1)
    }

    /// Sample points covering the inscription plus its clear space, centered on `center`.
    private func labelArea(around center: CGPoint) -> [CGPoint] {
        let halfWidth = deepLabelSize.width / 2 + deepLabelClearance
        let halfHeight = deepLabelSize.height / 2 + deepLabelClearance
        var points: [CGPoint] = []
        for dx in stride(from: -halfWidth, through: halfWidth, by: halfWidth / 3) {
            for dy in stride(from: -halfHeight, through: halfHeight, by: halfHeight / 2) {
                points.append(CGPoint(x: center.x + dx, y: center.y + dy))
            }
        }
        return points
    }

    /// The blank spot on screen nearest the middle of the blank area, if the blank area is large
    /// enough to feel like open, unmapped space rather than a sliver.
    private func blankSpot(in bounds: CGRect, isBlank: (CGPoint) -> Bool) -> CGPoint? {
        var blankPoints: [CGPoint] = []
        var total = 0
        for x in stride(from: bounds.minX + searchStep / 2, to: bounds.maxX, by: searchStep) {
            for y in stride(from: bounds.minY + searchStep / 2, to: bounds.maxY, by: searchStep) {
                total += 1
                let point = CGPoint(x: x, y: y)
                if isBlank(point) { blankPoints.append(point) }
            }
        }
        guard total > 0, Double(blankPoints.count) / Double(total) > 0.2 else { return nil }
        let centroid = CGPoint(x: blankPoints.map(\.x).reduce(0, +) / CGFloat(blankPoints.count),
                               y: blankPoints.map(\.y).reduce(0, +) / CGFloat(blankPoints.count))
        let inset = bounds.insetBy(dx: deepLabelSize.width / 2 + 16, dy: deepLabelSize.height / 2 + 40)
        return blankPoints
            .filter { inset.contains($0) }
            .sorted { hypot($0.x - centroid.x, $0.y - centroid.y) < hypot($1.x - centroid.x, $1.y - centroid.y) }
            .first { labelArea(around: $0).allSatisfy(isBlank) }
    }

    private func fadeDeepLabel(to opacity: Float) {
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = deepLabel.presentation()?.opacity ?? deepLabel.opacity
        fade.toValue = opacity
        fade.duration = opacity > 0 ? 1.2 : 0.5
        fade.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        deepLabel.opacity = opacity
        deepLabel.add(fade, forKey: "fade")
    }

    // MARK: - Drawing

    private func buildDeepLabel(displayScale: CGFloat) {
        let inner = CALayer()
        deepLabel.bounds = CGRect(origin: .zero, size: deepLabelSize)
        inner.frame = deepLabel.bounds
        deepLabel.addSublayer(inner)
        let center = CGPoint(x: deepLabelSize.width / 2, y: deepLabelSize.height / 2 - 8)
        addText(String(localized: "Here be dragons", comment: "Old-map inscription drawn in uncharted areas"),
                center: center, angle: 0, to: inner, size: 17, scale: displayScale)
        addStroke(wavePath(from: CGPoint(x: center.x - 34, y: center.y + 22), width: 68, amplitude: 2.5, waves: 3),
                  width: 0.9, to: inner)
    }

    private func addText(_ string: String, center: CGPoint, angle: CGFloat, to parent: CALayer,
                         size: CGFloat, scale: CGFloat) {
        let font = UIFont(name: fontName, size: size) ?? UIFont.italicSystemFont(ofSize: size)
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        let text = NSAttributedString(string: string, attributes: [
            .font: font,
            .foregroundColor: ink,
            .paragraphStyle: paragraph,
            .kern: size * 0.05,
        ])
        let bounds = text.boundingRect(with: CGSize(width: CGFloat.greatestFiniteMagnitude,
                                                    height: .greatestFiniteMagnitude),
                                       options: [.usesLineFragmentOrigin], context: nil).integral
        let layer = CATextLayer()
        layer.string = text
        layer.alignmentMode = .center
        layer.isWrapped = false
        layer.contentsScale = scale
        layer.bounds = CGRect(origin: .zero, size: bounds.size)
        layer.position = center
        layer.setAffineTransform(CGAffineTransform(rotationAngle: angle))
        parent.addSublayer(layer)
    }

    private func addStroke(_ path: UIBezierPath, width: CGFloat, to parent: CALayer) {
        let layer = CAShapeLayer()
        layer.path = path.cgPath
        layer.strokeColor = ink.cgColor
        layer.fillColor = nil
        layer.lineWidth = width
        layer.lineCap = .round
        layer.lineJoin = .round
        parent.addSublayer(layer)
    }

    /// A gentle wavy line starting at `start`, like the sea drawn on old charts.
    private func wavePath(from start: CGPoint, width: CGFloat, amplitude: CGFloat, waves: Int) -> UIBezierPath {
        let path = UIBezierPath()
        path.move(to: start)
        let step = width / CGFloat(waves * 2)
        for index in 0..<(waves * 2) {
            let x = start.x + step * CGFloat(index + 1)
            let control = CGPoint(x: x - step / 2, y: start.y + (index.isMultiple(of: 2) ? -amplitude : amplitude))
            path.addQuadCurve(to: CGPoint(x: x, y: start.y), controlPoint: control)
        }
        return path
    }

    /// A small sea serpent: a curled tail, three humps and a crested head rising from waves.
    /// `origin` is the left end of the waterline; the drawing is about 2,300 x 650 image pixels.
    private func serpentPath(origin o: CGPoint) -> UIBezierPath {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: o.x + x, y: o.y + y * 0.85) }
        let path = UIBezierPath()

        path.append(wavePath(from: p(0, 0), width: 2_300, amplitude: 38, waves: 8))
        path.append(wavePath(from: p(550, 160), width: 1_100, amplitude: 28, waves: 4))

        // Tail rising from the water and curling over.
        path.move(to: p(380, 0))
        path.addCurve(to: p(300, -420), controlPoint1: p(380, -180), controlPoint2: p(260, -300))
        path.addCurve(to: p(470, -390), controlPoint1: p(340, -520), controlPoint2: p(470, -500))
        path.addCurve(to: p(390, -300), controlPoint1: p(470, -320), controlPoint2: p(420, -290))

        // Three humps, each a little taller toward the head.
        for (centerX, radius) in [(CGFloat(780), CGFloat(160)), (1_180, 175), (1_590, 190)] {
            path.move(to: p(centerX - radius, 0))
            path.addArc(withCenter: p(centerX, 0), radius: radius * 0.85, startAngle: .pi, endAngle: 0, clockwise: true)
        }

        // Neck and head with an open jaw.
        path.move(to: p(1_930, 0))
        path.addCurve(to: p(2_080, -620), controlPoint1: p(1_930, -260), controlPoint2: p(1_990, -500))
        path.addCurve(to: p(2_330, -580), controlPoint1: p(2_160, -690), controlPoint2: p(2_270, -660))
        path.move(to: p(2_080, -620))
        path.addCurve(to: p(2_300, -490), controlPoint1: p(2_150, -545), controlPoint2: p(2_240, -505))
        path.move(to: p(2_050, 0))
        path.addCurve(to: p(2_150, -505), controlPoint1: p(2_070, -230), controlPoint2: p(2_100, -410))

        // Crest spines along the back of the neck.
        for (base, tip) in [((1_945.0, -230.0), (1_855.0, -290.0)),
                            ((1_970.0, -380.0), (1_885.0, -460.0)),
                            ((2_015.0, -525.0), (1_955.0, -620.0))] {
            path.move(to: p(base.0, base.1))
            path.addLine(to: p(tip.0, tip.1))
        }

        path.append(UIBezierPath(arcCenter: p(2_160, -600), radius: 16, startAngle: 0, endAngle: 2 * .pi, clockwise: true))
        return path
    }
}

/// Which parts of the mosaic are blank, at the resolution of the bundled overview image
/// (about 22 image pixels per sample). Anything outside the image also counts as blank.
private struct BlankMask: Sendable {
    private let width: Int
    private let height: Int
    private let samples: [UInt8]
    private let pixelsPerSample: CGFloat

    nonisolated init?(overview: Data, imageSize: CGSize) {
        guard let source = CGImageSourceCreateWithData(overview as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil),
              let context = CGContext(data: nil, width: image.width, height: image.height,
                                      bitsPerComponent: 8, bytesPerRow: image.width,
                                      space: CGColorSpaceCreateDeviceGray(),
                                      bitmapInfo: CGImageAlphaInfo.none.rawValue),
              let data = context.data
        else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        width = image.width
        height = image.height
        pixelsPerSample = imageSize.width / CGFloat(image.width)
        let pixels = data.bindMemory(to: UInt8.self, capacity: width * height)
        // Near-black counts as blank; JPEG noise in the empty margins stays well under this.
        samples = (0..<(width * height)).map { pixels[$0] < 8 ? 1 : 0 }
    }

    nonisolated func isBlank(_ imagePoint: CGPoint) -> Bool {
        let x = Int((imagePoint.x / pixelsPerSample).rounded(.down))
        let y = Int((imagePoint.y / pixelsPerSample).rounded(.down))
        guard x >= 0, y >= 0, x < width, y < height else { return true }
        return samples[y * width + x] == 1
    }
}
#endif
