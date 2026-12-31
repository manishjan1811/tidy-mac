import AppKit

// An opt-in SMAppService login item. Open only the Tidy that contains this helper.
let bundle = Bundle.main.bundleURL
// Tidy.app / Contents / Library / LoginItems / Tidy Login.app
let parent = (0..<4).reduce(bundle) { url,_ in url.deletingLastPathComponent() }
let checking = CommandLine.arguments.contains("--verify-container")
guard bundle.pathExtension == "app",
      parent.pathExtension == "app",
      Bundle(url:parent)?.bundleIdentifier == "local.manish.Tidy",
      Bundle(url:parent)?.executableURL?.lastPathComponent == "Tidy" else { exit(checking ? 3 : 0) }
if checking { print("Verified Tidy Login parent"); exit(0) }
if NSRunningApplication.runningApplications(withBundleIdentifier:"local.manish.Tidy").contains(where:{!$0.isTerminated}) {
    exit(0)
}
let configuration = NSWorkspace.OpenConfiguration()
configuration.arguments = ["--tidy-login"]
configuration.activates = false
configuration.hides = true
configuration.createsNewApplicationInstance = false
NSWorkspace.shared.openApplication(at:parent,configuration:configuration) { _,error in
    if let error { NSLog("Tidy could not start at login: %@",error.localizedDescription) }
    exit(0)
}
RunLoop.main.run(until:Date().addingTimeInterval(30))
