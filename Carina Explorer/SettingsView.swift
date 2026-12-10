#if os(iOS)
import SwiftUI
import UIKit

/// Preferences, a controls cheat sheet, and the NASA image credits. Presented as a sheet over the
/// live explorer so tilt changes can be felt while adjusting them.
struct SettingsView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss
    @Environment(BookmarkStore.self) private var bookmarks
    /// Reads and moves the view behind the sheet, and runs strolls.
    let controller: ExplorerController
    /// Asks the explorer to glide back to the launch view.
    var onResetView: () -> Void
    @State private var strollRoute = StrollRoute.surprise
    @State private var renaming: SavedView?
    @State private var newName = ""

    var body: some View {
        @Bindable var settings = settings
        NavigationStack {
            Form {
                Section {
                    WhyItMattersNote()
                    NavigationLink {
                        ImageCreditsView()
                    } label: {
                        CreditsRow()
                    }
                }

                Section {
                    Button("Bookmark This View", systemImage: "bookmark") {
                        guard var view = controller.currentView() else { return }
                        view.name = String(localized: "Bookmark \(bookmarks.bookmarks.count + 1)",
                                           comment: "Default name for a new bookmark; the number counts them")
                        bookmarks.add(view)
                    }
                    if let link = controller.currentView()?.shareURL {
                        ShareLink(item: link, subject: Text("Carina Glide"),
                                  message: Text("A spot in the Carina Nebula Complex")) {
                            Label("Share This View", systemImage: "square.and.arrow.up")
                        }
                    }
                    ForEach(bookmarks.bookmarks) { bookmark in
                        BookmarkRow(bookmark: bookmark) {
                            controller.stroll = nil
                            controller.flyTo(bookmark)
                            dismiss()
                        }
                        .contextMenu {
                            Button("Rename", systemImage: "pencil") {
                                newName = bookmark.name
                                renaming = bookmark
                            }
                            if let link = bookmark.shareURL {
                                ShareLink("Share", item: link)
                            }
                            Button("Delete", systemImage: "trash", role: .destructive) {
                                if let index = bookmarks.bookmarks.firstIndex(of: bookmark) {
                                    bookmarks.remove(atOffsets: IndexSet(integer: index))
                                }
                            }
                        }
                    }
                    .onDelete { bookmarks.remove(atOffsets: $0) }
                } header: {
                    Text("Bookmarks")
                } footer: {
                    Text("Shared links open right to the same spot and zoom in Carina Glide. Touch and hold a bookmark to rename or share it.")
                }

                Section {
                    Picker("Stroll Through", selection: $strollRoute) {
                        Text("Surprise Me").tag(StrollRoute.surprise)
                        Text("My Bookmarks").tag(StrollRoute.bookmarks)
                    }
                    Button("Start Stroll", systemImage: "figure.walk") {
                        controller.strollStops = bookmarks.bookmarks
                        controller.stroll = strollRoute
                        dismiss()
                    }
                    .disabled(strollRoute == .bookmarks && bookmarks.bookmarks.isEmpty)
                } header: {
                    Text("Stroll")
                } footer: {
                    Text("Glides from spot to spot on its own, lingering five seconds at each. Touch anywhere to stop.")
                }

                Section {
                    Button("Reset View") {
                        onResetView()
                        dismiss()
                    }
                    Toggle("Momentum", isOn: $settings.momentumEnabled)
                    Toggle("Keep Screen Awake", isOn: $settings.keepScreenAwake)
                } header: {
                    Text("View")
                } footer: {
                    Text("Reset View glides back to the whole Carina Nebula Complex, upright. Momentum lets zooms, turns and glides coast to a gentle stop.")
                }

                Section {
                    Toggle("Tilt to Fly", isOn: $settings.tiltEnabled)
                    Picker("Holding Style", selection: $settings.tiltMode) {
                        Text("In Hand").tag(TiltMode.held)
                        Text("Tabletop").tag(TiltMode.tabletop)
                    }
                    .pickerStyle(.segmented)
                    .disabled(!settings.tiltEnabled)
                    Picker("Edge Nearest You", selection: $settings.nearEdgeChoice) {
                        Text("Automatic (\(settings.detectedNearEdge.title))").tag(NearEdgeChoice.automatic)
                        ForEach(ScreenEdge.allCases) { edge in
                            Text(edge.title).tag(NearEdgeChoice(rawValue: edge.rawValue) ?? .automatic)
                        }
                    }
                    .disabled(!settings.tiltEnabled)
                    SpeedSlider(title: "Sensitivity", value: $settings.tiltSensitivity,
                                range: AppSettings.sensitivityRange, lowIcon: "hand.raised", highIcon: "hand.raised.fill")
                        .disabled(!settings.tiltEnabled)
                    SpeedSlider(title: "Zoom Speed", value: $settings.zoomSpeed,
                                range: AppSettings.zoomSpeedRange, lowIcon: "tortoise", highIcon: "hare")
                        .disabled(!settings.tiltEnabled)
                    SpeedSlider(title: "Glide Speed", value: $settings.glideSpeed,
                                range: AppSettings.glideSpeedRange, lowIcon: "tortoise", highIcon: "hare")
                        .disabled(!settings.tiltEnabled)
                    Toggle("Swoop Into Turns", isOn: $settings.swoopEnabled)
                        .disabled(!settings.tiltEnabled)
                    Toggle("Reverse Dive Direction", isOn: $settings.invertZoom)
                        .disabled(!settings.tiltEnabled)
                } header: {
                    Text("Tilt")
                } footer: {
                    Text(settings.tiltMode == .held
                         ? "In Hand treats a typical reading grip, about 40° back from upright, as level. Two-finger tap to make your current grip level. The edge nearest you glows briefly; tilt directions are measured from it."
                         : "Tabletop treats lying flat as level. Lift the far edge to dive and the near edge to climb. The edge nearest you glows briefly; tilt directions are measured from it.")
                }

                Section("Feedback") {
                    Toggle("Haptics", isOn: $settings.hapticsEnabled)
                    Toggle("Edge Glow", isOn: $settings.edgeGlowEnabled)
                    Toggle("Tilt Indicator", isOn: $settings.showTiltIndicator)
                }

                Section {
                    NavigationLink {
                        HowToUseView()
                    } label: {
                        Label("How to Use Carina Glide", systemImage: "questionmark.circle")
                    }
                }

                Section {
                    Button("Restore Defaults", role: .destructive) {
                        settings.restoreDefaults()
                    }
                } footer: {
                    Text("Carina Glide \(appVersion). An independent app, not affiliated with or endorsed by NASA.")
                }
            }
            .navigationTitle("Carina Glide")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", systemImage: "checkmark") { dismiss() }
                }
            }
        }
        .alert("Rename Bookmark", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Name", text: $newName)
            Button("Save") {
                if let renaming, !newName.trimmingCharacters(in: .whitespaces).isEmpty {
                    bookmarks.rename(renaming, to: newName)
                }
                renaming = nil
            }
            Button("Cancel", role: .cancel) { renaming = nil }
        }
        .presentationDetents([.medium, .large])
        // A solid-feeling material keeps text legible over the busy image behind the sheet.
        .presentationBackground(.thickMaterial)
        .presentationBackgroundInteraction(.enabled(upThrough: .medium))
    }

    private var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }
}

