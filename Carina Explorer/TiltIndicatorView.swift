#if os(iOS)
import UIKit

/// Faint bubble-level readout of the device tilt relative to neutral. The bubble moves up when
/// diving, down when climbing, and sideways when gliding. It fades out while the tilt is neutral.
final class TiltIndicatorView: UIView {
    private let radius: CGFloat = 22
    /// Matches the tilt dead zone (4.5 of 15 degrees), so the dot inside the small ring means "still".
    private let deadZoneFraction: CGFloat = 0.3
    private let ring = CAShapeLayer()
    private let deadZoneRing = CAShapeLayer()
    private let bubble = CALayer()
    private var visibleUntil: CFTimeInterval = 0

    init() {
        let edge = radius * 2 + 8
        super.init(frame: CGRect(x: 0, y: 0, width: edge, height: edge))
        isUserInteractionEnabled = false
        alpha = 0

        let center = CGPoint(x: edge / 2, y: edge / 2)
        for (shape, shapeRadius, opacity) in [(ring, radius, 0.35), (deadZoneRing, radius * deadZoneFraction, 0.25)] {
            shape.path = UIBezierPath(arcCenter: center, radius: shapeRadius,
                                      startAngle: 0, endAngle: 2 * .pi, clockwise: true).cgPath
            shape.fillColor = nil
            shape.strokeColor = UIColor.white.withAlphaComponent(opacity).cgColor
            shape.lineWidth = 1
            layer.addSublayer(shape)
        }
        bubble.bounds = CGRect(x: 0, y: 0, width: 8, height: 8)
        bubble.cornerRadius = 4
        bubble.backgroundColor = UIColor.white.withAlphaComponent(0.85).cgColor
        bubble.position = center
        layer.addSublayer(bubble)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    /// Call once per frame with the signed tilt fractions from `TiltInput`.
    func update(pitchFraction: Double, rollFraction: Double, deltaTime: Double) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        bubble.position = CGPoint(x: bounds.midX + CGFloat(rollFraction) * radius,
                                  y: bounds.midY - CGFloat(pitchFraction) * radius)
        CATransaction.commit()

        let now = CACurrentMediaTime()
        if hypot(pitchFraction, rollFraction) > deadZoneFraction {
            visibleUntil = now + 1.0
        }
        let target: CGFloat = now < visibleUntil ? 1 : 0
        alpha += (target - alpha) * CGFloat(1 - exp(-deltaTime / 0.3))
    }

    /// Shows the indicator briefly, for example after neutral is reset.
    func show() {
        visibleUntil = CACurrentMediaTime() + 1.0
    }
}
#endif
