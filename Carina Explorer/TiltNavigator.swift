#if os(iOS)
import CoreMotion
import UIKit

/// What the device's tilt is asking for this frame.
struct TiltInput {
    /// Zoom as a stick value in -1...1. Positive dives in.
    var zoom: Double = 0
    /// Sideways glide as a stick value in -1...1. Positive flies toward screen-right.
    var glide: Double = 0
    /// Tilt relative to neutral as a fraction of full tilt, clamped to -1...1. For the indicator.
    var pitchFraction: Double = 0
    var rollFraction: Double = 0
}

/// Reads device gravity and turns forward/back tilt and side tilt, measured against a neutral
/// attitude, into zoom and glide commands.
///
/// Neutral starts at a fixed attitude for the mode: a typical reading grip in `.held` mode and
/// lying flat in `.tabletop` mode. In held mode it heals toward the current tilt while an axis is
/// pinned at a limit, but only within a small band around the base so it cannot wander. In either
/// mode `recalibrate()` makes the current attitude the new base, once the phone is briefly still.
final class TiltNavigator {
    /// Tilt within this many degrees of level does nothing, so a hand that wanders a little
    /// leaves the view still.
    private let deadZoneDegrees = 8.0
    /// Tilt that reaches full speed at sensitivity 1.
    private let pitchFullDegrees = 22.0
    private let rollFullDegrees = 20.0
    /// A tilt must stay past the dead zone this long before it moves anything, so a brief wobble
    /// (picking the device up, shifting a grip) doesn't start a drift.
    private let engageDelay = 0.35
    private let smoothingTimeConstant = 0.12
    private let healingTimeConstant = 2.0
    /// Neutral is captured after the phone rotates slower than this (rad/s) for `stillDuration`
    /// seconds, or after `maxNeutralWait` seconds regardless.
    private let stillRotationRate = 0.25
    private let stillDuration = 0.4
    private let maxNeutralWait = 1.5
    /// Pitch of a phone lying flat, face up, in this class's convention.
    private let flatPitch = 90.0
    /// Typical in-hand reading grip, in degrees back from upright. People use phones with the
    /// head bent roughly 31 to 45 degrees forward, and a handset reading study puts the screen
    /// at about 40 to 45 degrees; 40 sits at the upright end of that so diving needs only a
    /// small forward lean.
    private let heldPitch = 40.0
    /// How far healing may move neutral away from its base, in degrees.
    private let maxPitchHealing = 10.0
    private let maxRollHealing = 8.0

    private let motionManager = CMMotionManager()
    private var smoothedPitch: Double?
    private var smoothedRoll: Double?
    private var neutralPitch: Double?
    private var neutralRoll: Double?
    /// Where neutral started; healing stays within a band around it.
    private var basePitch = 0.0
    private var baseRoll = 0.0
    private var captureCurrentAttitude = false
    private var stillFor = 0.0
    /// After `disarm()`, an axis stays off until the device passes back through level on it.
    private var pitchArmed = true
    private var rollArmed = true
    /// How long each axis has been tilted past the dead zone.
    private var pitchBeyondFor = 0.0
    private var rollBeyondFor = 0.0
    private var waitedForNeutral = 0.0

    var isRunning: Bool { motionManager.isDeviceMotionActive }

    /// Latest gravity in the body view's coordinates (+x right, +y toward the view's top).
    var gravity: (x: Double, y: Double)? {
        motionManager.deviceMotion.map { ($0.gravity.x, $0.gravity.y) }
    }

    /// The edge that points most downward, or nil when the device is too close to flat to tell.
    func lowestEdge() -> ScreenEdge? {
        guard let gravity, hypot(gravity.x, gravity.y) > 0.35 else { return nil }
        if abs(gravity.y) >= abs(gravity.x) {
            return gravity.y < 0 ? .bottom : .top
        }
        return gravity.x > 0 ? .right : .left
    }

    /// Starts motion updates measured relative to `body`, so gravity is reported in that view's
    /// coordinates whatever the interface orientation, window placement, or (on iPhone Duo)
    /// which display the view is on.
    func start(body: UIView) {
        guard motionManager.isDeviceMotionAvailable, !motionManager.isDeviceMotionActive else { return }
        motionManager.deviceMotionBody = body
        motionManager.deviceMotionUpdateInterval = 1.0 / 60
        motionManager.startDeviceMotionUpdates()
        resetNeutral()
    }

    func stop() {
        motionManager.stopDeviceMotionUpdates()
        smoothedPitch = nil
        smoothedRoll = nil
        resetNeutral()
    }

    /// Returns neutral to the mode's default: a typical reading grip when held, flat on a tabletop.
    func resetNeutral() {
        neutralPitch = nil
        neutralRoll = nil
        captureCurrentAttitude = false
        stillFor = 0
        waitedForNeutral = 0
    }

    /// Turns tilt off until the device returns to level, for example after the person has been
    /// panning or pinching, so a grip held during a touch doesn't carry on as a drift.
    func disarm() {
        pitchArmed = false
        rollArmed = false
        pitchBeyondFor = 0
        rollBeyondFor = 0
    }

