#if os(iOS)
import UIKit

/// A haptic tick plus a subtle glow along the screen edge whenever navigation runs into an image
/// edge or a zoom limit. Fires once per arrival: pushing against a limit does not repeat.
final class LimitFeedback {
    enum Limit: Hashable {
        case left, right, top, bottom, zoomIn, zoomOut
    }

    private static let edges: Set<Limit> = [.left, .right, .top, .bottom]
    private let glowDepth: CGFloat = 56
    private let rearmInterval: CFTimeInterval = 0.35

    private let edgeHaptic = UIImpactFeedbackGenerator(style: .soft)
    private let zoomHaptic = UIImpactFeedbackGenerator(style: .light)
    private var glows: [Limit: CAGradientLayer] = [:]
    private var activeLimits: Set<Limit> = []
    private var lastFired: [Limit: CFTimeInterval] = [:]
    var hapticsEnabled = true
    var glowEnabled = true

    /// Adds the glow layers above whatever `hostLayer` already contains.
    func install(in hostLayer: CALayer) {
        for edge in Self.edges {
            let glow = CAGradientLayer()
            glow.colors = [UIColor.white.withAlphaComponent(0.28).cgColor,
                           UIColor.white.withAlphaComponent(0).cgColor]
            glow.opacity = 0
            switch edge {
            case .left:
                glow.startPoint = CGPoint(x: 0, y: 0.5)
                glow.endPoint = CGPoint(x: 1, y: 0.5)
            case .right:
                glow.startPoint = CGPoint(x: 1, y: 0.5)
                glow.endPoint = CGPoint(x: 0, y: 0.5)
            case .top:
                glow.startPoint = CGPoint(x: 0.5, y: 0)
                glow.endPoint = CGPoint(x: 0.5, y: 1)
            default:
                glow.startPoint = CGPoint(x: 0.5, y: 1)
                glow.endPoint = CGPoint(x: 0.5, y: 0)
            }
            hostLayer.addSublayer(glow)
            glows[edge] = glow
        }
    }

    func layout(in bounds: CGRect) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        glows[.left]?.frame = CGRect(x: 0, y: 0, width: glowDepth, height: bounds.height)
        glows[.right]?.frame = CGRect(x: bounds.width - glowDepth, y: 0, width: glowDepth, height: bounds.height)
        glows[.top]?.frame = CGRect(x: 0, y: 0, width: bounds.width, height: glowDepth)
        glows[.bottom]?.frame = CGRect(x: 0, y: bounds.height - glowDepth, width: bounds.width, height: glowDepth)
        CATransaction.commit()
    }

    /// Call once per frame with every limit currently being pushed against.
    func update(hits: Set<Limit>) {
        let now = CACurrentMediaTime()
        let arrivals = hits.subtracting(activeLimits).filter { now - (lastFired[$0] ?? 0) > rearmInterval }
        activeLimits = hits
        guard !arrivals.isEmpty else { return }
        for limit in arrivals {
            lastFired[limit] = now
        }

        let edges = arrivals.intersection(Self.edges)
        if !edges.isEmpty {
            if hapticsEnabled { edgeHaptic.impactOccurred(intensity: 0.8) }
            if glowEnabled { flash(edges, peak: 1) }
        }
        if arrivals.contains(.zoomIn) || arrivals.contains(.zoomOut) {
            if hapticsEnabled { zoomHaptic.impactOccurred(intensity: 0.6) }
            if glowEnabled { flash(Self.edges, peak: 0.55) }
        }
    }

    private func flash(_ edges: Set<Limit>, peak: Float) {
        let animation = CAKeyframeAnimation(keyPath: "opacity")
        animation.values = [0, peak, 0]
        animation.keyTimes = [0, 0.2, 1]
        animation.timingFunctions = [CAMediaTimingFunction(name: .easeOut), CAMediaTimingFunction(name: .easeIn)]
        animation.duration = 0.5
        for edge in edges {
            glows[edge]?.add(animation, forKey: "flash")
        }
    }
}
#endif
