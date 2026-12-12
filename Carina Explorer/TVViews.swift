#if os(tvOS)
import SwiftUI

/// SwiftUI wrapper for `TVExplorerView`. Give it a new `.id` to show a different image.
struct TVExplorerRepresentable: UIViewRepresentable {
    let pyramid: TilePyramid
    let settings: AppSettings
    let controller: ExplorerController
    var resetRequest: Int
    var onMenu: () -> Void

    final class Coordinator {
        var lastResetRequest = 0
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> TVExplorerView {
        context.coordinator.lastResetRequest = resetRequest
        let view = TVExplorerView(pyramid: pyramid)
        view.controller = controller
        controller.imageID = pyramid.imageID
        controller.currentView = { [weak view] in view?.currentSavedView() }
        controller.flyTo = { [weak view] saved in view?.fly(to: saved) }
        if let pending = controller.pendingView, pending.image.id == pyramid.imageID {
            controller.pendingView = nil
            view.fly(to: pending)
        }
        return view
    }

    func updateUIView(_ uiView: TVExplorerView, context: Context) {
        uiView.settings = settings
        uiView.onMenu = onMenu
        if resetRequest != context.coordinator.lastResetRequest {
            context.coordinator.lastResetRequest = resetRequest
            uiView.resetView()
        }
    }
}

/// The Apple TV screen: the image, the menu (open at launch), and a one-time tip about the remote.
struct TVContentView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(ImageLibrary.self) private var library
    @State private var controller = ExplorerController()
    @State private var showMenu = false
    @State private var showRemoteTip = false
    /// A brief reminder of how to reopen the menu, after the launch menu closes.
    @State private var showMenuHint = false
    @State private var hasClosedLaunchMenu = false
    @State private var resetRequest = 0

    var body: some View {
        let image = library.shownImage(selectedID: settings.selectedImageID)
        TVExplorerRepresentable(pyramid: library.pyramid(for: image) ?? builtInPyramid,
                                settings: settings, controller: controller,
                                resetRequest: resetRequest,
                                onMenu: {
                                    // While the tip is up, a click closes it, even if focus has
                                    // wandered off its button onto the image.
                                    if showRemoteTip {
                                        dismissRemoteTip()
                                    } else {
                                        showMenu = true
                                    }
                                })
            .id(image.id)
            .ignoresSafeArea()
            .accessibilityLabel(Text("\(Text(image.name)), imaged by NASA's Roman Space Telescope"))
            .overlay(alignment: .bottom) {
                if showRemoteTip {
                    RemoteTipCard(onDone: dismissRemoteTip)
                    .padding(.bottom, 60)
                    .transition(.opacity)
                } else if showMenuHint {
                    Text("Click the center or press Play/Pause to open the menu.")
                        .font(.callout)
                        .padding(.horizontal, 32)
                        .padding(.vertical, 18)
                        .background(.regularMaterial, in: Capsule())
                        .padding(.bottom, 60)
                        .transition(.opacity)
                }
            }
            .task(id: showMenuHint) {
                guard showMenuHint else { return }
                try? await Task.sleep(for: .seconds(5))
                withAnimation { showMenuHint = false }
            }
            .onAppear {
                // Each launch starts in the menu, so the images and settings are easy to find.
                showMenu = true
                #if DEBUG
                // For scripted screenshots: open the menu right away.
                if ProcessInfo.processInfo.arguments.contains("-ScreenshotShowSettings") {
                    showRemoteTip = false
                    showMenu = true
                }
                // For scripted screenshots: fly to a shared link (`-ScreenshotLink <url>`).
                let arguments = ProcessInfo.processInfo.arguments
                if let index = arguments.firstIndex(of: "-ScreenshotLink"), index + 1 < arguments.count,
                   let url = URL(string: arguments[index + 1]), let view = SavedView(url: url) {
                    showMenu = false
                    hasClosedLaunchMenu = true
                    if !settings.hasSeenRemoteTip { showRemoteTip = true }
                    controller.visit(view) { settings.selectedImageID = $0.id }
                }
                #endif
            }
            .onChange(of: controller.stroll, initial: true) { _, route in
                // A stroll is made for leaving on, so keep the screen saver away while it runs.
                UIApplication.shared.isIdleTimerDisabled = route != nil
            }
            .onChange(of: showMenu) { _, open in
                controller.tiltSuspended = open
                // When the launch menu closes, show how to get it back: the full remote tip
                // the first time, and a short reminder after that.
                guard !open, !hasClosedLaunchMenu else { return }
                hasClosedLaunchMenu = true
                withAnimation {
                    if settings.hasSeenRemoteTip { showMenuHint = true } else { showRemoteTip = true }
                }
            }
            // A full-screen menu is the usual Apple TV layout, and its rows show focus correctly.
            .fullScreenCover(isPresented: $showMenu) {
                TVSettingsView(controller: controller,
                               onResetView: { resetRequest += 1 },
                               onShowRemoteTip: { showRemoteTip = true })
            }
    }