/// A short note on the value of space exploration and science. Figures are from NASA's
/// FY2025 economic impact report (released December 2026) and NASA's Technology Transfer page.
private struct WhyItMattersNote: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("NASA costs less than half of one percent of the federal budget, yet in fiscal 2025 its work generated $73.7 billion in U.S. economic output. Since 1976 it has documented more than 2,400 spinoff technologies, from phone camera sensors to infrared ear thermometers. Exploration and science are among the best bargains we have: they show us where we come from and make life better here at home.")
                .font(.callout)
                .foregroundStyle(.secondary)
            HStack(spacing: 14) {
                if let report = URL(string: "https://www.nasa.gov/fy-2025-economic-impact-report") {
                    Link("Economic report", destination: report)
                }
                if let spinoffs = URL(string: "https://www.nasa.gov/space-technology-mission-directorate/technology-transfer-spinoffs/") {
                    Link("Spinoffs", destination: spinoffs)
                }
            }
            .font(.footnote)
        }
        .padding(.vertical, 4)
    }
}

/// A saved view: its name and exact place in the image. Tapping flies there.
private struct BookmarkRow: View {
    let bookmark: SavedView
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            VStack(alignment: .leading, spacing: 2) {
                Text(bookmark.name)
                    .foregroundStyle(Color.primary)
                Text("Pixel \(bookmark.pixelX.formatted()), \(bookmark.pixelY.formatted()) · \(bookmark.magnification.formatted(.number.precision(.fractionLength(1))))×")
                    .font(.footnote)
                    .monospacedDigit()
                    .foregroundStyle(Color.secondary)
            }
        }
        .accessibilityHint("Flies to this bookmark")
    }
}

private extension ScreenEdge {
    var title: String {
        switch self {
        case .bottom: String(localized: "Bottom", comment: "Screen edge nearest the person")
        case .left: String(localized: "Left", comment: "Screen edge nearest the person")
        case .top: String(localized: "Top", comment: "Screen edge nearest the person")
        case .right: String(localized: "Right", comment: "Screen edge nearest the person")
        }
    }
}

/// Labeled slider with tortoise/hare-style end icons and the current multiplier.
private struct SpeedSlider: View {
    let title: LocalizedStringKey
    @Binding var value: Double
    let range: ClosedRange<Double>
    let lowIcon: String
    let highIcon: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                Spacer()
                Text(value, format: .number.precision(.fractionLength(1)))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            Slider(value: $value, in: range) {
                Text(title)
            } minimumValueLabel: {
                Image(systemName: lowIcon).foregroundStyle(.secondary).accessibilityHidden(true)
            } maximumValueLabel: {
                Image(systemName: highIcon).foregroundStyle(.secondary).accessibilityHidden(true)
            }
        }
    }
}

