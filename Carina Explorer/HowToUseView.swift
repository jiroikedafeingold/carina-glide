#if os(iOS)
import SwiftUI

/// Instructions for using Carina Glide, reached from settings.
struct HowToUseView: View {
    var body: some View {
        List {
            Section {
                Text("Carina Glide lets you fly through one of the largest space images ever made: NASA's Roman Space Telescope view of the Carina Nebula Complex. The original is 45,680 × 28,406 pixels, about 1.3 billion pixels in a 1.3 GB file, and every one of those pixels is built into the app. Start with the whole Carina Nebula Complex on screen, then glide in as close as you like.")
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 4)
                Text("Five more of Roman's first images are a download away: the Orion Nebula, the core of the Milky Way, the Large Magellanic Cloud, the merging galaxy Fornax A, and the galaxy cluster Abell 3128. Choose one under Image in Settings.")
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 4)
            }

            Section {
                InstructionRow(icon: "iphone.gen3.radiowaves.left.and.right", title: "Tilt forward to dive",
                               detail: "Lean the top of your device away from you to zoom in. Lean it back toward you to climb out.")
                InstructionRow(icon: "arrow.left.and.right", title: "Tilt sideways to glide",
                               detail: "Bank left or right to drift across the image. Bank while diving to swoop into whatever is ahead.")
                InstructionRow(icon: "hand.point.up.left", title: "Rest a finger to aim",
                               detail: "Keep a finger on a spot while you tilt forward and the dive heads straight for it.")
                InstructionRow(icon: "hand.tap.fill", title: "Two-finger tap to re-level",
                               detail: "Makes the way you are holding the device right now the level, no-motion position.")
                InstructionRow(icon: "rectangle.bottomhalf.inset.filled", title: "The glowing edge is nearest you",
                               detail: "Tilt directions are measured from the edge that glows briefly at launch. Change it in Settings under Edge Nearest You.")
            } header: {
                Text("Fly with Tilt")
            } footer: {
                Text("The small ring near the edge shows your tilt. When the dot sits in the center, you are hovering in place.")
            }

            Section("Touch") {
                InstructionRow(icon: "hand.draw", title: "Drag to pan", detail: "Flick to coast across the image.")
                InstructionRow(icon: "hand.tap", title: "Tap to zoom in", detail: "The spot you tap glides to the center.")
                InstructionRow(icon: "arrow.up.left.and.arrow.down.right", title: "Pinch to zoom, twist to rotate",
                               detail: "With Momentum on, quick pinches and twists coast to a gentle stop.")
                InstructionRow(icon: "gearshape", title: "Rest a finger to open Settings",
                               detail: "Hold one finger still for a moment without tilting, then tap the gear that appears.")
            }

            Section {
                InstructionRow(icon: "bookmark", title: "Bookmark a view",
                               detail: "Settings > Bookmark This View saves the exact spot, zoom and turn. Tap a bookmark to fly back to it.")
                InstructionRow(icon: "square.and.arrow.up", title: "Share a view",
                               detail: "Share This View sends a link that opens Carina Glide right at that spot. Without the app, the link shows a preview.")
                InstructionRow(icon: "figure.walk", title: "Take a stroll",
                               detail: "Start Stroll glides through your bookmarks or to surprise spots, lingering five seconds at each. Touch anywhere to stop.")
            } header: {
                Text("Bookmarks and Stroll")
            } footer: {
                Text("Every place is stored as an exact pixel in the 45,680 × 28,406 image, so a shared link lands on the same stars on any device.")
            }

            Section("Good to Know") {
                InstructionRow(icon: "iphone.radiowaves.left.and.right", title: "Edges and limits",
                               detail: "A soft tap and glow mean you have reached an edge of the image or the zoom limit.")
                InstructionRow(icon: "map", title: "Uncharted space",
                               detail: "Black areas are parts of the sky outside the telescope's survey. Old mapmakers had a phrase for places like that.")
                InstructionRow(icon: "table.furniture", title: "Lying on a table?",
                               detail: "Switch Holding Style to Tabletop, then lift the far edge to dive and the near edge to climb.")
                InstructionRow(icon: "arrow.counterclockwise", title: "Lost?",
                               detail: "Settings > Reset View glides back to the whole image, upright.")
            }
        }
        .navigationTitle("How to Use")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct InstructionRow: View {
    let icon: String
    let title: LocalizedStringKey
    let detail: LocalizedStringKey

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        } icon: {
            Image(systemName: icon)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    NavigationStack {
        HowToUseView()
    }
}
#endif
