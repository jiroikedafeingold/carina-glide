import Foundation
import Observation

/// How the tilt neutral angle is chosen.
enum TiltMode: String, CaseIterable, Identifiable {
    /// Neutral is however the phone is held, captured once it is briefly still.
    case held
    /// Neutral is lying flat, for a phone resting on a table or desk.
    case tabletop

    var id: String { rawValue }
}

/// A side of the screen, in the app's own (interface) orientation.
enum ScreenEdge: String, CaseIterable, Identifiable {
    case bottom, left, top, right
    var id: String { rawValue }
}

/// Which screen edge is nearest the person holding the device, for tilt.
enum NearEdgeChoice: String, CaseIterable, Identifiable {
    /// Detected from how the device is held when the app opens.
    case automatic
    case bottom, left, top, right
    var id: String { rawValue }
}

/// User preferences, persisted to UserDefaults. The explorer reads these every frame, so changes
/// in the settings screen take effect live.
@Observable
final class AppSettings {
    var tiltEnabled: Bool { didSet { save(tiltEnabled, Key.tiltEnabled) } }
    var tiltMode: TiltMode { didSet { save(tiltMode.rawValue, Key.tiltMode) } }
    /// Multiplies tilt response; 2 means half the tilt reaches full speed.
    var tiltSensitivity: Double { didSet { save(tiltSensitivity, Key.tiltSensitivity) } }
    /// Tilt zoom speed at full tilt, in doublings per second.
    var zoomSpeed: Double { didSet { save(zoomSpeed, Key.zoomSpeed) } }
    /// Glide speed at full side tilt, in screen widths per second.
    var glideSpeed: Double { didSet { save(glideSpeed, Key.glideSpeed) } }
    /// When true, tilting the top edge away zooms out instead of in.
    var invertZoom: Bool { didSet { save(invertZoom, Key.invertZoom) } }
    /// Dives lead in the direction of travel while gliding.
    var swoopEnabled: Bool { didSet { save(swoopEnabled, Key.swoopEnabled) } }
    var hapticsEnabled: Bool { didSet { save(hapticsEnabled, Key.hapticsEnabled) } }
    var edgeGlowEnabled: Bool { didSet { save(edgeGlowEnabled, Key.edgeGlowEnabled) } }
    var showTiltIndicator: Bool { didSet { save(showTiltIndicator, Key.showTiltIndicator) } }
    var keepScreenAwake: Bool { didSet { save(keepScreenAwake, Key.keepScreenAwake) } }
    /// Zooms, turns and glides coast to a gentle stop instead of halting.
    var momentumEnabled: Bool { didSet { save(momentumEnabled, Key.momentumEnabled) } }
    /// Lets the view travel past the image edges, up to half a screen of blank space.
    var roomPastEdges: Bool { didSet { save(roomPastEdges, Key.roomPastEdges) } }
    var nearEdgeChoice: NearEdgeChoice { didSet { save(nearEdgeChoice.rawValue, Key.nearEdgeChoice) } }
    /// The edge detected at launch, used when `nearEdgeChoice` is automatic. Not persisted.
    var detectedNearEdge: ScreenEdge = .bottom

    /// The screen edge tilt treats as nearest the person.
    var nearEdge: ScreenEdge {
        switch nearEdgeChoice {
        case .automatic: detectedNearEdge
        case .bottom: .bottom
        case .left: .left
        case .top: .top
        case .right: .right
        }
    }
    /// Apple TV: whether the remote tip (turning on touch swiping) has been dismissed.
    var hasSeenRemoteTip: Bool { didSet { save(hasSeenRemoteTip, Key.hasSeenRemoteTip) } }
    /// The `RomanImage` being explored. Not reset by Restore Defaults.
    var selectedImageID: String { didSet { save(selectedImageID, Key.selectedImageID) } }
    /// Whether the user has opened settings at least once; hides the first-run hint.
    var hasOpenedSettings: Bool { didSet { save(hasOpenedSettings, Key.hasOpenedSettings) } }

