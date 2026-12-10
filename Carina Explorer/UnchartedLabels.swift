#if os(iOS)
import UIKit

/// Old-map style "Here they be dragons" inscriptions placed in the black, unmapped margins of the
/// mosaic. They live in image-pixel coordinates inside the content layer, so they pan, zoom and
/// rotate with the image, and they show only near the fully zoomed-out view.
final class UnchartedLabels {
    private struct Inscription {
        /// Center of the text in image pixels.
        let center: CGPoint
        let angle: CGFloat
        let lines: String
    }

    /// Spots inside the largest pure-black margins, found by scanning the overview image:
    /// the top-left corner (about 3,000 x 4,600 px) and the tall strip down the right edge
    /// (about 2,100 x 16,200 px).
    private let inscriptions = [
        Inscription(center: CGPoint(x: 1_500, y: 2_200), angle: -0.14, lines: "Here they\nbe dragons"),
        Inscription(center: CGPoint(x: 44_600, y: 14_200), angle: .pi / 2, lines: "Here they be dragons"),
    ]
    /// Glyph height in image pixels; about 14 points on screen at the fully zoomed-out view.
    private let fontSize: CGFloat = 460
    /// Bitmap pixels per image pixel. The labels are only seen at roughly 0.03 to 0.08 screen
    /// points per image pixel, so a low backing scale keeps them sharp without large bitmaps.
    private let backingScale: CGFloat = 0.25
    /// Zoom, in doublings past fully zoomed out, at which the labels have faded away.
    private let fadeOutDoublings: CGFloat = 1.3

    private var layers: [CATextLayer] = []

    func install(in contentLayer: CALayer) {
        let font = UIFont(name: "Baskerville-SemiBoldItalic", size: fontSize)
            ?? UIFont.italicSystemFont(ofSize: fontSize)
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            // Faded parchment ink.
            .foregroundColor: UIColor(red: 0.86, green: 0.78, blue: 0.60, alpha: 0.55),
            .paragraphStyle: paragraph,
            .kern: fontSize * 0.04,
        ]
        for inscription in inscriptions {
            let text = NSAttributedString(string: inscription.lines, attributes: attributes)
            let size = text.boundingRect(with: CGSize(width: CGFloat.greatestFiniteMagnitude,
                                                      height: .greatestFiniteMagnitude),
                                         options: [.usesLineFragmentOrigin], context: nil).integral.size
            let layer = CATextLayer()
            layer.string = text
            layer.alignmentMode = .center
            layer.isWrapped = false
            layer.contentsScale = backingScale
            layer.bounds = CGRect(origin: .zero, size: size)
            layer.position = inscription.center
            layer.setAffineTransform(CGAffineTransform(rotationAngle: inscription.angle))
            layer.opacity = 1
            contentLayer.addSublayer(layer)
            layers.append(layer)
        }
    }

    /// Fully visible at the zoomed-out view, fading out as the view zooms in.
    func update(scale: CGFloat, minScale: CGFloat) {
        let doublings = log2(max(scale / minScale, 1))
        let opacity = Float(max(0, 1 - doublings / fadeOutDoublings))
        guard layers.first?.opacity != opacity else { return }
        for layer in layers {
            layer.opacity = opacity
            layer.isHidden = opacity == 0
        }
    }
}
#endif
