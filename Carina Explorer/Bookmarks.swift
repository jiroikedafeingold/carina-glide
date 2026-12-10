import Foundation
import Observation

/// A place in the image: where the view is centered, how far it is zoomed and how it is turned.
/// Coordinates are fractions of the full 45,680 × 28,406 image, so they are exact and the same on
/// every device. Zoom is in doublings beyond "whole image height fits the screen".
struct SavedView: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    var createdAt = Date()
    /// 0 at the image's left edge, 1 at its right edge.
    var x: Double
    /// 0 at the image's top edge, 1 at its bottom edge.
    var y: Double
    /// Doublings of zoom beyond the fit-to-height view (0 = whole image height on screen).
    var zoom: Double
    /// Rotation in degrees, clockwise.
    var rotation: Double

    static let imageWidth = 45_680.0
    static let imageHeight = 28_406.0
    static let linkBase = "https://jiroikedafeingold.github.io/carina-glide/view/"

    /// Exact pixel position in the full-resolution image.
    var pixelX: Int { Int((x * Self.imageWidth).rounded()) }
    var pixelY: Int { Int((y * Self.imageHeight).rounded()) }
    /// Magnification relative to the whole-image view, e.g. 8 for "8×".
    var magnification: Double { pow(2, zoom) }

    /// A link that opens this view in Carina Glide, or a web preview if the app isn't installed.
    var shareURL: URL? {
        var components = URLComponents(string: Self.linkBase)
        components?.queryItems = [
            URLQueryItem(name: "x", value: String(format: "%.5f", x)),
            URLQueryItem(name: "y", value: String(format: "%.5f", y)),
            URLQueryItem(name: "z", value: String(format: "%.2f", zoom)),
            URLQueryItem(name: "r", value: String(format: "%.0f", rotation)),
            URLQueryItem(name: "n", value: name),
        ]
        return components?.url
    }

    init(name: String, x: Double, y: Double, zoom: Double, rotation: Double) {
        self.name = name
        self.x = x
        self.y = y
        self.zoom = zoom
        self.rotation = rotation
    }

    /// Reads a shared link. Accepts any URL whose query has x, y and (optionally) z, r and n.
    init?(url: URL) {
        guard let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems else { return nil }
        func number(_ key: String) -> Double? { items.first { $0.name == key }?.value.flatMap(Double.init) }
        guard let x = number("x"), let y = number("y"), (0...1).contains(x), (0...1).contains(y) else { return nil }
        self.init(name: items.first { $0.name == "n" }?.value ?? "",
                  x: x, y: y,
                  zoom: min(max(number("z") ?? 2, 0), 12),
                  rotation: number("r") ?? 0)
    }
}

/// The person's saved views, persisted to UserDefaults.
@Observable
final class BookmarkStore {
    private(set) var bookmarks: [SavedView] = []
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let key = "bookmarks"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: key),
           let saved = try? JSONDecoder().decode([SavedView].self, from: data) {
            bookmarks = saved
        }
    }

    func add(_ view: SavedView) {
        bookmarks.append(view)
        save()
    }

    func rename(_ view: SavedView, to name: String) {
        guard let index = bookmarks.firstIndex(where: { $0.id == view.id }) else { return }
        bookmarks[index].name = name
        save()
    }

    func remove(atOffsets offsets: IndexSet) {
        for index in offsets.sorted(by: >) {
            bookmarks.remove(at: index)
        }
        save()
    }

    private func save() {
        if let data = try? JSONEncoder().encode(bookmarks) {
            defaults.set(data, forKey: key)
        }
    }
}

/// What a stroll visits.
enum StrollRoute: String, CaseIterable, Identifiable {
    case bookmarks
    case surprise
    var id: String { rawValue }
}

/// The link between the SwiftUI screens and the image explorer: lets settings read the current
/// view, fly somewhere, and start or stop a stroll.
@Observable
final class ExplorerController {
    /// The route of the stroll in progress, or nil when not strolling.
    var stroll: StrollRoute?
    /// True while something else has the person's attention (such as Settings); tilt is ignored.
    var tiltSuspended = false
    /// Bookmarks the stroll visits, in order, when the route is `.bookmarks`.
    @ObservationIgnored var strollStops: [SavedView] = []
    /// Set by the explorer: the view on screen right now.
    @ObservationIgnored var currentView: () -> SavedView? = { nil }
    /// Set by the explorer: glide to a saved view.
    @ObservationIgnored var flyTo: (SavedView) -> Void = { _ in }
}
