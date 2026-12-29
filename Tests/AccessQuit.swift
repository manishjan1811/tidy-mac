import SwiftUI
import AppKit
import Darwin

// A private application with the same permissions-sheet presenter as Tidy.
// A separate process sends the same 'aevt'/'quit' event as System Settings.
private let root = Bundle.main.bundleURL.deletingLastPathComponent()

private func record(_ name: String, _ text: String) {
    try! text.write(to: root.appendingPathComponent(name), atomically: true, encoding: .utf8)
}

@MainActor
private final class Delegate: NSObject, NSApplicationDelegate {
    var window:NSWindow?
    func applicationDidFinishLaunching(_ notification:Notification) {
        let w=NSWindow(contentRect:NSRect(x:0,y:0,width:360,height:160),styleMask:[.titled,.closable],backing:.buffered,defer:false)
        window=w
        w.title="Tidy • Restart test"
        w.contentView=NSHostingView(rootView:Probe())
        w.center()
        w.makeKeyAndOrderFront(nil)
    }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        record("delegate", String(getpid()))
        return .terminateNow
    }
    func applicationWillTerminate(_ notification: Notification) {
        record("exit", String(getpid()))
    }
}

private final class Switches: ObservableObject {
    @Published var access = false
    @Published var other = false
}

private struct Probe: View {
    @StateObject private var state = Switches()
    var body: some View {
        Text("Tidy · Access restart test").frame(width: 360, height: 160)
            .tidyAccessSheet(isPresented: $state.access, onDismiss: {
                state.other = true
            }) {
                Text("Permissions test").frame(width: 300, height: 110)
            }
            .sheet(isPresented: $state.other) {
                Text("Ordinary test sheet").frame(width: 300,height: 110)
            }
            .onAppear {
                let mode = CommandLine.arguments.last!
                if mode == "reopened" {
                    record("reopened", String(getpid()))
                    NSApp.terminate(nil)
                    return
                }
                state.access = true
                DispatchQueue.main.asyncAfter(deadline: .now()+0.65) {
                    guard let window = NSApp.windows.first(where: { $0.attachedSheet != nil }),
                          let sheet = window.attachedSheet, sheet.isSheet,
                          !sheet.preventsApplicationTerminationWhenModal else {
                        record("failure", "Permission sheet did not permit termination")
                        exit(2)
                    }
                    if mode == "control" {
                        state.access = false
                        DispatchQueue.main.asyncAfter(deadline: .now()+0.7) {
                            guard let other = window.attachedSheet, other.preventsApplicationTerminationWhenModal else {
                                record("failure", "Unrelated sheet lost its normal protection")
                                exit(3)
                            }
                            record("control", "ordinary sheet still protected")
                            exit(0)
                        }
                    } else {
                        record("ready", String(getpid()))
                    }
                }
            }
    }
}

@main private struct AccessQuit {
    @MainActor static func main() {
        let app=NSApplication.shared
        let delegate=Delegate()
        app.delegate=delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}
