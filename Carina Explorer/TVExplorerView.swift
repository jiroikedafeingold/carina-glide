#if os(tvOS)
import UIKit

/// The Apple TV explorer: the same tile pyramid as on iPhone, flown with the Siri Remote.
///
/// - Swipe up or down on the clickpad to zoom in or out, and left or right to scroll sideways.
///   With Momentum on, swipes coast to a stop.
/// - Click the up, down, left or right edge to glide that way; hold to keep gliding.
/// - Click the center or press Play/Pause to open the menu (`onMenu`).
/// - Back is left to the system, so it leaves the app as Apple TV apps must.
///
/// The transform maps image pixels to the view as `scale(point) + translation`.
final class TVExplorerView: UIView {
    private let pyramid: TilePyramid
    private let imageSize: CGSize
    private let contentView = UIView()
    private let unchartedLabels = UnchartedLabels()
    private lazy var nativeTiles = NativeTileOverlay(pyramid: pyramid)

    /// Live preferences, read every frame.
    var settings: AppSettings?
    /// Bookmarks, strolls and the current view, shared with the SwiftUI side.
    var controller: ExplorerController?
    /// Center click or Play/Pause.
    var onMenu: (() -> Void)?

    private var scale: CGFloat = 1
    private var translation: CGPoint = .zero
    /// Whole image height on screen.
    private var minScale: CGFloat = 1
    /// One image pixel per screen pixel: the sharpest view the data allows.
    private var maxScale: CGFloat { 1 / max(traitCollection.displayScale, 1) }
    private var lastLaidOutSize: CGSize = .zero
    private var pendingFly: SavedView?
    private var displayLink: CADisplayLink?
    private var lastTick: CFTimeInterval = 0