    static let sensitivityRange = 0.5...2.0
    static let zoomSpeedRange = 0.4...1.6
    static let glideSpeedRange = 0.25...1.0

    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        tiltEnabled = defaults.object(forKey: Key.tiltEnabled) as? Bool ?? Default.tiltEnabled
        tiltMode = (defaults.string(forKey: Key.tiltMode)).flatMap(TiltMode.init(rawValue:)) ?? Default.tiltMode
        tiltSensitivity = defaults.object(forKey: Key.tiltSensitivity) as? Double ?? Default.tiltSensitivity
        zoomSpeed = defaults.object(forKey: Key.zoomSpeed) as? Double ?? Default.zoomSpeed
        glideSpeed = defaults.object(forKey: Key.glideSpeed) as? Double ?? Default.glideSpeed
        invertZoom = defaults.object(forKey: Key.invertZoom) as? Bool ?? Default.invertZoom
        swoopEnabled = defaults.object(forKey: Key.swoopEnabled) as? Bool ?? Default.swoopEnabled
        hapticsEnabled = defaults.object(forKey: Key.hapticsEnabled) as? Bool ?? Default.hapticsEnabled
        edgeGlowEnabled = defaults.object(forKey: Key.edgeGlowEnabled) as? Bool ?? Default.edgeGlowEnabled
        showTiltIndicator = defaults.object(forKey: Key.showTiltIndicator) as? Bool ?? Default.showTiltIndicator
        keepScreenAwake = defaults.object(forKey: Key.keepScreenAwake) as? Bool ?? Default.keepScreenAwake
        momentumEnabled = defaults.object(forKey: Key.momentumEnabled) as? Bool ?? Default.momentumEnabled
        roomPastEdges = defaults.object(forKey: Key.roomPastEdges) as? Bool ?? Default.roomPastEdges
        nearEdgeChoice = defaults.string(forKey: Key.nearEdgeChoice).flatMap(NearEdgeChoice.init(rawValue:))
            ?? Default.nearEdgeChoice
        hasOpenedSettings = defaults.bool(forKey: Key.hasOpenedSettings)
        selectedImageID = defaults.string(forKey: Key.selectedImageID) ?? RomanImage.carina.id
        hasSeenRemoteTip = defaults.bool(forKey: Key.hasSeenRemoteTip)
    }

    /// Restores every preference except the first-run flag and the chosen image.
    func restoreDefaults() {
        tiltEnabled = Default.tiltEnabled
        tiltMode = Default.tiltMode
        tiltSensitivity = Default.tiltSensitivity
        zoomSpeed = Default.zoomSpeed
        glideSpeed = Default.glideSpeed
        invertZoom = Default.invertZoom
        swoopEnabled = Default.swoopEnabled
        hapticsEnabled = Default.hapticsEnabled
        edgeGlowEnabled = Default.edgeGlowEnabled
        showTiltIndicator = Default.showTiltIndicator
        keepScreenAwake = Default.keepScreenAwake
        momentumEnabled = Default.momentumEnabled
        roomPastEdges = Default.roomPastEdges
        nearEdgeChoice = Default.nearEdgeChoice
    }

    private func save(_ value: Any, _ key: String) {
        defaults.set(value, forKey: key)
    }

    private enum Default {
        static let tiltEnabled = true
        static let tiltMode = TiltMode.held
        static let tiltSensitivity = 1.0
        static let zoomSpeed = 0.9
        static let glideSpeed = 0.5
        static let invertZoom = false
        static let swoopEnabled = true
        static let hapticsEnabled = true
        static let edgeGlowEnabled = true
        static let showTiltIndicator = true
        static let keepScreenAwake = true
        static let momentumEnabled = true
        static let roomPastEdges = true
        static let nearEdgeChoice = NearEdgeChoice.automatic
    }

    private enum Key {
        static let tiltEnabled = "tiltEnabled"
        static let tiltMode = "tiltMode"
        static let tiltSensitivity = "tiltSensitivity"
        static let zoomSpeed = "zoomSpeed"
        static let glideSpeed = "glideSpeed"
        static let invertZoom = "invertZoom"
        static let swoopEnabled = "swoopEnabled"
        static let hapticsEnabled = "hapticsEnabled"
        static let edgeGlowEnabled = "edgeGlowEnabled"
        static let showTiltIndicator = "showTiltIndicator"
        static let keepScreenAwake = "keepScreenAwake"
        static let momentumEnabled = "momentumEnabled"
        static let roomPastEdges = "roomPastEdges"
        static let nearEdgeChoice = "nearEdgeChoice"
        static let hasOpenedSettings = "hasOpenedSettings"
        static let selectedImageID = "selectedImageID"
        static let hasSeenRemoteTip = "hasSeenRemoteTip"
    }
}
