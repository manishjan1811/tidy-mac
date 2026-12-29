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
// Launch Services may reply before the replacement registers, or report
// an error even when macOS has already opened the app after an access change.
func replacementExists()->Bool {
    guard let identifier=Bundle(url:app)?.bundleIdentifier else{return false}
    return NSRunningApplication.runningApplications(withBundleIdentifier:identifier).contains{
        !$0.isTerminated && $0.processIdentifier != parent &&
        $0.bundleURL?.resolvingSymlinksInPath().path==app.resolvingSymlinksInPath().path
    }
}
if replacementExists(){exit(0)}
let config=NSWorkspace.OpenConfiguration()
config.activates=true
config.arguments=["--access-reopened"]
let start=ProcessInfo.processInfo.systemUptime
var problem:String?
NSWorkspace.shared.openApplication(at:app,configuration:config){ running,error in
    if error==nil,running != nil {exit(0)}
    DispatchQueue.main.async {
        problem=error?.localizedDescription ?? "Open Tidy from your Applications folder."
    }
}
// Be patient with macOS permission prompts. A recovery alert must never
// live on after the actual app launches, even if the user opened it manually.
var dialog:NSAlert?
let timer=Timer(timeInterval:0.4,repeats:true){ timer in
    if replacementExists() {timer.invalidate();exit(0)}
    let elapsed=ProcessInfo.processInfo.systemUptime-start
    if elapsed>=45 {timer.invalidate();exit(1)}
    guard elapsed>=5,dialog==nil,let problem else{return}
    let alert=NSAlert()
    dialog=alert
    alert.messageText="Open Tidy again"
    alert.informativeText=problem
    alert.addButton(withTitle:"Show in Finder")
    alert.addButton(withTitle:"Close")
    if alert.runModal() == .alertFirstButtonReturn {
        NSWorkspace.shared.activateFileViewerSelecting([app])
    }
    exit(1)
}
RunLoop.main.add(timer,forMode:.common)
RunLoop.main.run(until:Date().addingTimeInterval(50))