    // Swipes on the clickpad.
    private lazy var swipeGesture = UIPanGestureRecognizer(target: self, action: #selector(handleSwipe))
    private var lastSwipeTranslation: CGPoint = .zero
    /// Each swipe either zooms or scrolls, decided by its first movement, so the slight vertical
    /// drift of a sideways swipe doesn't zoom the view in and out.
    private enum SwipeAxis { case zoom, scroll }
    private var swipeAxis: SwipeAxis?
    /// Where the swipe started, and its recent positions, for momentum. The remote's own
    /// velocity at lift-off can point backward, which made the view bounce back.
    private var swipeStart: CGPoint = .zero
    private var swipeSamples: [(time: CFTimeInterval, position: CGPoint)] = []
    /// How far a swipe moves before its axis is decided, in points.
    private let axisLockDistance: CGFloat = 12
    /// Zoom, in doublings per point of vertical swipe, at the default zoom speed.
    private let zoomPerPoint: CGFloat = 1.0 / 1260
    /// Sideways scroll, in screen points per point of horizontal swipe.
    private let scrollPerPoint: CGFloat = 1.6 / 3
    private var zoomCoast: CGFloat = 0
    private var scrollCoast: CGFloat = 0
    private let coastTimeConstant = 0.4

    // Edge clicks: held directions glide the view, easing in and out.
    private var heldDirections = Set<UIPress.PressType>()
    private var glideVelocity: CGPoint = .zero

    // Animated flights (bookmarks, reset, stroll).
    private struct Flight {
        let start: CFTimeInterval
        let duration: CFTimeInterval
        let fromScale: CGFloat
        let toScale: CGFloat
        let fromCenter: CGPoint
        let toCenter: CGPoint
    }
    private var flight: Flight?

    // Stroll.
    private let strollTravel: CFTimeInterval = 6.4
    private let strollLinger: CFTimeInterval = 10
    private var strollNextAt: CFTimeInterval = 0
    private var strollIndex = 0

    init(pyramid: TilePyramid) {
        self.pyramid = pyramid
        imageSize = pyramid.imageSize
        super.init(frame: .zero)
        backgroundColor = .black
        setUpContent()
        setUpRemote()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override var canBecomeFocused: Bool { true }

    // MARK: - Setup

    private func setUpContent() {
        contentView.layer.anchorPoint = .zero
        contentView.bounds = CGRect(origin: .zero, size: imageSize)
        contentView.center = .zero
        contentView.isUserInteractionEnabled = false
        addSubview(contentView)

        // Low-resolution copy of the whole image underneath while tiles load.
        let overview = CALayer()
        overview.frame = CGRect(origin: .zero, size: imageSize)
        overview.contents = pyramid.overviewData.flatMap { UIImage(data: $0)?.cgImage }
        overview.contentsGravity = .resize
        contentView.layer.addSublayer(overview)

        contentView.addSubview(TiledImageView(pyramid: pyramid))
        nativeTiles.install(in: contentView.layer)
        unchartedLabels.install(contentLayer: contentView.layer, overlayLayer: layer,
                                displayScale: traitCollection.displayScale,
                                overview: pyramid.overviewData, imageSize: imageSize,
                                isCarina: pyramid.imageID == RomanImage.carina.id)
    }

    private func setUpRemote() {
        swipeGesture.allowedTouchTypes = [NSNumber(value: UITouch.TouchType.indirect.rawValue)]
        addGestureRecognizer(swipeGesture)

        for type in [UIPress.PressType.select, .playPause] {
            let press = UITapGestureRecognizer(target: self, action: #selector(handleMenuPress))
            press.allowedPressTypes = [NSNumber(value: type.rawValue)]
            addGestureRecognizer(press)
        }
        for type in [UIPress.PressType.upArrow, .downArrow, .leftArrow, .rightArrow] {
            let hold = UILongPressGestureRecognizer(target: self, action: #selector(handleArrow))
            hold.allowedPressTypes = [NSNumber(value: type.rawValue)]
            hold.minimumPressDuration = 0
            addGestureRecognizer(hold)
        }
    }

    // MARK: - Lifecycle

    override func didMoveToWindow() {
        super.didMoveToWindow()
        displayLink?.invalidate()
        displayLink = nil
        guard window != nil else { return }
        let link = CADisplayLink(target: self, selector: #selector(tick))
        link.add(to: .main, forMode: .common)
        displayLink = link
        lastTick = 0
        unchartedLabels.setDisplayScale(traitCollection.displayScale)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.size != lastLaidOutSize, bounds.width > 0, bounds.height > 0 else { return }
        let firstLayout = lastLaidOutSize == .zero
        let center = firstLayout ? CGPoint(x: imageSize.width / 2, y: imageSize.height / 2) : imagePoint(at: viewCenter)
        lastLaidOutSize = bounds.size
        minScale = bounds.height / imageSize.height
        scale = firstLayout ? minScale : min(max(scale, minScale), maxScale)
        translation = viewCenter - center * scale
        apply()
        if let pending = pendingFly {
            pendingFly = nil
            fly(to: pending)
        }
    }

    // MARK: - Remote

    private var inputSuspended: Bool { controller?.tiltSuspended ?? false }

    @objc private func handleMenuPress() {
        controller?.stroll = nil
        onMenu?()
    }

    @objc private func handleSwipe(_ gesture: UIPanGestureRecognizer) {
        guard !inputSuspended else { return }
        let total = gesture.translation(in: self)
        switch gesture.state {
        case .began:
            interrupt()
            lastSwipeTranslation = total
            swipeAxis = nil
            swipeStart = total
            swipeSamples = [(CACurrentMediaTime(), total)]
        case .changed:
            let now = CACurrentMediaTime()
            swipeSamples.append((now, total))
            swipeSamples.removeAll { now - $0.time > 0.12 }
            let delta = CGPoint(x: total.x - lastSwipeTranslation.x, y: total.y - lastSwipeTranslation.y)
            if swipeAxis == nil {
                guard hypot(delta.x, delta.y) >= axisLockDistance else { return }
                swipeAxis = abs(delta.x) > abs(delta.y) ? .scroll : .zoom
            }
            lastSwipeTranslation = total
            // Swipe up zooms in; swipe right moves on toward the right of the image.
            if swipeAxis == .zoom {
                zoom(by: pow(2, -delta.y * zoomPerPoint * zoomSpeed))
            } else {
                translation.x -= delta.x * scrollPerPoint
            }
            apply()
        case .ended:
            guard settings?.momentumEnabled ?? true, let axis = swipeAxis,
                  let first = swipeSamples.first, let last = swipeSamples.last,
                  last.time - first.time > 0.02 else { break }
            // Coast only with the swipe's recent movement, and only the way the swipe went.
            let velocity = (last.position - first.position) / CGFloat(last.time - first.time)
            let overall = total - swipeStart
            if axis == .zoom, velocity.y * overall.y > 0 {
                zoomCoast = -velocity.y * zoomPerPoint * zoomSpeed * 0.5
            } else if axis == .scroll, velocity.x * overall.x > 0 {
                // Same sign as the swipe's own `translation.x -= delta.x * scrollPerPoint`.
                scrollCoast = velocity.x * scrollPerPoint * 0.5
            }
        default:
            break
        }
    }

    @objc private func handleArrow(_ gesture: UILongPressGestureRecognizer) {
        guard let type = gesture.allowedPressTypes.first.flatMap({ UIPress.PressType(rawValue: $0.intValue) }) else { return }
        switch gesture.state {
        case .began:
            guard !inputSuspended else { return }
            interrupt()
            heldDirections.insert(type)
        case .ended, .cancelled, .failed:
            heldDirections.remove(type)
        default:
            break
        }
    }

    /// Any input stops a stroll and a flight in progress.
    private func interrupt() {
        controller?.stroll = nil
        flight = nil
        zoomCoast = 0
        scrollCoast = 0
    }

    private var zoomSpeed: CGFloat { CGFloat(settings?.zoomSpeed ?? 0.9) / 0.9 }

    // MARK: - Per-frame updates

    @objc private func tick(_ link: CADisplayLink) {
        let now = link.timestamp
        let deltaTime = lastTick == 0 ? 1.0 / 60 : min(now - lastTick, 0.1)
        lastTick = now
        guard lastLaidOutSize != .zero else { return }
        var changed = false

        if let flight {
            let progress = min((now - flight.start) / flight.duration, 1)
            let eased = CGFloat(progress < 0.5 ? 2 * progress * progress : 1 - pow(-2 * progress + 2, 2) / 2)
            // Interpolate zoom in log space so the flight feels even.
            scale = flight.fromScale * pow(flight.toScale / flight.fromScale, eased)
            let center = flight.fromCenter + (flight.toCenter - flight.fromCenter) * eased
            translation = viewCenter - center * scale
            changed = true
            if progress >= 1 { self.flight = nil }
        }

        if let route = controller?.stroll {
            advanceStroll(route: route, now: now)
        }

        // Glide toward the held edges, easing in and out.
        var direction = CGPoint.zero
        if !inputSuspended {
            if heldDirections.contains(.leftArrow) { direction.x -= 1 }
            if heldDirections.contains(.rightArrow) { direction.x += 1 }
            if heldDirections.contains(.upArrow) { direction.y -= 1 }
            if heldDirections.contains(.downArrow) { direction.y += 1 }
        }
        let speed = bounds.width * CGFloat(settings?.glideSpeed ?? 0.5)
        let target = direction * speed
        let blend = CGFloat(min(1, deltaTime / 0.25))
        glideVelocity = glideVelocity + (target - glideVelocity) * blend
        if abs(glideVelocity.x) > 0.5 || abs(glideVelocity.y) > 0.5 {
            translation = translation - glideVelocity * CGFloat(deltaTime)
            changed = true
        } else {
            glideVelocity = .zero
        }

        // Swipe momentum.
        let decay = CGFloat(exp(-deltaTime / coastTimeConstant))
        if abs(zoomCoast) > 0.01 {
            zoom(by: pow(2, zoomCoast * CGFloat(deltaTime)))
            zoomCoast *= decay
            changed = true
        } else {
            zoomCoast = 0
        }
        if abs(scrollCoast) > 1 {
            translation.x -= scrollCoast * CGFloat(deltaTime)
            scrollCoast *= decay
            changed = true
        } else {
            scrollCoast = 0
        }

        if changed {
            apply()
        } else {
            updateOverlays()
        }
    }

    // MARK: - Bookmarks, reset and stroll

    func currentSavedView() -> SavedView? {
        guard lastLaidOutSize != .zero else { return nil }
        let center = imagePoint(at: viewCenter)
        return SavedView(name: "", imageID: pyramid.imageID,
                         x: min(max(Double(center.x / imageSize.width), 0), 1),
                         y: min(max(Double(center.y / imageSize.height), 0), 1),
                         zoom: max(0, Double(log2(scale / minScale))),
                         rotation: 0)
    }

    func fly(to view: SavedView, duration: CFTimeInterval = 1.6) {
        guard lastLaidOutSize != .zero else {
            pendingFly = view
            return
        }
        let target = CGPoint(x: view.x * imageSize.width, y: view.y * imageSize.height)
        let endScale = min(max(minScale * pow(2, CGFloat(view.zoom)), minScale), maxScale)
        startFlight(to: target, scale: endScale, duration: duration)
    }

    func resetView() {
        startFlight(to: CGPoint(x: imageSize.width / 2, y: imageSize.height / 2), scale: minScale, duration: 0.7)
    }

    private func startFlight(to target: CGPoint, scale endScale: CGFloat, duration: CFTimeInterval) {
        // Aim for where the constrained view will settle, so the flight doesn't jump at the end.
        let settled = constrainedTranslation(viewCenter - target * endScale, scale: endScale)
        let endCenter = (viewCenter - settled) / endScale
        zoomCoast = 0
        scrollCoast = 0
        flight = Flight(start: CACurrentMediaTime(), duration: duration, fromScale: scale, toScale: endScale,
                        fromCenter: imagePoint(at: viewCenter), toCenter: endCenter)
    }

    private func advanceStroll(route: StrollRoute, now: CFTimeInterval) {
        guard flight == nil, now >= strollNextAt else { return }
        let stop: SavedView
        switch route {
        case .bookmarks:
            let stops = controller?.strollStops ?? []
            guard !stops.isEmpty else { controller?.stroll = nil; return }
            stop = stops[strollIndex % stops.count]
            strollIndex += 1
        case .surprise:
            stop = randomStrollStop()
        }
        fly(to: stop, duration: strollTravel)
        strollNextAt = now + strollTravel + strollLinger
    }

    /// A random spot where the image fills the screen: no blank survey edge and nothing past the
    /// image's edges, checked at the center, the corners and the middle of each side.
    private func randomStrollStop() -> SavedView {
        for _ in 0..<60 {
            let zoom = Double.random(in: 1.2...4.6)
            let x = Double.random(in: 0.06...0.94)
            let y = Double.random(in: 0.08...0.92)
            let center = CGPoint(x: x * imageSize.width, y: y * imageSize.height)
            let visibleScale = minScale * pow(2, CGFloat(zoom))
            let half = CGSize(width: bounds.width / (2 * visibleScale) * 0.97,
                              height: bounds.height / (2 * visibleScale) * 0.97)
            let probes = [center,
                          CGPoint(x: center.x - half.width, y: center.y - half.height),
                          CGPoint(x: center.x + half.width, y: center.y - half.height),
                          CGPoint(x: center.x - half.width, y: center.y + half.height),
                          CGPoint(x: center.x + half.width, y: center.y + half.height),
                          CGPoint(x: center.x, y: center.y - half.height),
                          CGPoint(x: center.x, y: center.y + half.height),
                          CGPoint(x: center.x - half.width, y: center.y),
                          CGPoint(x: center.x + half.width, y: center.y)]
            if probes.allSatisfy({ !unchartedLabels.isBlank($0) }) {
                return SavedView(name: "", imageID: pyramid.imageID, x: x, y: y, zoom: zoom, rotation: 0)
            }
        }
        return SavedView(name: "", imageID: pyramid.imageID, x: 0.5, y: 0.5, zoom: 1.5, rotation: 0)
    }

    // MARK: - Transform

    private var viewCenter: CGPoint { CGPoint(x: bounds.midX, y: bounds.midY) }

    private func imagePoint(at viewPoint: CGPoint) -> CGPoint {
        (viewPoint - translation) / scale
    }

    private func zoom(by factor: CGFloat, about anchor: CGPoint? = nil) {
        let anchor = anchor ?? viewCenter
        let newScale = min(max(scale * factor, minScale), maxScale)
        let anchorInImage = imagePoint(at: anchor)
        scale = newScale
        translation = anchor - anchorInImage * scale
    }

    /// With room past the edges, keeps the center of the screen on the image. That leaves up to
    /// half a screen of blank space past each edge, so edges and corners are easy to reach and
    /// zoom into. Otherwise keeps the image covering the view on axes where it is larger, and
    /// centered where smaller.
    private func constrainedTranslation(_ candidate: CGPoint, scale: CGFloat) -> CGPoint {
        let width = imageSize.width * scale
        let height = imageSize.height * scale
        if settings?.roomPastEdges ?? true {
            let center = viewCenter
            return CGPoint(x: min(center.x, max(center.x - width, candidate.x)),
                           y: min(center.y, max(center.y - height, candidate.y)))
        }
        let x = width <= bounds.width ? (bounds.width - width) / 2 : min(0, max(bounds.width - width, candidate.x))
        let y = height <= bounds.height ? (bounds.height - height) / 2 : min(0, max(bounds.height - height, candidate.y))
        return CGPoint(x: x, y: y)
    }

    private func apply() {
        translation = constrainedTranslation(translation, scale: scale)
        // At full zoom, snap to whole screen pixels so the GPU doesn't blend neighboring pixels.
        let displayScale = traitCollection.displayScale
        var shown = translation
        if abs(scale * displayScale - 1) < 0.001 {
            shown = CGPoint(x: (shown.x * displayScale).rounded() / displayScale,
                            y: (shown.y * displayScale).rounded() / displayScale)
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        contentView.layer.setAffineTransform(CGAffineTransform(scaleX: scale, y: scale)
            .concatenating(CGAffineTransform(translationX: shown.x, y: shown.y)))
        updateOverlays()
        CATransaction.commit()
    }

    private func updateOverlays() {
        let imageToView = CGAffineTransform(scaleX: scale, y: scale)
            .concatenating(CGAffineTransform(translationX: translation.x, y: translation.y))
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        unchartedLabels.update(scale: scale, minScale: minScale, imageToView: imageToView,
                               rotation: 0, viewBounds: bounds)
        let displayScale = traitCollection.displayScale
        nativeTiles.update(screenPixelsPerImagePixel: scale * displayScale, displayScale: displayScale,
                           visibleImageRect: bounds.applying(imageToView.inverted()))
        CATransaction.commit()
    }
}

private func + (lhs: CGPoint, rhs: CGPoint) -> CGPoint { CGPoint(x: lhs.x + rhs.x, y: lhs.y + rhs.y) }
private func - (lhs: CGPoint, rhs: CGPoint) -> CGPoint { CGPoint(x: lhs.x - rhs.x, y: lhs.y - rhs.y) }
private func * (lhs: CGPoint, rhs: CGFloat) -> CGPoint { CGPoint(x: lhs.x * rhs, y: lhs.y * rhs) }
private func / (lhs: CGPoint, rhs: CGFloat) -> CGPoint { CGPoint(x: lhs.x / rhs, y: lhs.y / rhs) }
#endif
