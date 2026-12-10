#if os(iOS)
import UIKit

/// A soft, warm glow along the screen edge that tilt treats as nearest the person, shown briefly
/// at launch, when the edge changes, and when tilt is re-leveled. It fades along the edge toward
/// both ends so it reads as a gentle marker rather than a bar.
final class NearEdgeHighlight {
    private let depth: CGFloat = 46
    /// Fraction of the edge's length the glow spans, centered.
    private let spanFraction: CGFloat = 0.7
    private let glow = CAGradientLayer()
    private let lengthwiseFade = CAGradientLayer()
    private var bounds: CGRect = .zero
    private var edge: ScreenEdge = .bottom

    func install(in hostLayer: CALayer) {
        glow.colors = [UIColor(red: 1, green: 0.9, blue: 0.72, alpha: 0.42).cgColor,
                       UIColor(red: 1, green: 0.9, blue: 0.72, alpha: 0).cgColor]
        glow.opacity = 0
        lengthwiseFade.colors = [UIColor.clear.cgColor, UIColor.white.cgColor,
                                 UIColor.white.cgColor, UIColor.clear.cgColor]
        lengthwiseFade.locations = [0, 0.3, 0.7, 1]
        glow.mask = lengthwiseFade
        hostLayer.addSublayer(glow)
    }

    func layout(in bounds: CGRect) {
        self.bounds = bounds
        place()
    }

    func show(edge: ScreenEdge) {
        self.edge = edge
        place()
        let pulse = CAKeyframeAnimation(keyPath: "opacity")
        pulse.values = [0, 1, 1, 0]
        pulse.keyTimes = [0, 0.15, 0.65, 1]
        pulse.duration = 3.2
        pulse.timingFunctions = [CAMediaTimingFunction(name: .easeOut),
                                 CAMediaTimingFunction(name: .linear),
                                 CAMediaTimingFunction(name: .easeIn)]
        glow.add(pulse, forKey: "pulse")
    }

    private func place() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let horizontal = edge == .bottom || edge == .top
        let length = (horizontal ? bounds.width : bounds.height) * spanFraction
        switch edge {
        case .bottom:
            glow.frame = CGRect(x: bounds.midX - length / 2, y: bounds.maxY - depth, width: length, height: depth)
            glow.startPoint = CGPoint(x: 0.5, y: 1)
            glow.endPoint = CGPoint(x: 0.5, y: 0)
        case .top:
            glow.frame = CGRect(x: bounds.midX - length / 2, y: bounds.minY, width: length, height: depth)
            glow.startPoint = CGPoint(x: 0.5, y: 0)
            glow.endPoint = CGPoint(x: 0.5, y: 1)
        case .left:
            glow.frame = CGRect(x: bounds.minX, y: bounds.midY - length / 2, width: depth, height: length)
            glow.startPoint = CGPoint(x: 0, y: 0.5)
            glow.endPoint = CGPoint(x: 1, y: 0.5)
        case .right:
            glow.frame = CGRect(x: bounds.maxX - depth, y: bounds.midY - length / 2, width: depth, height: length)
            glow.startPoint = CGPoint(x: 1, y: 0.5)
            glow.endPoint = CGPoint(x: 0, y: 0.5)
        }
        lengthwiseFade.frame = glow.bounds
        lengthwiseFade.startPoint = horizontal ? CGPoint(x: 0, y: 0.5) : CGPoint(x: 0.5, y: 0)
        lengthwiseFade.endPoint = horizontal ? CGPoint(x: 1, y: 0.5) : CGPoint(x: 0.5, y: 1)
        CATransaction.commit()
    }
}
#endif
