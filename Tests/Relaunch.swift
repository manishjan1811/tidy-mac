import AppKit
import Foundation

// Integration fixture with a private bundle ID. Exercise the actual helper
// protocol with a real parent exit, then report the reopened process identity.
final class Probe:NSObject, NSApplicationDelegate {
    var window:NSWindow!
    func applicationDidFinishLaunching(_ note:Notification){
        let root=Bundle.main.bundleURL.deletingLastPathComponent()
        let marker=root.appendingPathComponent("probe-start")
        window=NSWindow(contentRect:NSRect(x:0,y:0,width:320,height:130),styleMask:[.titled,.closable],backing:.buffered,defer:false)
        window.title="Tidy · Restart check"
        window.center()
        window.makeKeyAndOrderFront(nil)
        if CommandLine.arguments.contains("--access-reopened") {
            let old=Int32(try! String(contentsOf:marker,encoding:.utf8))!
            precondition(old != getpid() && kill(old,0) != 0 && errno==ESRCH)
            try! "Reopened after parent exit".write(to:root.appendingPathComponent("probe-finish"),atomically:true,encoding:.utf8)
            NSApp.terminate(nil)
        }else{
            precondition(!FileManager.default.fileExists(atPath:marker.path))
            try! String(getpid()).write(to:marker,atomically:true,encoding:.utf8)
            let process=Process()
            process.executableURL=Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/TidyReopen")
            process.arguments=[String(getpid())]
            try! process.run()
            DispatchQueue.main.asyncAfter(deadline:.now()+0.25){
                precondition(process.isRunning)
                NSApp.terminate(nil)
            }
        }
    }
}
let app=NSApplication.shared
let delegate=Probe()
app.delegate=delegate
app.run()