    private func dismissRemoteTip() {
        settings.hasSeenRemoteTip = true
        withAnimation { showRemoteTip = false }
    }

    /// Carina from the app bundle, which is always there.
    private var builtInPyramid: TilePyramid {
        TilePyramid(imageID: RomanImage.carina.id,
                    imageSize: CGSize(width: RomanImage.carina.width, height: RomanImage.carina.height),
                    directory: TilePyramid.builtInDirectory)
    }
}

/// Explains the Siri Remote controls, and how to turn on touch swiping.
private struct RemoteTipCard: View {
    let onDone: () -> Void
    @FocusState private var buttonFocused: Bool
    /// Seconds until the card closes on its own.
    @State private var secondsLeft = 15

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Flying with the Siri Remote")
                .font(.title3.bold())
            // Swiping does nothing until touch is on, so this comes first and stands out.
            Label {
                Text("Swiping needs touch turned on: in the Apple TV Settings app, go to Remotes and Devices and set the clickpad to Clickpad and Touch.")
            } icon: {
                Image(systemName: "hand.point.up.left.fill")
                    .foregroundStyle(.yellow)
            }
            .font(.callout.weight(.semibold))
            .padding(20)
            .background(.yellow.opacity(0.16), in: .rect(cornerRadius: 18))
            RemoteControlsList()
            Button(action: onDone) {
                Text("Got It") + Text(verbatim: " (\(secondsLeft))")
            }
            .focused($buttonFocused)
        }
        .padding(40)
        .frame(maxWidth: 1100, alignment: .leading)
        .background(.regularMaterial, in: .rect(cornerRadius: 28))
        .onAppear { buttonFocused = true }
        .task {
            while secondsLeft > 0 {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { return }
                secondsLeft -= 1
            }
            onDone()
        }
    }
}

/// The remote's controls, shared by the tip and How to Use.
private struct RemoteControlsList: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Swipe up or down on the clickpad to zoom in or out.", systemImage: "arrow.up.and.down")
            Label("Swipe left or right to scroll across the image.", systemImage: "arrow.left.and.right")
            Label("Click and hold an edge of the clickpad to glide that way.", systemImage: "dpad")
            Label("Click the center or press Play/Pause to open the menu.", systemImage: "playpause")
        }
        .font(.callout)
    }
}

/// The Apple TV menu: images, bookmarks, stroll, view options, help and credits.
struct TVSettingsView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(BookmarkStore.self) private var bookmarks
    @Environment(ImageLibrary.self) private var library
    @Environment(\.dismiss) private var dismiss
    let controller: ExplorerController
    var onResetView: () -> Void
    var onShowRemoteTip: () -> Void
    @State private var strollRoute = StrollRoute.surprise

    var body: some View {
        @Bindable var settings = settings
        let image = library.shownImage(selectedID: settings.selectedImageID)
        NavigationStack {
            Form {
                Section {
                    ForEach(RomanImage.all) { candidate in
                        TVImageRow(image: candidate, isShown: candidate == image,
                                   status: library.status(of: candidate)) {
                            show(candidate)
                        } download: {
                            Task {
                                if await library.download(candidate) { show(candidate) }
                            }
                        } cancel: {
                            library.cancelDownload(of: candidate)
                        }
                        .contextMenu {
                            let status = library.status(of: candidate)
                            if !candidate.isBuiltIn, status == .available || status == .outdated {
                                Button("Remove Download", systemImage: "trash", role: .destructive) { remove(candidate) }
                            }
                        }
                    }
                } header: {
                    Text("Image")
                } footer: {
                    Text("The Carina Nebula Complex is built in. The other images download from Apple when you choose them. Press and hold a downloaded image to remove it.")
                }

                Section {
                    Button("Bookmark This View", systemImage: "bookmark") {
                        guard var view = controller.currentView() else { return }
                        view.name = String(localized: "Bookmark \(bookmarks.bookmarks.count + 1)",
                                           comment: "Default name for a new bookmark; the number counts them")
                        bookmarks.add(view)
                    }
                    ForEach(bookmarks.bookmarks) { bookmark in
                        Button {
                            controller.visit(bookmark) { settings.selectedImageID = $0.id }
                            dismiss()
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(bookmark.name)
                                Text(bookmark.image.name)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .disabled(library.status(of: bookmark.image) != .available)
                        .contextMenu {
                            Button("Delete", systemImage: "trash", role: .destructive) {
                                if let index = bookmarks.bookmarks.firstIndex(of: bookmark) {
                                    bookmarks.remove(atOffsets: IndexSet(integer: index))
                                }
                            }
                        }
                    }
                } header: {
                    Text("Bookmarks")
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
                    Text("Glides from spot to spot on its own, lingering ten seconds at each. Press any button to stop.")
                }

                Section {
                    Button("Reset View") {
                        onResetView()
                        dismiss()
                    }
                    Toggle("Momentum", isOn: $settings.momentumEnabled)
                    Toggle("Room Past the Edges", isOn: $settings.roomPastEdges)
                    Picker("Zoom Speed", selection: $settings.zoomSpeed) {
                        Text("Slow").tag(0.6)
                        Text("Normal").tag(0.9)
                        Text("Fast").tag(1.3)
                    }
                    Picker("Glide Speed", selection: $settings.glideSpeed) {
                        Text("Slow").tag(0.3)
                        Text("Normal").tag(0.5)
                        Text("Fast").tag(0.8)
                    }
                    Button("Remote Tips", systemImage: "appletvremote.gen4") {
                        dismiss()
                        onShowRemoteTip()
                    }
                } header: {
                    Text("View")
                }

                Section {
                    NavigationLink {
                        TVHowToUseView()
                    } label: {
                        Label("How to Use Carina Glide", systemImage: "questionmark.circle")
                    }
                    NavigationLink {
                        TVImageCreditsView(image: image)
                    } label: {
                        Label("About the Image", systemImage: "info.circle")
                    }
                } footer: {
                    Text("Carina Glide \(appVersion). An independent app, not affiliated with or endorsed by NASA.")
                }
            }
            .navigationTitle("Carina Glide")
        }
        // Dim the image behind the menu so the rows stay readable.
        .background(Color.black.opacity(0.8).ignoresSafeArea())
    }

    private func show(_ image: RomanImage) {
        controller.stroll = nil
        settings.selectedImageID = image.id
    }

    private func remove(_ image: RomanImage) {
        if settings.selectedImageID == image.id { show(.carina) }
        Task { await library.remove(image) }
    }

    private var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }
}

