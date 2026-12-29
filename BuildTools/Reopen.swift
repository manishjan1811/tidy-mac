import AppKit
import Darwin

// Launched only by Tidy. This helper has no arbitrary target or shell command.
// Wait for the old process to exit before asking Launch Services to reopen it.
guard CommandLine.arguments.count==2,let parent=Int32(CommandLine.arguments[1]),parent>1 else{exit(2)}
let executable=URL(fileURLWithPath:CommandLine.arguments[0]).standardizedFileURL
let app=executable.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
guard app.pathExtension=="app",Bundle(url:app)?.bundleIdentifier=="local.manish.Tidy" else{exit(3)}
let limit=ProcessInfo.processInfo.systemUptime+20
while kill(parent,0)==0 {
    guard ProcessInfo.processInfo.systemUptime<limit else{exit(4)}
    usleep(80000)
}
guard errno==ESRCH else{exit(5)}
let config=NSWorkspace.OpenConfiguration()
config.activates=true
config.arguments=["--access-reopened"]
NSWorkspace.shared.openApplication(at:app,configuration:config){ running,error in
    if error==nil,running != nil {exit(0)}
    // A launch services failure should be visible, with a direct recovery path.
    DispatchQueue.main.async {
        let dialog=NSAlert()
        dialog.messageText="Open Tidy again"
        dialog.informativeText=error?.localizedDescription ?? "Open Tidy from your Applications folder."
        dialog.addButton(withTitle:"Show in Finder")
        dialog.runModal()
        NSWorkspace.shared.activateFileViewerSelecting([app])
        exit(1)
    }
}
RunLoop.main.run(until:Date().addingTimeInterval(30))
