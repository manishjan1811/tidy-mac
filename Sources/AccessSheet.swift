import AppKit
import SwiftUI

// AppKit can reject the quit Apple event from System Settings before it
// consults the app delegate. This informational sheet has no unsaved work.
// Leave every other sheet and the delegate's pending-write checks alone.
private struct AccessWindowPolicy: NSViewRepresentable {
    final class Marker: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            window?.preventsApplicationTerminationWhenModal = false
        }
    }

    func makeNSView(context: Context) -> Marker { Marker(frame: .zero) }
    func updateNSView(_ view: Marker, context: Context) {
        view.window?.preventsApplicationTerminationWhenModal = false
    }
}

extension View {
    func tidyAccessSheet<Content: View>(
        isPresented: Binding<Bool>,
        onDismiss: @escaping () -> Void,
        @ViewBuilder content: @escaping () -> Content
    ) -> some View {
        sheet(isPresented: isPresented, onDismiss: onDismiss) {
            content().background {
                AccessWindowPolicy()
                    .frame(width: 0, height: 0)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
    }
}
