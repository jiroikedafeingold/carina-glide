import SwiftUI
import Playgrounds
#if os(iOS)
import UIKit
#endif

struct ContentView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(ImageLibrary.self) private var library
    /// Where the settings button blooms, in full-screen coordinates; nil when hidden.
    @State private var settingsButtonAnchor: CGPoint?
    @State private var showSettings = false
    @State private var showHint = false
    @State private var hasClosedLaunchSettings = false
    /// A link opened the app, so it goes straight to the linked view instead of Settings.
    @State private var openedFromLink = false
    @State private var resetRequest = 0
    @State private var controller = ExplorerController()
    @State private var showStrollNotice = false
    /// A shared link to an image that isn't downloaded yet.
    @State private var linkToDownload: SavedView?

    var body: some View {
        #if os(iOS)
        let image = library.shownImage(selectedID: settings.selectedImageID)
        CarinaExplorerView(
            pyramid: library.pyramid(for: image) ?? builtInPyramid,
            settings: settings,
            controller: controller,
            resetRequest: resetRequest,
            onRestingHold: { location in
                showHint = false
                withAnimation(.spring(duration: 0.35, bounce: 0.35)) {
                    settingsButtonAnchor = location
                }
            },
            onInteraction: {
                withAnimation(.easeOut(duration: 0.2)) {
                    settingsButtonAnchor = nil
                }
            }
        )
        // A different image gets a fresh explorer.
        .id(image.id)
        .ignoresSafeArea()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(Text(image.name)), imaged by NASA's Roman Space Telescope"))
        .accessibilityAddTraits(.isImage)
        .accessibilityAction(named: "Settings") { openSettings() }
        .accessibilityAction(named: "Reset view") { resetRequest += 1 }
        .coordinateSpace(.named(Self.explorerSpace))
        .overlay {
            // Laid out inside the safe area so the button and hint avoid the Dynamic Island,
            // side controls, and window chrome, and kept off any active fold.
            GeometryReader { geometry in
                let folds = geometry.reservedRegions(kind: .division)
                    .filter(\.isActive)
                    .map(\.frame)
                if let anchor = settingsButtonAnchor {
                    let origin = geometry.frame(in: .named(Self.explorerSpace)).origin
                    let finger = CGPoint(x: anchor.x - origin.x, y: anchor.y - origin.y)
                    settingsButton
                        .position(buttonPosition(near: finger, in: geometry.size, avoiding: folds))
                        .transition(.scale(scale: 0.3).combined(with: .opacity))
                }
                if showStrollNotice {
                Text("Strolling · touch anywhere to stop")
                    .font(.footnote)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .glassEffect()
                    .position(x: clearCenterX(in: geometry.size, avoiding: folds),
                              y: geometry.size.height - 84)
                    .transition(.opacity)
            }
            if showHint {
                    Text("Rest a finger on the image to open settings")
                        .font(.footnote)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .glassEffect()
                        .frame(maxWidth: hintWidth(in: geometry.size, avoiding: folds))
                        .position(x: clearCenterX(in: geometry.size, avoiding: folds),
                                  y: geometry.size.height - 84)
                        .transition(.opacity)
                }
            }
        }
        .task(id: settingsButtonAnchor) {
            guard settingsButtonAnchor != nil else { return }
            try? await Task.sleep(for: .seconds(5))
            withAnimation(.easeOut(duration: 0.3)) {
                settingsButtonAnchor = nil
            }
        }
        #if DEBUG
        .task {
            // For scripted App Store screenshots: open Settings right away.
            if ProcessInfo.processInfo.arguments.contains("-ScreenshotShowSettings") {
                showSettings = true
            }
        }
        #endif
        .task {
            // Each launch starts in Settings, so the images and options are easy to find.
            if !openedFromLink { showSettings = true }
        }
        .task(id: showHint) {
            guard showHint else { return }
            try? await Task.sleep(for: .seconds(5))
            withAnimation { showHint = false }
        }
        .onChange(of: controller.stroll) { _, route in
            withAnimation { showStrollNotice = route != nil }
        }
        .task(id: showStrollNotice) {
            guard showStrollNotice else { return }
            try? await Task.sleep(for: .seconds(4))
            withAnimation { showStrollNotice = false }
        }
        .onOpenURL { url in
            // Shared links (and universal links) open straight to the saved view.
            if let view = SavedView(url: url) {
                openedFromLink = true
                showSettings = false
                if library.status(of: view.image) == .available {
                    visit(view)
                } else {
                    controller.stroll = nil
                    linkToDownload = view
                }
            }
        }
        .alert(linkToDownload.map { Text("\(Text($0.image.name)) Isn't Downloaded") } ?? Text(verbatim: ""),
               isPresented: Binding(get: { linkToDownload != nil }, set: { if !$0 { linkToDownload = nil } }),
               presenting: linkToDownload) { view in
            Button("Download") {
                Task {
                    if await library.download(view.image) { visit(view) }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: { view in
            Text("This shared view is in \(Text(view.image.name)). Download it (\(view.image.downloadBytes.formatted(.byteCount(style: .file)))) to go there. You can also download it later in Settings.")
        }
        .onChange(of: settings.keepScreenAwake, initial: true) { _, awake in
            UIApplication.shared.isIdleTimerDisabled = awake
        }
        .onChange(of: showSettings) { _, open in
            controller.tiltSuspended = open
            // When the launch Settings closes, remind people how to get back to it.
            guard !open, !hasClosedLaunchSettings else { return }
            hasClosedLaunchSettings = true
            withAnimation { showHint = true }
        }
        .sheet(isPresented: $showSettings) {
            SettingsView(controller: controller, onResetView: { resetRequest += 1 })
        }
        .preferredColorScheme(.dark)
        #elseif os(tvOS)
        TVContentView()
        #else
        Text("Carina Glide runs on iPhone and iPad.")
            .padding()
        #endif
    }

    #if os(iOS)
    private var settingsButton: some View {
        Button(action: openSettings) {
            Image(systemName: "gearshape.fill")
                .font(.title2)
                .frame(width: 44, height: 44)
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .accessibilityLabel("Settings")
    }
    #endif

    /// Carina from the app bundle, which is always there.
    private var builtInPyramid: TilePyramid {
        TilePyramid(imageID: RomanImage.carina.id,
                    imageSize: CGSize(width: RomanImage.carina.width, height: RomanImage.carina.height),
                    directory: TilePyramid.builtInDirectory)
    }

    /// Flies to a saved view, switching images first if it is in another one.
    private func visit(_ view: SavedView) {
        controller.visit(view) { settings.selectedImageID = $0.id }
    }

    private func openSettings() {
        showHint = false
        settings.hasOpenedSettings = true
        withAnimation(.easeOut(duration: 0.2)) {
            settingsButtonAnchor = nil
        }
        showSettings = true
    }

    private static let explorerSpace = "explorer"

    /// Places the button just above the finger so the finger does not cover it, or below when
    /// the finger is near the top of the safe area. Keeps it inside the safe area and, if it
    /// would land on a fold, slides it to the finger's side of the fold.
    private func buttonPosition(near finger: CGPoint, in size: CGSize, avoiding folds: [CGRect]) -> CGPoint {
        let offset: CGFloat = 72
        let margin: CGFloat = 36
        var y = finger.y - offset < margin ? finger.y + offset : finger.y - offset
        var x = finger.x
        let button = CGRect(x: x - margin, y: y - margin, width: 2 * margin, height: 2 * margin)
        for fold in folds where fold.intersects(button) {
            if fold.height > fold.width {
                x = finger.x < fold.midX ? fold.minX - margin : fold.maxX + margin
            } else {
                y = finger.y < fold.midY ? fold.minY - margin : fold.maxY + margin
            }
        }
        return CGPoint(x: min(max(x, margin), size.width - margin),
                       y: min(max(y, margin), size.height - margin))
    }

    /// Horizontal center of the safe area, or of the wider side of an active vertical fold.
    private func clearCenterX(in size: CGSize, avoiding folds: [CGRect]) -> CGFloat {
        guard let fold = folds.first(where: { $0.height > $0.width }) else { return size.width / 2 }
        let leftWidth = fold.minX
        let rightWidth = size.width - fold.maxX
        return leftWidth > rightWidth ? leftWidth / 2 : fold.maxX + rightWidth / 2
    }

    /// The hint fits within the wider side of a fold, with breathing room at the edges.
    private func hintWidth(in size: CGSize, avoiding folds: [CGRect]) -> CGFloat {
        let span = folds.first(where: { $0.height > $0.width })
            .map { max($0.minX, size.width - $0.maxX) } ?? size.width
        return max(span - 32, 120)
    }
}

#Preview {
    ContentView()
        .environment(AppSettings())
        .environment(BookmarkStore())
        .environment(ImageLibrary())
}

#Playground {
    _ = 1 + 2
}