    /// Makes the current attitude neutral, once the phone is briefly still, in either mode.
    func recalibrate() {
        resetNeutral()
        captureCurrentAttitude = true
    }

    /// Call once per frame. `zoomPinned` and `glidePinned` report whether the previous frame's
    /// command was blocked by a zoom limit or an image edge; in held mode those axes then heal
    /// toward the current tilt.
    func update(deltaTime: Double,
                mode: TiltMode,
                sensitivity: Double,
                nearEdge: ScreenEdge,
                zoomPinned: Bool,
                glidePinned: Bool) -> TiltInput {
        guard let motion = motionManager.deviceMotion else { return TiltInput() }
        let gravity = motion.gravity

        // Body-relative motion: +y points to the top of the view and +x to its right. Turn that
        // into the person's frame: "up" points away from the near edge, "right" to their right.
        let axes: (up: (x: Double, y: Double), right: (x: Double, y: Double))
        switch nearEdge {
        case .bottom: axes = (up: (0, 1), right: (1, 0))
        case .left: axes = (up: (1, 0), right: (0, -1))
        case .top: axes = (up: (0, -1), right: (-1, 0))
        case .right: axes = (up: (-1, 0), right: (0, 1))
        }
        let gravityUp = gravity.x * axes.up.x + gravity.y * axes.up.y
        let gravityRight = gravity.x * axes.right.x + gravity.y * axes.right.y
        // Pitch: 0 degrees held upright facing you, 90 lying flat face up.
        let pitch = atan2(-gravity.z, -gravityUp) * 180 / .pi
        // Roll: positive when the right edge is lower than the left.
        let roll = atan2(gravityRight, hypot(gravityUp, gravity.z)) * 180 / .pi

        let alpha = 1 - exp(-deltaTime / smoothingTimeConstant)
        let currentPitch = smoothedPitch.map { $0 + alpha * (pitch - $0) } ?? pitch
        let currentRoll = smoothedRoll.map { $0 + alpha * (roll - $0) } ?? roll
        smoothedPitch = currentPitch
        smoothedRoll = currentRoll

        if neutralPitch == nil, !captureCurrentAttitude {
            basePitch = mode == .held ? heldPitch : flatPitch
            baseRoll = 0
            neutralPitch = basePitch
            neutralRoll = baseRoll
        }
        guard var pitchOrigin = neutralPitch, var rollOrigin = neutralRoll else {
            // Wait for the hand to settle so neutral is the resting grip, not a mid-lift angle.
            let rate = motion.rotationRate
            let rotationSpeed = (rate.x * rate.x + rate.y * rate.y + rate.z * rate.z).squareRoot()
            stillFor = rotationSpeed < stillRotationRate ? stillFor + deltaTime : 0
            waitedForNeutral += deltaTime
            if stillFor >= stillDuration || waitedForNeutral >= maxNeutralWait {
                basePitch = currentPitch
                baseRoll = currentRoll
                neutralPitch = currentPitch
                neutralRoll = currentRoll
                captureCurrentAttitude = false
            }
            return TiltInput()
        }

        if mode == .held {
            let healing = 1 - exp(-deltaTime / healingTimeConstant)
            if zoomPinned { pitchOrigin += healing * (currentPitch - pitchOrigin) }
            if glidePinned { rollOrigin += healing * (currentRoll - rollOrigin) }
            pitchOrigin = min(max(pitchOrigin, basePitch - maxPitchHealing), basePitch + maxPitchHealing)
            rollOrigin = min(max(rollOrigin, baseRoll - maxRollHealing), baseRoll + maxRollHealing)
            neutralPitch = pitchOrigin
            neutralRoll = rollOrigin
        }

        let pitchFull = max(pitchFullDegrees / sensitivity, deadZoneDegrees + 3)
        let rollFull = max(rollFullDegrees / sensitivity, deadZoneDegrees + 3)
        let pitchDelta = currentPitch - pitchOrigin
        let rollDelta = currentRoll - rollOrigin
        // Re-arm an axis once it is back inside the dead zone; count how long it has been past it.
        if abs(pitchDelta) <= deadZoneDegrees { pitchArmed = true; pitchBeyondFor = 0 } else { pitchBeyondFor += deltaTime }
        if abs(rollDelta) <= deadZoneDegrees { rollArmed = true; rollBeyondFor = 0 } else { rollBeyondFor += deltaTime }
        var input = TiltInput()
        if pitchArmed, pitchBeyondFor >= engageDelay {
            input.zoom = response(pitchDelta, full: pitchFull)
        }
        if rollArmed, rollBeyondFor >= engageDelay {
            input.glide = response(rollDelta, full: rollFull)
        }
        input.pitchFraction = min(1, max(-1, pitchDelta / pitchFull))
        input.rollFraction = min(1, max(-1, rollDelta / rollFull))
        return input
    }

    /// Signed smoothstep response: 0 inside the dead zone, ±1 at full tilt.
    private func response(_ delta: Double, full: Double) -> Double {
        let amount = min(1, max(0, abs(delta) - deadZoneDegrees) / (full - deadZoneDegrees))
        let eased = amount * amount * (3 - 2 * amount)
        return delta < 0 ? -eased : eased
    }

}
#endif
