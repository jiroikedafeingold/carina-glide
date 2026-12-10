#if os(iOS)
import SwiftUI

/// SwiftUI wrapper for the gesture-driven `ImageExplorerView`.
struct CarinaExplorerView: UIViewRepresentable {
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
        let view = ImageExplorerView()
        view.controller = controller
        controller.currentView = { [weak view] in view?.currentSavedView() }
        controller.flyTo = { [weak view] saved in view?.fly(to: saved) }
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
