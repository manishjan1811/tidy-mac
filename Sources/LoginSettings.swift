import AppKit
import SwiftUI
import ServiceManagement

@MainActor final class LoginItem: ObservableObject {
    static let shared=LoginItem()
    private let service=SMAppService.loginItem(identifier:"local.manish.Tidy.Login")
    @Published private(set) var status:SMAppService.Status = .notRegistered
    @Published private(set) var error:String?
    @Published private(set) var changing=false
    var enabled:Bool {status == .enabled || status == .requiresApproval}
    init() {refresh()}
    func refresh() {
        guard !AccessStatus.fixture else{return}
        status=service.status
    }
    func update(_ enabled:Bool) {
        guard !changing,!AccessStatus.fixture else {return}
        refresh()
        guard enabled != self.enabled else{return}
        changing=true
        error=nil
        Task {
            defer {refresh();changing=false}
            do {
                if enabled {try service.register()}
                else {try await service.unregister()}
            } catch {
                self.error=error.localizedDescription
            }
        }
    }
}
struct LoginControl:View {
    @ObservedObject private var login=LoginItem.shared
    var body:some View {
        VStack(alignment:.leading,spacing:6) {
            HStack {
                Label("Start Tidy at login",systemImage:"power").font(.headline)
                Spacer()
                Toggle("Start Tidy at login",isOn:Binding(get:{login.enabled},set:{login.update($0)}))
                    .labelsHidden().accessibilityLabel("Start Tidy at login")
                    .toggleStyle(.switch).disabled(login.changing)
            }
            if login.status == .requiresApproval {
                Text("Waiting for approval in System Settings.").foregroundStyle(.orange)
                Button("Open Login Items…"){SMAppService.openSystemSettingsLoginItems()}
            } else if let error=login.error {
                Text(error).foregroundStyle(.red).fixedSize(horizontal:false,vertical:true)
                Button("Open Login Items…"){SMAppService.openSystemSettingsLoginItems()}
            } else {
                Text("Start in the background when you sign in. Open Tidy from the menu bar or Dock.")
                    .foregroundStyle(.secondary).font(.callout).fixedSize(horizontal:false,vertical:true)
            }
        }.onAppear {login.refresh()}
        .onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)){_ in login.refresh()}
    }
}

@MainActor final class LoginWindow:ObservableObject {
    static let shared=LoginWindow()
    @Published private(set) var waiting=CommandLine.arguments.contains("--tidy-login")
    weak var window:NSWindow?
    func conceal(_ window:NSWindow) {
        guard waiting else{return}
        self.window=window
        window.alphaValue=0
        DispatchQueue.main.async { [weak self,weak window] in
            guard self?.waiting == true else {return}
            window?.orderOut(nil)
        }
    }
    func reveal(_ model:StateModel) {
        guard waiting else{return}
        waiting=false
        if model.storage == nil && !model.running {model.loadLast()}
        NSApp.unhide(nil)
        window?.alphaValue=1
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps:true)
    }
}

private struct QuietWindow:NSViewRepresentable {
    final class Probe:NSView {
        override func viewDidMoveToWindow() {
            if let window {LoginWindow.shared.conceal(window)}
        }
    }
    func makeNSView(context:Context)->Probe { Probe() }
    func updateNSView(_ view:Probe,context:Context) {}
}

struct LaunchContent:View {
    @ObservedObject var model:StateModel
    @ObservedObject private var launch=LoginWindow.shared
    var body:some View {
        if launch.waiting {
            QuietWindow().accessibilityHidden(true)
        } else {
            MainView(m:model).tint(accent).preferredColorScheme(.dark)
        }
    }
}
