#if os(iOS)
import UIKit

/// Pannable, zoomable, rotatable view of the tile pyramid, flown like a camera over the image.
///
/// Touch: drag with momentum, pinch to zoom, two-finger rotate, tap to zoom in a step,
/// two-finger tap to recalibrate the tilt neutral. A finger resting still reports
/// `onRestingHold` so the host can offer the settings button there.
/// Tilt (see `TiltNavigator`): forward dives in, back climbs out, side tilt glides sideways.
/// A resting finger aims the dive at the point under it; otherwise the dive leads in the
/// direction of travel so banking while diving swoops into a feature.
///
/// The transform state maps a point in image pixels to the view as
/// `rotate(scale(point)) + translation`, with the content layer anchored at its top-left corner.
final class ImageExplorerView: UIView, UIGestureRecognizerDelegate {
    private let pyramid: TilePyramid
    private let imageSize: CGSize
    private let contentView = UIView()
    private let indicator = TiltIndicatorView()
    private let feedback = LimitFeedback()
    private let unchartedLabels = UnchartedLabels()
    private lazy var nativeTiles = NativeTileOverlay(pyramid: pyramid)
    private let tilt = TiltNavigator()
    /// Limits pushed against since the last frame, reported to `feedback` each tick.
    private var limitHits: Set<LimitFeedback.Limit> = []
    private var displayLink: CADisplayLink?

    /// Live preferences; read every frame.
    var settings: AppSettings?
    /// Called once per touch when a single finger rests still and nothing else is happening.
    var onRestingHold: ((CGPoint) -> Void)?
    /// Called when the user starts any other interaction, so transient UI can get out of the way.
    var onInteraction: (() -> Void)?
    /// Bookmarks, sharing and stroll requests from the SwiftUI side.
    var controller: ExplorerController?

    private var scale: CGFloat = 1
    private var rotation: CGFloat = 0
    private var translation: CGPoint = .zero
    /// Fit the full image height into the view.
    private var minScale: CGFloat = 1
    /// Full zoom shows one image pixel per screen pixel: the sharpest view the data allows.
    /// Zooming further would only enlarge and soften pixels. Follows the current display, so it
    /// stays right when the window moves between displays of different scales.
    private var maxScale: CGFloat { 1 / max(traitCollection.displayScale, 1) }
    private let tapZoomFactor: CGFloat = 1.75
    private let tapZoomDuration: CFTimeInterval = 0.45
    private var lastLaidOutSize: CGSize = .zero

    /// How quickly glide speed follows the tilt, in seconds.
    private let glideEasing = 0.25
    /// Distance from an image edge, as a fraction of the view width, over which gliding slows.
    private let edgeMarginFraction: CGFloat = 0.3
    /// How far ahead of center a dive anchors at full glide speed, as a fraction of the view width.
    private let swoopLookAheadFraction: CGFloat = 0.3
    private let resetDuration: CFTimeInterval = 0.7
    /// A single finger held this long without moving (and without tilt zooming) is a resting hold.
    private let restingHoldDelay: CFTimeInterval = 0.6
    private let restingHoldSlop: CGFloat = 10

    private var panVelocity: CGPoint = .zero

    // Momentum: after a pinch or twist ends, zoom and rotation keep going briefly and fade out.
    /// Seconds for coasting zoom/rotation to fall to about a third of its release speed.
    private let coastTimeConstant = 0.4
    /// Coasting starts at this fraction of the release speed, so it stays a gentle drift.
    private let coastStrength: CGFloat = 0.55
    /// Release speed, in doublings per second, measured over the last moments of a pinch.
    private var pinchRate: CGFloat = 0
    private var lastPinchTime: CFTimeInterval = 0
    private var zoomCoast: (rate: CGFloat, anchor: CGPoint)?
    private var rotationCoast: (rate: CGFloat, anchor: CGPoint)?
    /// Tilt zoom after easing; with momentum on it eases out more slowly than it eases in.
    private var easedTiltZoom = 0.0

    private var momentumEnabled: Bool { settings?.momentumEnabled ?? true }
    private var roomPastEdges: Bool { settings?.roomPastEdges ?? true }
    /// Current sideways glide speed in points per second; positive flies toward screen-right.
    private var glideVelocity: CGFloat = 0
    private var fingerLocation: CGPoint?
    private var fingerDownTime: CFTimeInterval = 0
    private var fingerDownLocation: CGPoint = .zero
    private var restingHoldFired = false
    private var lastTiltMode: TiltMode?
    private let nearEdgeHighlight = NearEdgeHighlight()
    private var lastNearEdge: ScreenEdge?