/// Top row of settings: a thumbnail of the mosaic and the headline credit.
private struct CreditsRow: View {
    var body: some View {
        HStack(spacing: 14) {
            OverviewImage()
                // Zoom past the mosaic's ragged outer edges so the thumbnail reads cleanly.
                .scaleEffect(1.15)
                .frame(width: 72, height: 45)
                .clipShape(.rect(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 2) {
                Text("About the Image")
                    .font(.headline)
                Text("Carina Nebula Complex · NASA Roman Space Telescope")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}

/// The low-resolution overview of the whole mosaic that ships with the tiles.
private struct OverviewImage: View {
    var body: some View {
        if let image = UIImage(contentsOfFile: TilePyramid.shared.overviewURL.path) {
            Image(uiImage: image)
                .resizable()
                .aspectRatio(contentMode: .fill)
                .accessibilityLabel("The full Carina Nebula Complex mosaic")
        } else {
            Color.black
        }
    }
}

/// Credits and links for the NASA image. Facts and credit text come from NASA's release page
/// and image page for the Carina Nebula Complex (December 7, 2026).
struct ImageCreditsView: View {
    private struct ImageLink: Identifiable {
        let title: LocalizedStringKey
        let detail: LocalizedStringKey
        let icon: String
        let address: String
        var id: String { address }
    }

    private let links = [
        ImageLink(title: "News Release", detail: "NASA's Roman Sees Stellar Melting Pot in Carina Nebula Complex",
                  icon: "newspaper",
                  address: "https://science.nasa.gov/missions/roman-space-telescope/nasas-roman-sees-stellar-melting-pot-in-carina-nebula-complex/"),
        ImageLink(title: "Image Page", detail: "Zoomable image, description, and downloads",
                  icon: "photo",
                  address: "https://science.nasa.gov/asset/roman/carina-nebula-complex/"),
        ImageLink(title: "Narrated Tour", detail: "Video tour of the Carina Nebula Complex",
                  icon: "play.rectangle",
                  address: "https://science.nasa.gov/asset/roman/narrated-tour-of-carina-nebula-complex/"),
        ImageLink(title: "Expanding Our View", detail: "Interactive: star-forming regions seen by Roman",
                  icon: "sparkle.magnifyingglass",
                  address: "https://science.nasa.gov/asset/roman/expanding-our-view-of-star-forming-regions/"),
        ImageLink(title: "Full-Resolution Image", detail: "JPEG, 45,680 × 28,406 pixels, about 1.3 GB",
                  icon: "arrow.down.circle",
                  address: "https://assets.science.nasa.gov/content/dam/science/missions/rst/releases/2026/12/STScI-01M9127D0NP9VQR3GVYXKY7AYM.jpg/jcr:content/renditions/100.jpg"),
    ]

    var body: some View {
        List {
            Section {
                OverviewImage()
                    .aspectRatio(45680.0 / 28406.0, contentMode: .fit)
                    .listRowInsets(EdgeInsets())
            }

            Section {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Carina Nebula Complex")
                        .font(.title2.bold())
                    Text("One of the first images from NASA's Nancy Grace Roman Space Telescope, released December 7, 2026.")
                    Text("Roman captured this 1.3-billion-pixel mosaic in about 9 hours of observing. It holds over 2 million stars across roughly 19,000 square light-years, about 7,500 light-years from Earth. Roman's infrared vision sees through dust that hides much of this region from visible-light telescopes.")
                        .foregroundStyle(.secondary)
                    Text("The great bubble near the center is Gum 31, carved out by intense radiation from the young stars of the open cluster NGC 3324.")
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            }

            Section("Credit") {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Image: NASA, STScI, Caltech/IPAC")
                        .font(.headline)
                    Text("Image Processing: Joseph DePasquale (STScI), Alyssa Pagan (STScI), Robert Hurt (Caltech/IPAC), Dario Fadda (STScI), Maxime Rizzo (NASA-GSFC)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
                .textSelection(.enabled)
            }

            Section {
                ForEach(links) { link in
                    if let url = URL(string: link.address) {
                        Link(destination: url) {
                            HStack {
                                Label {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(link.title)
                                            .foregroundStyle(Color.primary)
                                        Text(link.detail)
                                            .font(.footnote)
                                            .foregroundStyle(Color.secondary)
                                    }
                                } icon: {
                                    Image(systemName: link.icon)
                                }
                                Spacer()
                                Image(systemName: "arrow.up.right")
                                    .font(.footnote)
                                    .foregroundStyle(Color.secondary)
                                    .accessibilityHidden(true)
                            }
                        }
                    }
                }
            } header: {
                Text("From NASA")
            } footer: {
                Text("Thank you to NASA, the Space Telescope Science Institute, Caltech/IPAC, and the Roman team for making this image freely available. Carina Glide is an independent app and is not affiliated with or endorsed by NASA.")
            }
        }
        .navigationTitle("About the Image")
        .navigationBarTitleDisplayMode(.inline)
    }
}

#Preview {
    SettingsView(controller: ExplorerController(), onResetView: {})
        .environment(AppSettings())
        .environment(BookmarkStore())
}
#endif
