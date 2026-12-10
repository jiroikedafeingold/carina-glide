#if os(iOS)
import UIKit

/// Old-map ornaments in the black, unmapped margins of the mosaic: "Here be dragons"
/// inscriptions, a little sea serpent, a compass rose and wave flourishes, all in faded ink.
/// They live in image-pixel coordinates inside the content layer, so they pan, zoom and rotate
/// with the image, and they show only near the fully zoomed-out view.
final class UnchartedLabels {
    /// Glyph height in image pixels; about 14 points on screen at the fully zoomed-out view.
    private let fontSize: CGFloat = 460
    /// Stroke width in image pixels; about 2 points on screen when fully zoomed out.
    private let lineWidth: CGFloat = 55
    /// Bitmap pixels per image pixel for text. The ornaments are only seen at roughly 0.03 to
    /// 0.08 screen points per image pixel, so a low backing scale keeps them sharp and small.
    private let backingScale: CGFloat = 0.25
    /// Zoom, in doublings past fully zoomed out, at which everything has faded away.
    private let fadeOutDoublings: CGFloat = 1.3
    private let ink = UIColor(red: 0.86, green: 0.78, blue: 0.60, alpha: 0.55)

    /// Fades with zoom.
    private let container = CALayer()
    /// Slowly breathes, like light catching old ink.
    private let inkLayer = CALayer()

    // Placements inside the largest pure-black margins, found by scanning the overview image:
    // top-left corner (about 3,000 x 4,600 px), bottom-left corner (about 3,000 x 4,500 px), and
    // the tall strip down the right edge (about 2,100 x 16,200 px).
    private let cornerTextCenter = CGPoint(x: 1_500, y: 2_000)
    private let serpentOrigin = CGPoint(x: 300, y: 3_700)
    private let compassCenter = CGPoint(x: 1_450, y: 26_300)
    private let stripTextCenter = CGPoint(x: 44_600, y: 14_200)

    func install(in contentLayer: CALayer) {
        container.addSublayer(inkLayer)
        contentLayer.addSublayer(container)

        addText("Here be\ndragons", center: cornerTextCenter, angle: -0.14)
        addText("Here be dragons", center: stripTextCenter, angle: .pi / 2)
        addStroke(serpentPath(origin: serpentOrigin))
        addCompassRose(center: compassCenter, radius: 950)
        // Wave flourishes above and below the vertical inscription.
        addStroke(wavePath(from: CGPoint(x: stripTextCenter.x - 420, y: stripTextCenter.y - 2_850),
                           width: 840, amplitude: 70, waves: 3))
        addStroke(wavePath(from: CGPoint(x: stripTextCenter.x - 420, y: stripTextCenter.y + 2_850),
                           width: 840, amplitude: 70, waves: 3))

        if !UIAccessibility.isReduceMotionEnabled {
            let breathe = CABasicAnimation(keyPath: "opacity")
            breathe.fromValue = 1.0
            breathe.toValue = 0.72
            breathe.duration = 4.5
            breathe.autoreverses = true
            breathe.repeatCount = .infinity
            breathe.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            breathe.isRemovedOnCompletion = false
            inkLayer.add(breathe, forKey: "breathe")
        }
    }

    /// Fully visible at the zoomed-out view, fading out as the view zooms in.
    func update(scale: CGFloat, minScale: CGFloat) {
        let doublings = log2(max(scale / minScale, 1))
        let opacity = Float(max(0, 1 - doublings / fadeOutDoublings))
        guard container.opacity != opacity else { return }
        container.opacity = opacity
        container.isHidden = opacity == 0
    }

    // MARK: - Building blocks

    private func addText(_ string: String, center: CGPoint, angle: CGFloat, size: CGFloat? = nil) {
        let fontSize = size ?? self.fontSize
        let font = UIFont(name: "Baskerville-SemiBoldItalic", size: fontSize)
            ?? UIFont.italicSystemFont(ofSize: fontSize)
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        let text = NSAttributedString(string: string, attributes: [
            .font: font,
            .foregroundColor: ink,
            .paragraphStyle: paragraph,
            .kern: fontSize * 0.04,
        ])
        let bounds = text.boundingRect(with: CGSize(width: CGFloat.greatestFiniteMagnitude,
                                                    height: .greatestFiniteMagnitude),
                                       options: [.usesLineFragmentOrigin], context: nil).integral
        let layer = CATextLayer()
        layer.string = text
        layer.alignmentMode = .center
        layer.isWrapped = false
        layer.contentsScale = backingScale
        layer.bounds = CGRect(origin: .zero, size: bounds.size)
        layer.position = center
        layer.setAffineTransform(CGAffineTransform(rotationAngle: angle))
        inkLayer.addSublayer(layer)
    }

