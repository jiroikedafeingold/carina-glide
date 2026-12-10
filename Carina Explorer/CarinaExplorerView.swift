#if os(iOS)
import SwiftUI

/// SwiftUI wrapper for the gesture-driven `ImageExplorerView`. Give it a new `.id` to show a
/// different image.
struct CarinaExplorerView: UIViewRepresentable {
    let pyramid: TilePyramid
    let settings: AppSettings
    let controller: ExplorerController
    /// Incrementing this asks the explorer to glide back to the launch view.
    var resetRequest: Int
    var onRestingHold: (CGPoint) -> Void
    var onInteraction: () -> Void

    final class Coordinator {
        var lastResetRequest = 0
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> ImageExplorerView {
        context.coordinator.lastResetRequest = resetRequest
        let view = ImageExplorerView(pyramid: pyramid)
        view.controller = controller
        controller.imageID = pyramid.imageID
        controller.currentView = { [weak view] in view?.currentSavedView() }
        controller.flyTo = { [weak view] saved in view?.fly(to: saved) }
        // Arriving from a bookmark or link in another image: fly there once laid out.
        if let pending = controller.pendingView, pending.image.id == pyramid.imageID {
            controller.pendingView = nil
            view.fly(to: pending)
        }
        return view
    }

    func updateUIView(_ uiView: ImageExplorerView, context: Context) {
        uiView.settings = settings
        uiView.onRestingHold = onRestingHold
        uiView.onInteraction = onInteraction
        if resetRequest != context.coordinator.lastResetRequest {
            context.coordinator.lastResetRequest = resetRequest
            uiView.resetView()
        }
    }
}
#endif
