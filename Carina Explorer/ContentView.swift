import SwiftUI
import Playgrounds
#if os(iOS)
import UIKit
#endif

struct ContentView: View {
    @Environment(AppSettings.self) private var settings
    /// Where the settings button blooms, in full-screen coordinates; nil when hidden.
    @State private var settingsButtonAnchor: CGPoint?
    @State private var showSettings = false
    @State private var showHint = false
    @State private var resetRequest = 0

    var body: some View {
        #if os(iOS)
        CarinaExplorerView(
            settings: settings,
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
        .ignoresSafeArea()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Carina Nebula Complex, imaged by NASA's Roman Space Telescope")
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
                if showHint {
                    Text("Rest a finger on the sky to open settings")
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
        .task {
            // Until settings has been found once, explain how to reach it.
            guard !settings.hasOpenedSettings else { return }
            try? await Task.sleep(for: .seconds(2))
            withAnimation { showHint = true }
            try? await Task.sleep(for: .seconds(5))
            withAnimation { showHint = false }
        }
        .onChange(of: settings.keepScreenAwake, initial: true) { _, awake in
            UIApplication.shared.isIdleTimerDisabled = awake
        }
        .sheet(isPresented: $showSettings) {
            SettingsView(onResetView: { resetRequest += 1 })
        }
        .preferredColorScheme(.dark)
        #else
        Text("Carina Glide runs on iPhone and iPad.")
            .padding()
        #endif
    }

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
}

#Playground {
    _ = 1 + 2
}