    private func addStroke(_ path: UIBezierPath, fill: Bool = false, width: CGFloat? = nil) {
        let layer = CAShapeLayer()
        layer.path = path.cgPath
        layer.strokeColor = ink.cgColor
        layer.fillColor = fill ? ink.withAlphaComponent(0.22).cgColor : nil
        layer.lineWidth = width ?? lineWidth
        layer.lineCap = .round
        layer.lineJoin = .round
        inkLayer.addSublayer(layer)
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
    /// `origin` is the left end of the waterline; the drawing is about 2,400 x 900 image pixels.
    private func serpentPath(origin o: CGPoint) -> UIBezierPath {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: o.x + x, y: o.y + y) }
        let path = UIBezierPath()

        // Waterline under the whole creature, plus a shorter ripple below it.
        path.append(wavePath(from: p(0, 0), width: 2_400, amplitude: 45, waves: 8))
        path.append(wavePath(from: p(500, 170), width: 1_300, amplitude: 35, waves: 4))

        // Tail rising from the water and curling over.
        path.move(to: p(380, 0))
        path.addCurve(to: p(300, -420), controlPoint1: p(380, -180), controlPoint2: p(260, -300))
        path.addCurve(to: p(470, -390), controlPoint1: p(340, -520), controlPoint2: p(470, -500))
        path.addCurve(to: p(390, -300), controlPoint1: p(470, -320), controlPoint2: p(420, -290))

        // Three humps, each a little taller toward the head.
        for (centerX, radius) in [(CGFloat(780), CGFloat(170)), (1_190, 190), (1_620, 210)] {
            path.move(to: p(centerX - radius, 0))
            path.addArc(withCenter: p(centerX, 0), radius: radius, startAngle: .pi, endAngle: 0, clockwise: true)
        }

        // Neck and head with an open jaw.
        path.move(to: p(1_960, 0))
        path.addCurve(to: p(2_110, -640), controlPoint1: p(1_960, -260), controlPoint2: p(2_020, -520))
        path.addCurve(to: p(2_400, -600), controlPoint1: p(2_200, -720), controlPoint2: p(2_330, -680))
        path.move(to: p(2_110, -640))
        path.addCurve(to: p(2_360, -500), controlPoint1: p(2_190, -560), controlPoint2: p(2_290, -520))
        path.move(to: p(2_090, 0))
        path.addCurve(to: p(2_190, -520), controlPoint1: p(2_110, -230), controlPoint2: p(2_140, -420))

        // Crest spines along the back of the neck.
        for (base, tip) in [((1_975.0, -230.0), (1_870.0, -300.0)),
                            ((2_000.0, -390.0), (1_900.0, -480.0)),
                            ((2_050.0, -540.0), (1_980.0, -650.0))] {
            path.move(to: p(base.0, base.1))
            path.addLine(to: p(tip.0, tip.1))
        }

        // Eye.
        path.append(UIBezierPath(arcCenter: p(2_190, -620), radius: 22, startAngle: 0, endAngle: 2 * .pi, clockwise: true))
        return path
    }

    /// An eight-point compass rose with a ring and a small "N".
    private func addCompassRose(center c: CGPoint, radius r: CGFloat) {
        let star = UIBezierPath()
        for index in 0..<8 {
            let angle = CGFloat(index) * .pi / 4 - .pi / 2
            let length = index.isMultiple(of: 2) ? r : r * 0.55
            let halfWidth = r * (index.isMultiple(of: 2) ? 0.15 : 0.10)
            let tip = CGPoint(x: c.x + cos(angle) * length, y: c.y + sin(angle) * length)
            let left = CGPoint(x: c.x + cos(angle - .pi / 2) * halfWidth, y: c.y + sin(angle - .pi / 2) * halfWidth)
            let right = CGPoint(x: c.x + cos(angle + .pi / 2) * halfWidth, y: c.y + sin(angle + .pi / 2) * halfWidth)
            star.move(to: left)
            star.addLine(to: tip)
            star.addLine(to: right)
        }
        addStroke(star, fill: true, width: lineWidth * 0.8)
        addStroke(UIBezierPath(arcCenter: c, radius: r * 0.68, startAngle: 0, endAngle: 2 * .pi, clockwise: true),
                  width: lineWidth * 0.7)
        addStroke(UIBezierPath(arcCenter: c, radius: r * 0.08, startAngle: 0, endAngle: 2 * .pi, clockwise: true),
                  width: lineWidth * 0.7)
        addText("N", center: CGPoint(x: c.x, y: c.y - r - fontSize * 0.55), angle: 0, size: fontSize * 0.8)
    }
}
#endif