    // Stroll: glide to a stop, linger, then move on.
    private let strollTravel: CFTimeInterval = 6.4
    private let strollLinger: CFTimeInterval = 10
    private var strollNextAt: CFTimeInterval = 0
    private var strollIndex = 0
    private var wasStrolling = false
    /// A view requested before the first layout (for example from a shared link at launch).
    private var pendingFly: SavedView?
    /// True when the current touch began by stopping a stroll; that touch only stops it.
    private var touchStoppedStroll = false
    /// Seconds motion has been running; the near edge is detected once the reading settles.
    private var motionRunningFor = 0.0
    private var nearEdgeDetected = false
    /// A touch held longer than this is an aim, not a tap.
    private let maxTapDuration: CFTimeInterval = 0.35
    private var zoomAnimation: ZoomAnimation?
    private var zoomWasPinned = false
    private var glideWasPinned = false

    private lazy var panGesture = UIPanGestureRecognizer(target: self, action: #selector(handlePan))
    private lazy var pinchGesture = UIPinchGestureRecognizer(target: self, action: #selector(handlePinch))
    private lazy var rotationGesture = UIRotationGestureRecognizer(target: self, action: #selector(handleRotation))
    private lazy var tapGesture = UITapGestureRecognizer(target: self, action: #selector(handleTap))
    private lazy var twoFingerTapGesture = UITapGestureRecognizer(target: self, action: #selector(handleTwoFingerTap))
    private lazy var fingerGesture = UILongPressGestureRecognizer(target: self, action: #selector(handleFinger))

    /// Animates the image point at the view center, the scale and the rotation together.
    private struct ZoomAnimation {
        let startTime: CFTimeInterval
        let duration: CFTimeInterval
        let startScale: CGFloat
        let endScale: CGFloat
        let startCenter: CGPoint
        let endCenter: CGPoint
        let startRotation: CGFloat
        let endRotation: CGFloat
    }

    init(pyramid: TilePyramid) {
        self.pyramid = pyramid
        imageSize = pyramid.imageSize
        super.init(frame: .zero)
        backgroundColor = .black
        isMultipleTouchEnabled = true
        setUpContent()
        setUpGestures()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    // MARK: - Setup

    private func setUpContent() {
        contentView.layer.anchorPoint = .zero
        contentView.bounds = CGRect(origin: .zero, size: imageSize)
        contentView.center = .zero
        contentView.isUserInteractionEnabled = false
        addSubview(contentView)

        // Low-resolution copy of the whole image shown underneath while tiles load.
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
        feedback.install(in: layer)
        nearEdgeHighlight.install(in: layer)
        addSubview(indicator)
    }

    private func setUpGestures() {
        twoFingerTapGesture.numberOfTouchesRequired = 2
        // Tracks a finger from touch-down, whether or not it moves, so a resting finger can aim.
        fingerGesture.minimumPressDuration = 0
        fingerGesture.allowableMovement = .greatestFiniteMagnitude
        for gesture in [panGesture, pinchGesture, rotationGesture, tapGesture, twoFingerTapGesture, fingerGesture] {
            gesture.delegate = self
            addGestureRecognizer(gesture)
        }
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        true
    }

    // MARK: - Lifecycle

    override func didMoveToWindow() {
        super.didMoveToWindow()
        displayLink?.invalidate()
        displayLink = nil
        if window != nil {
            unchartedLabels.setDisplayScale(traitCollection.displayScale)
            let link = CADisplayLink(target: self, selector: #selector(tick))
            link.add(to: .main, forMode: .common)
            displayLink = link
        } else {
            tilt.stop()
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0, bounds.height > 0 else { return }
        layOutIndicator()
        feedback.layout(in: bounds)
        nearEdgeHighlight.layout(in: bounds)
        let fitHeightScale = bounds.height / imageSize.height
        // Someone fully zoomed out stays fully zoomed out when the window or display changes size.
        let wasFullyZoomedOut = scale <= minScale * 1.001

        if lastLaidOutSize == .zero {
            scale = fitHeightScale
            rotation = 0
            let imageCenter = CGPoint(x: imageSize.width / 2, y: imageSize.height / 2)
            translation = viewCenter - imageCenter.applying(contentMatrix(scale: scale, rotation: rotation))
        } else if bounds.size != lastLaidOutSize {
            // Keep the image point that was under the old center under the new center.
            let oldCenter = CGPoint(x: lastLaidOutSize.width / 2, y: lastLaidOutSize.height / 2)
            let imagePoint = imagePoint(at: oldCenter)
            scale = wasFullyZoomedOut ? fitHeightScale : max(scale, fitHeightScale)
            translation = viewCenter - imagePoint.applying(contentMatrix(scale: scale, rotation: rotation))
        }
        minScale = fitHeightScale
        lastLaidOutSize = bounds.size
        constrainAndApply()
        // Re-fitting after a size change is housekeeping, not the user hitting an edge.
        limitHits.removeAll()
        if let pending = pendingFly {
            pendingFly = nil
            fly(to: pending)
        }
    }

    override func safeAreaInsetsDidChange() {
        super.safeAreaInsetsDidChange()
        setNeedsLayout()
    }

    private var nearEdge: ScreenEdge {
        settings?.nearEdge ?? .bottom
    }

    /// Places the tilt indicator just inside the near edge, turned so its "up" points away
    /// from the person.
    private func layOutIndicator() {
        let safe = bounds.inset(by: safeAreaInsets)
        let inset: CGFloat = 36
        switch nearEdge {
        case .bottom:
            indicator.center = CGPoint(x: clearCenterX(), y: safe.maxY - inset)
            indicator.transform = .identity
        case .top:
            indicator.center = CGPoint(x: safe.midX, y: safe.minY + inset)
            indicator.transform = CGAffineTransform(rotationAngle: .pi)
        case .left:
            indicator.center = CGPoint(x: safe.minX + inset, y: safe.midY)
            indicator.transform = CGAffineTransform(rotationAngle: .pi / 2)
        case .right:
            indicator.center = CGPoint(x: safe.maxX - inset, y: safe.midY)
            indicator.transform = CGAffineTransform(rotationAngle: -.pi / 2)
        }
    }

    /// Horizontal center of the safe area, moved to the middle of the wider side when an active
    /// fold (iPhone Duo's hinge) would otherwise run through it.
    private func clearCenterX() -> CGFloat {
        let safe = bounds.inset(by: safeAreaInsets)
        guard let fold = reservedRegions(kind: .division, options: [])
            .first(where: { $0.isActive && $0.frame.height > $0.frame.width && $0.frame.intersects(safe) })?.frame
        else { return safe.midX }
        let leftWidth = fold.minX - safe.minX
        let rightWidth = safe.maxX - fold.maxX
        return leftWidth > rightWidth ? safe.minX + leftWidth / 2 : fold.maxX + rightWidth / 2
    }

    // MARK: - Gestures

    @objc private func handlePan(_ gesture: UIPanGestureRecognizer) {
        switch gesture.state {
        case .began:
            panVelocity = .zero
            zoomAnimation = nil
            zoomCoast = nil
            rotationCoast = nil
            userInteracted()
        case .changed:
            translation = translation + gesture.translation(in: self)
            gesture.setTranslation(.zero, in: self)
            constrainAndApply()
        case .ended:
            panVelocity = gesture.velocity(in: self)
        default:
            break
        }
    }

    @objc private func handlePinch(_ gesture: UIPinchGestureRecognizer) {
        let now = CACurrentMediaTime()
        switch gesture.state {
        case .began:
            userInteracted()
            zoomCoast = nil
            pinchRate = 0
            lastPinchTime = now
        case .changed:
            let deltaTime = now - lastPinchTime
            if deltaTime > 0, gesture.scale > 0 {
                // Smooth the rate so the release speed reflects the last moments, not one jitter.
                let instant = log2(gesture.scale) / CGFloat(deltaTime)
                pinchRate = pinchRate * 0.6 + instant * 0.4
            }
            lastPinchTime = now
            zoom(by: gesture.scale, about: gesture.location(in: self))
            gesture.scale = 1
            constrainAndApply()
        case .ended:
            // A pause before lifting the fingers means no fling.
            let stale = now - lastPinchTime > 0.08
            if momentumEnabled, !stale, abs(pinchRate) > 0.2 {
                let rate = min(max(pinchRate, -2.5), 2.5) * coastStrength
                zoomCoast = (rate, gesture.location(in: self))
            }
        default:
            break
        }
    }

    @objc private func handleRotation(_ gesture: UIRotationGestureRecognizer) {
        switch gesture.state {
        case .began:
            userInteracted()
            rotationCoast = nil
        case .changed:
            rotate(by: gesture.rotation, about: gesture.location(in: self))
            gesture.rotation = 0
            constrainAndApply()
        case .ended:
            if momentumEnabled, abs(gesture.velocity) > 0.3 {
                let rate = min(max(gesture.velocity, -3), 3) * coastStrength
                rotationCoast = (rate, gesture.location(in: self))
            }
        default:
            break
        }
    }

    /// Zooms in a step and brings the tapped point to the center of the view.
    @objc private func handleTap(_ gesture: UITapGestureRecognizer) {
        guard CACurrentMediaTime() - fingerDownTime < maxTapDuration, !touchStoppedStroll else { return }
        userInteracted()
        if scale >= maxScale {
            limitHits.insert(.zoomIn)
        }
        let tappedImagePoint = imagePoint(at: gesture.location(in: self))
        let endScale = min(maxScale, scale * tapZoomFactor)
        // With momentum, the step zoom takes a little longer and settles more softly.
        let duration = momentumEnabled ? tapZoomDuration * 1.35 : tapZoomDuration
        animate(toCenter: tappedImagePoint, scale: endScale, rotation: rotation, duration: duration)
    }

    @objc private func handleTwoFingerTap(_ gesture: UITapGestureRecognizer) {
        userInteracted()
        tilt.recalibrate()
        indicator.show()
        nearEdgeHighlight.show(edge: nearEdge)
    }

    private func userInteracted() {
        controller?.stroll = nil
        onInteraction?()
    }

    // MARK: - Bookmarks and stroll

    /// The view on screen as a position, zoom and rotation that can be saved or shared.
    func currentSavedView() -> SavedView? {
        guard lastLaidOutSize != .zero else { return nil }
        let center = imagePoint(at: viewCenter)
        let upright = atan2(sin(rotation), cos(rotation))
        return SavedView(name: "", imageID: pyramid.imageID,
                         x: min(max(Double(center.x / imageSize.width), 0), 1),
                         y: min(max(Double(center.y / imageSize.height), 0), 1),
                         zoom: max(0, Double(log2(scale / minScale))),
                         rotation: Double(upright * 180 / .pi))
    }

    /// Glides to a saved view. Before the first layout the request waits until sizes are known.
    func fly(to view: SavedView, duration: CFTimeInterval = 1.6) {
        guard lastLaidOutSize != .zero else {
            pendingFly = view
            return
        }
        let target = CGPoint(x: view.x * imageSize.width, y: view.y * imageSize.height)
        let endScale = min(max(minScale * pow(2, CGFloat(view.zoom)), minScale), maxScale)
        // Turn the shortest way round.
        rotation = atan2(sin(rotation), cos(rotation))
        var endRotation = CGFloat(view.rotation) * .pi / 180
        endRotation = rotation + atan2(sin(endRotation - rotation), cos(endRotation - rotation))
        animate(toCenter: target, scale: endScale, rotation: endRotation, duration: duration)
    }

    /// While strolling, glides to the next stop once the previous one has lingered long enough.
    private func advanceStroll(route: StrollRoute) {
        let now = CACurrentMediaTime()
        guard zoomAnimation == nil, now >= strollNextAt else { return }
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
            let halfWidth = bounds.width / (2 * visibleScale) * 0.97
            let halfHeight = bounds.height / (2 * visibleScale) * 0.97
            let probes = [center,
                          CGPoint(x: center.x - halfWidth, y: center.y - halfHeight),
                          CGPoint(x: center.x + halfWidth, y: center.y - halfHeight),
                          CGPoint(x: center.x - halfWidth, y: center.y + halfHeight),
                          CGPoint(x: center.x + halfWidth, y: center.y + halfHeight),
                          CGPoint(x: center.x, y: center.y - halfHeight),
                          CGPoint(x: center.x, y: center.y + halfHeight),
                          CGPoint(x: center.x - halfWidth, y: center.y),
                          CGPoint(x: center.x + halfWidth, y: center.y)]
            if probes.allSatisfy({ !unchartedLabels.isBlank($0) }) {
                return SavedView(name: "", imageID: pyramid.imageID, x: x, y: y, zoom: zoom, rotation: 0)
            }
        }
        return SavedView(name: "", imageID: pyramid.imageID, x: 0.5, y: 0.5, zoom: 1.5, rotation: 0)
    }

    /// Glides back to the launch view: whole image height on screen, centered, unrotated.
    func resetView() {
        // Unwind any spin by the shortest way back to upright.
        rotation = atan2(sin(rotation), cos(rotation))
        let imageCenter = CGPoint(x: imageSize.width / 2, y: imageSize.height / 2)
        animate(toCenter: imageCenter, scale: minScale, rotation: 0, duration: resetDuration)
    }

    /// Starts an eased animation that brings `imagePoint` to the view center (as far as the image
    /// edges allow) at the given scale and rotation.
    private func animate(toCenter target: CGPoint, scale endScale: CGFloat, rotation endRotation: CGFloat,
                         duration: CFTimeInterval) {
        let endMatrix = contentMatrix(scale: endScale, rotation: endRotation)
        let endTranslation = constrainedTranslation(viewCenter - target.applying(endMatrix),
                                                    scale: endScale, rotation: endRotation)
        let endCenter = (viewCenter - endTranslation).applying(endMatrix.inverted())
        panVelocity = .zero
        glideVelocity = 0
        zoomCoast = nil
        rotationCoast = nil
        zoomAnimation = ZoomAnimation(startTime: CACurrentMediaTime(),
                                      duration: duration,
                                      startScale: scale,
                                      endScale: endScale,
                                      startCenter: imagePoint(at: viewCenter),
                                      endCenter: endCenter,
                                      startRotation: rotation,
                                      endRotation: endRotation)
    }

    @objc private func handleFinger(_ gesture: UILongPressGestureRecognizer) {
        switch gesture.state {
        case .began:
            touchStoppedStroll = controller?.stroll != nil
            controller?.stroll = nil
            fingerDownTime = CACurrentMediaTime()
            fingerDownLocation = gesture.location(in: self)
            restingHoldFired = false
            fingerLocation = gesture.numberOfTouches == 1 ? gesture.location(in: self) : nil
        case .changed:
            fingerLocation = gesture.numberOfTouches == 1 ? gesture.location(in: self) : nil
        default:
            fingerLocation = nil
            // Lifting a finger that was dragging or aiming doesn't hand control straight back to
            // whatever angle the device happens to be at.
            if CACurrentMediaTime() - fingerDownTime > maxTapDuration {
                tilt.disarm()
            }
        }
    }

    private var isTwoFingerInteracting: Bool {
        [pinchGesture, rotationGesture].contains { $0.state == .began || $0.state == .changed }
    }

    private var isPanning: Bool {
        panGesture.state == .began || panGesture.state == .changed
    }

    // MARK: - Per-frame updates: tap animation, momentum, glide, tilt zoom

    @objc private func tick(_ link: CADisplayLink) {
        let deltaTime = min(link.targetTimestamp - link.timestamp, 1.0 / 20)
        feedback.hapticsEnabled = settings?.hapticsEnabled ?? true
        feedback.glowEnabled = settings?.edgeGlowEnabled ?? true
        feedback.update(hits: limitHits)
        limitHits.removeAll()

        var input = readTilt(deltaTime: deltaTime)
        // A stroll flies itself, and Settings or a drag or pinch has the person's attention: tilt
        // is ignored, and stays off afterwards until the device passes back through level.
        let strollRoute = controller?.stroll
        let busy = strollRoute != nil || controller?.tiltSuspended == true || isPanning || isTwoFingerInteracting
        if busy {
            input.zoom = 0
            input.glide = 0
            tilt.disarm()
        }
        if let strollRoute {
            if !wasStrolling {
                strollNextAt = 0
                strollIndex = 0
            }
            advanceStroll(route: strollRoute)
        }
        wasStrolling = strollRoute != nil
        indicator.isHidden = !(settings?.showTiltIndicator ?? true) || !tilt.isRunning
        indicator.update(pitchFraction: input.pitchFraction, rollFraction: input.rollFraction, deltaTime: deltaTime)
        zoomWasPinned = false
        glideWasPinned = false
        let zoomSign: Double = settings?.invertZoom == true ? -1 : 1
        let targetZoomRate = input.zoom * zoomSign * (settings?.zoomSpeed ?? 0.9)
        // Ease toward the tilt's zoom rate: quickly when speeding up, gently when slowing down
        // (with momentum), so letting the phone level off doesn't stop the zoom with a jolt.
        let slowingDown = abs(targetZoomRate) < abs(easedTiltZoom) || targetZoomRate * easedTiltZoom < 0
        let tiltEasing = slowingDown && momentumEnabled ? 0.45 : 0.1
        easedTiltZoom += (targetZoomRate - easedTiltZoom) * (1 - exp(-deltaTime / tiltEasing))
        if targetZoomRate == 0, abs(easedTiltZoom) < 0.01 { easedTiltZoom = 0 }
        let zoomRate = easedTiltZoom
        // Only tilt that can actually move the view counts as aiming; leaning further out at full
        // zoom-out (or in at full zoom-in) changes nothing, so it must not block the settings hold.
        let tiltCanZoom = zoomRate > 0 ? scale < maxScale : zoomRate < 0 ? scale > minScale : false
        detectRestingHold(tiltZooming: tiltCanZoom)

        // Two-finger gestures take over completely; the phone wobbles too much while pinching
        // for tilt to mean anything.
        let twoFinger = isTwoFingerInteracting
        if twoFinger {
            zoomAnimation = nil
            glideVelocity = 0
            easedTiltZoom = 0
        }
        guard !twoFinger else { return }

        var changed = false
        if let animation = zoomAnimation {
            let progress = min(1, (CACurrentMediaTime() - animation.startTime) / animation.duration)
            // Smootherstep when momentum is on: the same path, but a softer start and landing.
            let eased = momentumEnabled
                ? CGFloat(progress * progress * progress * (progress * (progress * 6 - 15) + 10))
                : CGFloat(progress * progress * (3 - 2 * progress))
            scale = animation.startScale * pow(animation.endScale / animation.startScale, eased)
            rotation = animation.startRotation + (animation.endRotation - animation.startRotation) * eased
            let center = animation.startCenter + (animation.endCenter - animation.startCenter) * eased
            translation = viewCenter - center.applying(contentMatrix(scale: scale, rotation: rotation))
            if progress >= 1 {
                zoomAnimation = nil
            }
            changed = true
        } else {
            if panVelocity != .zero {
                translation = translation + panVelocity * CGFloat(deltaTime)
                let decay = pow(UIScrollView.DecelerationRate.normal.rawValue, deltaTime * 1000)
                panVelocity = panVelocity * CGFloat(decay)
                if hypot(panVelocity.x, panVelocity.y) < 4 {
                    panVelocity = .zero
                }
                changed = true
            }
            if updateGlide(stick: CGFloat(input.glide), deltaTime: deltaTime) {
                changed = true
            }
            if applyCoasting(deltaTime: deltaTime) {
                changed = true
            }
            if zoomRate != 0, applyTiltZoom(rate: zoomRate, deltaTime: deltaTime) {
                changed = true
            }
        }

        guard changed else {
            // The view is still, but the deep-zoom inscription may be waiting to appear.
            updateOrnaments()
            return
        }
        let unconstrained = translation
        constrainAndApply()
        // Hitting an image edge stops the momentum along that axis.
        if abs(unconstrained.x - translation.x) > 0.01 { panVelocity.x = 0 }
        if abs(unconstrained.y - translation.y) > 0.01 { panVelocity.y = 0 }
    }

    /// Starts or stops motion updates to match the settings and returns this frame's tilt input.
    private func readTilt(deltaTime: Double) -> TiltInput {
        guard settings?.tiltEnabled ?? true else {
            if tilt.isRunning { tilt.stop() }
            return TiltInput()
        }
        if !tilt.isRunning { tilt.start(body: self) }
        motionRunningFor += deltaTime
        // Once per launch, take the edge pointing most downward as the one nearest the person.
        if !nearEdgeDetected, motionRunningFor > 0.4, tilt.gravity != nil {
            nearEdgeDetected = true
            settings?.detectedNearEdge = tilt.lowestEdge() ?? .bottom
        }
        let mode = settings?.tiltMode ?? .held
        if mode != lastTiltMode {
            tilt.resetNeutral()
            lastTiltMode = mode
        }
        // A chosen edge applies at once; Automatic waits for the launch-time detection.
        let edgeKnown = nearEdgeDetected || settings?.nearEdgeChoice != .automatic
        if edgeKnown, nearEdge != lastNearEdge {
            // Tilt directions are relative to the near edge, so neutral starts over with it.
            tilt.resetNeutral()
            lastNearEdge = nearEdge
            glideVelocity = 0
            setNeedsLayout()
            nearEdgeHighlight.show(edge: nearEdge)
        }
        return tilt.update(deltaTime: deltaTime, mode: mode,
                           sensitivity: settings?.tiltSensitivity ?? 1,
                           nearEdge: nearEdge,
                           zoomPinned: zoomWasPinned, glidePinned: glideWasPinned)
    }

    /// Reports a single finger that has rested still for a moment while nothing else is moving.
    /// A finger aiming a tilt dive does not count.
    private func detectRestingHold(tiltZooming: Bool) {
        guard let fingerLocation, !restingHoldFired else { return }
        if tiltZooming || isPanning || isTwoFingerInteracting
            || hypot(fingerLocation.x - fingerDownLocation.x, fingerLocation.y - fingerDownLocation.y) > restingHoldSlop {
            // Disqualify this touch; the hold only counts if it starts out still.
            restingHoldFired = true
            return
        }
        guard CACurrentMediaTime() - fingerDownTime >= restingHoldDelay else { return }
        restingHoldFired = true
        onRestingHold?(fingerLocation)
    }

    private var maxGlideWidthsPerSecond: CGFloat {
        CGFloat(settings?.glideSpeed ?? 0.5)
    }

    /// Eases the glide speed toward what the side tilt asks for, slowing near image edges.
    /// Returns true if the view moved.
    private func updateGlide(stick: CGFloat, deltaTime: Double) -> Bool {
        let axis = glideAxis
        let span = glideSpan
        let maxSpeed = span * maxGlideWidthsPerSecond
        // A finger on the screen means the user is aiming or dragging, so gliding yields.
        var targetSpeed = fingerLocation == nil && !isPanning ? stick * maxSpeed : 0
        if targetSpeed != 0 {
            let heading = targetSpeed > 0 ? axis : axis * -1
            let slack = glideSlack(heading: heading)
            targetSpeed *= min(1, slack / (span * edgeMarginFraction))
            glideWasPinned = slack < 1
            if glideWasPinned {
                limitHits.insert(edge(facing: heading))
            }
        }
        // With momentum, gliding fades out about twice as gently as it builds up.
        let easing = abs(targetSpeed) < abs(glideVelocity) && momentumEnabled ? glideEasing * 2.2 : glideEasing
        glideVelocity += (targetSpeed - glideVelocity) * CGFloat(1 - exp(-deltaTime / easing))
        if targetSpeed == 0, abs(glideVelocity) < 0.5 {
            glideVelocity = 0
        }
        guard glideVelocity != 0 else { return false }
        // Flying one way means the image slides the other way under the camera.
        translation = translation - axis * (glideVelocity * CGFloat(deltaTime))
        return true
    }

    /// Lets zoom and rotation drift on after a pinch or twist, fading out exponentially.
    /// Returns true if the view moved.
    private func applyCoasting(deltaTime: Double) -> Bool {
        let decay = CGFloat(exp(-deltaTime / coastTimeConstant))
        var moved = false
        if let coast = zoomCoast {
            let before = scale
            zoom(by: pow(2, coast.rate * CGFloat(deltaTime)), about: coast.anchor)
            let rate = coast.rate * decay
            // Stop when it has faded or a zoom limit has stopped it.
            zoomCoast = abs(rate) < 0.02 || scale == before ? nil : (rate, coast.anchor)
            moved = true
        }
        if let coast = rotationCoast {
            rotate(by: coast.rate * CGFloat(deltaTime), about: coast.anchor)
            let rate = coast.rate * decay
            rotationCoast = abs(rate) < 0.01 ? nil : (rate, coast.anchor)
            moved = true
        }
        return moved
    }

    /// The person's "right", in view coordinates, given which edge is nearest them.
    private var glideAxis: CGPoint {
        switch nearEdge {
        case .bottom: CGPoint(x: 1, y: 0)
        case .left: CGPoint(x: 0, y: 1)
        case .top: CGPoint(x: -1, y: 0)
        case .right: CGPoint(x: 0, y: -1)
        }
    }

    /// The view's extent along the glide axis.
    private var glideSpan: CGFloat {
        glideAxis.x != 0 ? bounds.width : bounds.height
    }

    private func edge(facing heading: CGPoint) -> LimitFeedback.Limit {
        if heading.x > 0.5 { return .right }
        if heading.x < -0.5 { return .left }
        return heading.y > 0 ? .bottom : .top
    }

    /// Zooms at the tilt rate about the aim point. Returns false when pinned at a zoom limit.
    private func applyTiltZoom(rate: Double, deltaTime: Double) -> Bool {
        let diving = rate > 0
        if diving ? scale >= maxScale : scale <= minScale {
            zoomWasPinned = true
            limitHits.insert(diving ? .zoomIn : .zoomOut)
            return false
        }
        let anchor: CGPoint
        if let fingerLocation {
            anchor = fingerLocation
        } else {
            // Lead the dive in the direction of travel (and trail the climb) so banking while
            // zooming curves the camera toward where it is headed.
            let maxSpeed = glideSpan * maxGlideWidthsPerSecond
            let lookAhead = settings?.swoopEnabled ?? true ? swoopLookAheadFraction : 0
            let lead = glideVelocity / maxSpeed * lookAhead * glideSpan
            anchor = viewCenter + glideAxis * (diving ? lead : -lead)
        }
        zoom(by: pow(2, CGFloat(rate * deltaTime)), about: anchor)
        return true
    }

    /// How far, in points, the view can still travel along `heading` before hitting an image edge.
    private func glideSlack(heading: CGPoint) -> CGFloat {
        let candidate = translation - heading * 1e7
        let reachable = constrainedTranslation(candidate, scale: scale, rotation: rotation)
        let moved = translation - reachable
        return max(0, moved.x * heading.x + moved.y * heading.y)
    }

    // MARK: - Transform math

    private var viewCenter: CGPoint {
        CGPoint(x: bounds.midX, y: bounds.midY)
    }

    /// Scale then rotate, without translation.
    private func contentMatrix(scale: CGFloat, rotation: CGFloat) -> CGAffineTransform {
        CGAffineTransform(rotationAngle: rotation).scaledBy(x: scale, y: scale)
    }

    private func imagePoint(at viewPoint: CGPoint) -> CGPoint {
        (viewPoint - translation).applying(contentMatrix(scale: scale, rotation: rotation).inverted())
    }

    private func zoom(by factor: CGFloat, about anchor: CGPoint) {
        let requested = scale * factor
        let newScale = min(max(requested, minScale), maxScale)
        if requested > maxScale, factor > 1 {
            limitHits.insert(.zoomIn)
        } else if requested < minScale, factor < 1 {
            limitHits.insert(.zoomOut)
        }
        let applied = newScale / scale
        translation = anchor + (translation - anchor) * applied
        scale = newScale
    }

    private func rotate(by angle: CGFloat, about anchor: CGPoint) {
        translation = anchor + (translation - anchor).applying(CGAffineTransform(rotationAngle: angle))
        rotation += angle
    }

    /// With room past the edges, keeps the center of the view on the image, which leaves up to
    /// half a view of blank space past each edge. Otherwise keeps the visible area inside the
    /// image on each axis where the image is larger than the view, and centers it where smaller.
    private func constrainedTranslation(_ candidate: CGPoint, scale: CGFloat, rotation: CGFloat) -> CGPoint {
        let matrix = contentMatrix(scale: scale, rotation: rotation)
        let center = viewCenter
        let centerInImage = (center - candidate).applying(matrix.inverted())
        if roomPastEdges {
            let x = min(max(centerInImage.x, 0), imageSize.width)
            let y = min(max(centerInImage.y, 0), imageSize.height)
            return center - CGPoint(x: x, y: y).applying(matrix)
        }
        let half = viewHalfExtentsInImage(scale: scale, rotation: rotation)

        let x = 2 * half.width <= imageSize.width
            ? min(max(centerInImage.x, half.width), imageSize.width - half.width)
            : imageSize.width / 2
        let y = 2 * half.height <= imageSize.height
            ? min(max(centerInImage.y, half.height), imageSize.height - half.height)
            : imageSize.height / 2

        return center - CGPoint(x: x, y: y).applying(matrix)
    }

    private func updateOrnaments() {
        let imageToView = contentMatrix(scale: scale, rotation: rotation)
            .concatenating(CGAffineTransform(translationX: translation.x, y: translation.y))
        // Pinning the inscription to the image must not animate implicitly.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        unchartedLabels.update(scale: scale, minScale: minScale, imageToView: imageToView,
                               rotation: rotation, viewBounds: bounds)
        let displayScale = traitCollection.displayScale
        nativeTiles.update(screenPixelsPerImagePixel: scale * displayScale, displayScale: displayScale,
                           visibleImageRect: bounds.applying(imageToView.inverted()))
        CATransaction.commit()
    }

    /// Half extents of the (rotated) view footprint measured in image pixels.
    private func viewHalfExtentsInImage(scale: CGFloat, rotation: CGFloat) -> CGSize {
        let cosine = abs(cos(rotation))
        let sine = abs(sin(rotation))
        return CGSize(width: (bounds.width * cosine + bounds.height * sine) / (2 * scale),
                      height: (bounds.width * sine + bounds.height * cosine) / (2 * scale))
    }

    private func constrainAndApply() {
        let requested = translation
        translation = constrainedTranslation(translation, scale: scale, rotation: rotation)

        // A clamp that pushed the content back means an image edge was hit on that side.
        // Axes where the image is smaller than the view are centered, not edge-limited.
        let pushback = translation - requested
        let half = viewHalfExtentsInImage(scale: scale, rotation: rotation)
        if zoomAnimation != nil {
            // The tap animation's path may graze an edge; that is not the user pushing.
        } else if roomPastEdges || 2 * half.width <= imageSize.width {
            if pushback.x > 0.5 { limitHits.insert(.right) } else if pushback.x < -0.5 { limitHits.insert(.left) }
        }
        if zoomAnimation == nil, roomPastEdges || 2 * half.height <= imageSize.height {
            if pushback.y > 0.5 { limitHits.insert(.bottom) } else if pushback.y < -0.5 { limitHits.insert(.top) }
        }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        // At full zoom and upright, each image pixel covers exactly one screen pixel. Snap the
        // displayed position to whole screen pixels so the GPU doesn't blend neighboring image
        // pixels (a fractional offset softens fine stars). The stored translation is unchanged.
        let displayScale = traitCollection.displayScale
        var shown = translation
        if abs(scale * displayScale - 1) < 0.001, abs(sin(rotation)) < 0.0001, cos(rotation) > 0 {
            shown = CGPoint(x: (shown.x * displayScale).rounded() / displayScale,
                            y: (shown.y * displayScale).rounded() / displayScale)
        }
        let transform = contentMatrix(scale: scale, rotation: rotation)
            .concatenating(CGAffineTransform(translationX: shown.x, y: shown.y))
        contentView.layer.setAffineTransform(transform)
        updateOrnaments()
        CATransaction.commit()
    }
}

private func + (lhs: CGPoint, rhs: CGPoint) -> CGPoint {
    CGPoint(x: lhs.x + rhs.x, y: lhs.y + rhs.y)
}

private func - (lhs: CGPoint, rhs: CGPoint) -> CGPoint {
    CGPoint(x: lhs.x - rhs.x, y: lhs.y - rhs.y)
}

private func * (lhs: CGPoint, rhs: CGFloat) -> CGPoint {
    CGPoint(x: lhs.x * rhs, y: lhs.y * rhs)
}
#endif