/// One image in the Apple TV picker.
private struct TVImageRow: View {
    let image: RomanImage
    let isShown: Bool
    let status: ImageLibrary.Status
    let choose: () -> Void
    let download: () -> Void
    let cancel: () -> Void

    var body: some View {
        Button {
            switch status {
            case .available: choose()
            case .notDownloaded, .failed, .outdated: download()
            case .downloading: cancel()
            }
        } label: {
            HStack(spacing: 24) {
                Image(image.thumbnailName)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .scaleEffect(1.15)
                    .frame(width: 160, height: 100)
                    .clipShape(.rect(cornerRadius: 10))
                VStack(alignment: .leading, spacing: 6) {
                    Text(image.name)
                    detail
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if case .downloading(let fraction) = status {
                        ProgressView(value: fraction)
                    }
                }
                Spacer()
                if isShown {
                    Image(systemName: "checkmark")
                } else if status != .available {
                    Image(systemName: status == .notDownloaded || status == .outdated ? "arrow.down.circle" : "xmark.circle")
                }
            }
        }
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
        case .failed(let reason):
            Text("Couldn't download. Check your connection and storage, then try again. \(reason)")
        }
    }
}

/// How to fly with the Siri Remote.
private struct TVHowToUseView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 30) {
                Text("Carina Glide lets you fly through the first images from NASA's Nancy Grace Roman Space Telescope, from the whole picture down to single stars.")
                RemoteControlsList()
                Text("Swiping needs touch turned on: in the Apple TV Settings app, go to Remotes and Devices and set the clickpad to Clickpad and Touch.")
                    .foregroundStyle(.secondary)
                Text("Back leaves Carina Glide. From the menu you can choose an image, bookmark a view, take a stroll that glides from spot to spot on its own, or reset the view.")
                    .foregroundStyle(.secondary)
            }
            .padding(60)
        }
        .navigationTitle("How to Use")
    }
}

/// Credits and facts for the image on screen. Apple TV has no browser, so NASA's pages are
/// named rather than linked.
private struct TVImageCreditsView: View {
    let image: RomanImage

    var body: some View {
        ScrollView {
            HStack(alignment: .top, spacing: 60) {
                Image(image.thumbnailName)
                    .resizable()
                    .aspectRatio(image.width / image.height, contentMode: .fit)
                    .frame(maxWidth: 700)
                    .clipShape(.rect(cornerRadius: 16))
                VStack(alignment: .leading, spacing: 20) {
                    Text(image.name)
                        .font(.title2.bold())
                    Text(image.introduction)
                    ForEach(image.details.indices, id: \.self) { index in
                        Text(image.details[index])
                            .foregroundStyle(.secondary)
                    }
                    Text(image.credit)
                        .font(.headline)
                    Text(image.processing)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Text("More about this image, including NASA's narrated tours, is at science.nasa.gov.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Text("Thank you to NASA, the Space Telescope Science Institute, Caltech/IPAC, and the Roman team for making this image freely available. Carina Glide is an independent app and is not affiliated with or endorsed by NASA.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(60)
        }
        .navigationTitle("About the Image")
    }
}
#endif
