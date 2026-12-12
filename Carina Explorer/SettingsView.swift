#if os(iOS)
import SwiftUI
import UIKit

/// Preferences, a controls cheat sheet, and the NASA image credits. Presented as a sheet over the
/// live explorer so tilt changes can be felt while adjusting them.
struct SettingsView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss
    @Environment(BookmarkStore.self) private var bookmarks
    @Environment(ImageLibrary.self) private var library
    /// Reads and moves the view behind the sheet, and runs strolls.
    let controller: ExplorerController
    /// Asks the explorer to glide back to the launch view.
    var onResetView: () -> Void
    @State private var strollRoute = StrollRoute.surprise
    @State private var renaming: SavedView?
    @State private var newName = ""

    var body: some View {
        @Bindable var settings = settings
        let image = library.shownImage(selectedID: settings.selectedImageID)
        NavigationStack {
            Form {
                Section {
                    ForEach(RomanImage.all) { candidate in
                        let status = library.status(of: candidate)
                        ImageRow(image: candidate, isShown: candidate == image, status: status) {
                            show(candidate)
                        } download: {
                            Task {
                                if await library.download(candidate) { show(candidate) }
                            }
                        } cancel: {
                            library.cancelDownload(of: candidate)
                        }
                        .swipeActions {
                            if !candidate.isBuiltIn, status == .available || status == .outdated {
                                Button("Remove", systemImage: "trash", role: .destructive) { remove(candidate) }
                            }
                        }
                        .contextMenu {
                            if !candidate.isBuiltIn, status == .available || status == .outdated {
                                Button("Remove Download", systemImage: "trash", role: .destructive) { remove(candidate) }
                            }
                        }
                    }
                } header: {
                    Text("Image")
                } footer: {
                    Text("The Carina Nebula Complex is built in. The other images download from Apple when you choose them. Swipe a downloaded image to remove it and free up space.")
                }

                Section {
                    Button("Bookmark This View", systemImage: "bookmark") {
                        guard var view = controller.currentView() else { return }
                        view.name = String(localized: "Bookmark \(bookmarks.bookmarks.count + 1)",
                                           comment: "Default name for a new bookmark; the number counts them")
                        bookmarks.add(view)
                    }
                    // Right after switching images the new explorer isn't laid out yet; it
                    // starts on the whole image, so share that.
                    if let link = (controller.currentView()
                                   ?? SavedView(name: "", imageID: image.id, x: 0.5, y: 0.5, zoom: 0, rotation: 0)).shareURL {
                        ShareLink(item: link, subject: Text("Carina Glide"),
                                  message: Text("A spot in \(Text(image.name))")) {
                            Label("Share This View", systemImage: "square.and.arrow.up")
                        }
                    }
                    ForEach(bookmarks.bookmarks) { bookmark in
                        BookmarkRow(bookmark: bookmark, showsImageName: bookmark.image != image) {
                            controller.visit(bookmark) { settings.selectedImageID = $0.id }
                            dismiss()
                        }
                        .disabled(library.status(of: bookmark.image) != .available)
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
                        controller.strollStops = bookmarks.bookmarks.filter { $0.image == image }
                        controller.stroll = strollRoute
                        dismiss()
                    }
                    .disabled(strollRoute == .bookmarks && !bookmarks.bookmarks.contains { $0.image == image })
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
                    Toggle("Room Past the Edges", isOn: $settings.roomPastEdges)
                    Toggle("Keep Screen Awake", isOn: $settings.keepScreenAwake)
                } header: {
                    Text("View")
                } footer: {
                    Text("Reset View glides back to the whole image, upright. Momentum lets zooms, turns and glides coast to a gentle stop. Room Past the Edges lets you move beyond the image, so its edges and corners are easy to reach.")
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

                Section {
                    WhyItMattersNote()
                    NavigationLink {
                        ImageCreditsView(image: image)
                    } label: {
                        CreditsRow(image: image)
                    }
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

    /// Switches the explorer to a downloaded image.
    private func show(_ image: RomanImage) {
        controller.stroll = nil
        settings.selectedImageID = image.id
    }

    /// Deletes a downloaded image, first moving off it if it is on screen.
    private func remove(_ image: RomanImage) {
        if settings.selectedImageID == image.id {
            show(.carina)
        }
        Task { await library.remove(image) }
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
            // Without this, a tap anywhere in the row opens both links.
            .buttonStyle(.borderless)
        }
        .padding(.vertical, 4)
    }
}

/// A saved view: its name and exact place in the image. Tapping flies there.
private struct BookmarkRow: View {
    let bookmark: SavedView
    /// Names the image when the bookmark is in a different one from the image on screen.
    let showsImageName: Bool
    let open: () -> Void
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: open) {
            VStack(alignment: .leading, spacing: 2) {
                Text(bookmark.name)
                    .foregroundStyle(isEnabled ? Color.primary : Color.secondary)
                if showsImageName {
                    Text(bookmark.image.name)
                        .font(.footnote)
                        .foregroundStyle(Color.secondary)
                }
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

/// One image in the picker: its thumbnail and facts, and what it takes to show it.
private struct ImageRow: View {
    let image: RomanImage
    let isShown: Bool
    let status: ImageLibrary.Status
    let choose: () -> Void
    let download: () -> Void
    let cancel: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            Button(action: primaryAction) {
                HStack(spacing: 14) {
                    ImageThumbnail(image: image)
                        .frame(width: 64, height: 40)
                        .clipShape(.rect(cornerRadius: 6))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(image.name)
                            .foregroundStyle(Color.primary)
                        detail
                            .font(.footnote)
                            .foregroundStyle(Color.secondary)
                        if case .downloading(let fraction) = status {
                            ProgressView(value: fraction)
                        }
                        if case .failed(let reason) = status {
                            // The system's own words, so a failure can be diagnosed.
                            Text(reason)
                                .font(.caption2)
                                .foregroundStyle(Color.secondary)
                                .lineLimit(3)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint(hint)
            .accessibilityAddTraits(isShown ? .isSelected : [])

            if isShown {
                Image(systemName: "checkmark")
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)
            } else {
                switch status {
                case .notDownloaded, .failed, .outdated:
                    Image(systemName: "arrow.down.circle")
                        .foregroundStyle(.tint)
                        .accessibilityHidden(true)
                case .downloading:
                    Button("Stop Download", systemImage: "xmark.circle.fill", action: cancel)
                        .labelStyle(.iconOnly)
                        .buttonStyle(.borderless)
                        .foregroundStyle(.secondary)
                case .available:
                    EmptyView()
                }
            }
        }
        .padding(.vertical, 2)
    }

    private var detail: Text {
        switch status {
        case .available:
            Text(image.facts)
        case .notDownloaded:
            Text("\(Text(image.facts)) · \(image.downloadBytes.formatted(.byteCount(style: .file)))")
        case .outdated:
            Text("New version available · \(image.downloadBytes.formatted(.byteCount(style: .file)))")
        case .downloading(let fraction):
            Text("Downloading… \(fraction.formatted(.percent.precision(.fractionLength(0))))")
        case .failed:
            Text("Couldn't download. Check your connection and storage, then tap to try again.")
        }
    }

    private var hint: Text {
        switch status {
        case .available: Text("Shows this image")
        case .notDownloaded, .failed, .outdated: Text("Downloads this image")
        case .downloading: Text("Downloading")
        }
    }

    private func primaryAction() {
        switch status {
        case .available: choose()
        case .notDownloaded, .failed, .outdated: download()
        case .downloading: break
        }
    }
}

/// The bottom row of settings: a thumbnail of the image on screen and the headline credit.
private struct CreditsRow: View {
    let image: RomanImage

    var body: some View {
        HStack(spacing: 14) {
            ImageThumbnail(image: image)
                .frame(width: 72, height: 45)
                .clipShape(.rect(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 2) {
                Text("About the Image")
                    .font(.headline)
                Text("\(Text(image.name)) · NASA Roman Space Telescope")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}

/// A small preview of the whole image, built into the app so it shows before downloading.
private struct ImageThumbnail: View {
    let image: RomanImage

    var body: some View {
        Image(image.thumbnailName)
            .resizable()
            .aspectRatio(contentMode: .fill)
            // Zoom past the mosaic's ragged outer edges so the thumbnail reads cleanly.
            .scaleEffect(1.15)
            .accessibilityHidden(true)
    }
}

/// Credits, facts and NASA links for one image (see `RomanImage`).
struct ImageCreditsView: View {
    let image: RomanImage

    var body: some View {
        List {
            Section {
                Image(image.thumbnailName)
                    .resizable()
                    .aspectRatio(image.width / image.height, contentMode: .fit)
                    .listRowInsets(EdgeInsets())
                    .accessibilityLabel(Text("The whole \(Text(image.name)) image"))
            }

            Section {
                VStack(alignment: .leading, spacing: 10) {
                    Text(image.name)
                        .font(.title2.bold())
                    Text(image.introduction)
                    ForEach(image.details.indices, id: \.self) { index in
                        Text(image.details[index])
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
            }

            Section("Credit") {
                VStack(alignment: .leading, spacing: 8) {
                    Text(image.credit)
                        .font(.headline)
                    Text(image.processing)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
                .textSelection(.enabled)
            }

            Section {
                ForEach(image.links) { link in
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
        .environment(ImageLibrary())
}
#endif
