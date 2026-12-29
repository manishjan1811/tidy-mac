import AppKit
import SwiftUI
import QuartzCore

private final class BenchWindow:NSWindow {
    var exposed=true
    override var isKeyWindow:Bool {true}
    override var occlusionState:NSWindow.OcclusionState {exposed ? [.visible]:[]}
}
@main struct Profile {
    @MainActor static func main() throws {
        precondition(ProcessInfo.processInfo.environment["TIDY_FIXTURES"]=="1")
        setbuf(stdout,nil)
        let args=CommandLine.arguments
        let repeats=Int(args[1])!,rest=Double(args[2])!,seconds=Double(args[3])!
        let version=Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as! String
        let fm=FileManager.default
        let root=storageBase.appendingPathComponent("profile")
        try fm.createDirectory(at:root,withIntermediateDirectories:true)
        defer{try? fm.removeItem(at:storageBase)}
        if let policy=ProcessInfo.processInfo.environment["TIDY_TEST_MODE"] {
            UserDefaults.standard.register(defaults:["motionBalance70":policy])
        }
        let app=NSApplication.shared
        app.appearance=NSAppearance(named:.darkAqua)
        let m=StateModel()
        m.interval=0;m.timer?.invalidate()
        let size=NSSize(width:1200,height:724)
        let bounds=CGRect(origin:.zero,size:size)
        let win=BenchWindow(contentRect:bounds,styleMask:.borderless,backing:.buffered,defer:false)
        let host=NSHostingView(rootView:MainView(m:m).tint(accent).environment(\.colorScheme,.dark).frame(width:size.width,height:size.height))
        win.contentView=host;host.frame=bounds
        func wait(_ s:Double){
            if s>0 {RunLoop.current.run(until:Date().addingTimeInterval(s))}
        }
        func find(_ root:NSView)->RenderSurface?{
            if let v=root as? RenderSurface {return v}
            for child in root.subviews {if let v=find(child){return v}}
            return nil
        }
        func counters(_ view:RenderSurface)->(Int,Int){
            #if LEGACY52
            return (-1,-1)
            #else
            return (view.updates,view.loads)
            #endif
        }
        var times=[Double](),late=0,updates=0,loads=0,note="-"
        func measure(_ name:String,_ trial:Int,_ body:()->Void) {
            times=[];late=0;updates=0;loads=0;note="-"
            let t=CACurrentMediaTime(),epoch=Date().timeIntervalSince1970
            let a=tidy_sample(0)
            body()
            let b=tidy_sample(0),duration=CACurrentMediaTime()-t
            func fmt(_ n:Double)->String {String(format:"%.4f",n)}
            times.sort()
            let p95=times.isEmpty ? 0:times[Int(Double(times.count-1)*0.95)]
            let gpu=(a.gpuValid != 0 && b.gpuValid != 0) ? String(b.gpuTicks &- a.gpuTicks):"NA"
            let wake=b.wakeups &- a.wakeups
            print([version,name,String(trial),fmt(epoch),fmt(duration),fmt(b.cpuMS-a.cpuMS),fmt(b.energyMJ-a.energyMJ),String(wake),gpu,fmt(b.footprintMiB),fmt(b.peakMiB),String(updates),String(loads),fmt(p95),String(late),note].joined(separator:","))
        }
        func stationary(_ stage:String){
            let v=find(host)!
            let a=counters(v)
            measure(stage,0){
                wait(rest)
                let b=counters(v)
                updates=b.0-a.0;loads=b.1-a.1
                precondition(updates==0 && loads==0)
            }
        }
        let chunk=Data(repeating:1,count:1024)
        for i in 0..<16 {
            let dir=root.appendingPathComponent("set\(i)")
            try fm.createDirectory(at:dir,withIntermediateDirectories:true)
            for k in 0..<64 {try chunk.write(to:dir.appendingPathComponent("\(k).txt"))}
        }
        wait(0.7)
        var index=Storage(root.path,ScanControl())!
        m.storage=index;m.go(.clean)
        host.layoutSubtreeIfNeeded();wait(1.65)
        print("version,case,trial,epoch,seconds,cpu_ms,energy_mJ,interrupt_wakes,gpu_raw,footprint_MiB,peak_MiB,updates,loads,p95_dispatch_ms,late_inputs,detail")
        stationary("rest")
        let hubs=Hub.allCases.filter{$0.page.isHero}
        for run in 1...repeats {
            m.go(.clean);wait(1.65)
            let v=find(host)!
            #if !LEGACY52
            precondition(v.followsPointer,"Tracking disabled by power, thermal or accessibility settings")
            #endif
            let before=counters(v)
            #if PROFILE_DISPLAY
            let previousFrames=v.blendedFrames
            #endif
            measure("sweep",run){
                let start=CACurrentMediaTime()
                for i in 0..<Int(seconds*60) {
                    let t=Double(i)/60,when=start+t
                    wait(when-CACurrentMediaTime())
                    if CACurrentMediaTime()-when>1.0/60 {late+=1}
                    let p=CGPoint(x:485+390*sin(t*2.8),y:360+290*cos(t*1.7))
                    let event=NSEvent.mouseEvent(with:.mouseMoved,location:p,modifierFlags:[],timestamp:when,windowNumber:win.windowNumber,context:nil,eventNumber:i,clickCount:0,pressure:0)!
                    let sent=CACurrentMediaTime()
                    v.mouseMoved(with:event)
                    times.append((CACurrentMediaTime()-sent)*1000)
                }
                wait(start+seconds-CACurrentMediaTime())
                let after=counters(v)
                updates=after.0-before.0;loads=after.1-before.1
                #if PROFILE_DISPLAY
                note="screen max \(NSScreen.main?.maximumFramesPerSecond ?? 0) Hz / \(v.blendedFrames-previousFrames) Metal submissions"
                precondition(v.blendedFrames>previousFrames)
                #endif
            }
            wait(0.35)
            measure("switch10",run){
                for i in 0..<10 {
                    let t=CACurrentMediaTime()
                    m.go(hubs[(i+2)%hubs.count].page)
                    host.layoutSubtreeIfNeeded()
                    wait(0.125)
                    times.append(max(0,CACurrentMediaTime()-t-0.125)*1000)
                }
                wait(1.6)
                precondition(m.activeHub==hubs[3])
            }
            let edited=root.appendingPathComponent("set3/4.txt")
            try Data(repeating:2,count:1024*(run+1)).write(to:edited)
            wait(0.75)
            measure("refresh",run){
                let result=Storage.measure(root.path,base:index,control:ScanControl())!
                precondition(result.report.reused>0)
                index=result.storage
                note="\(result.report.kind) \(result.report.visited) checked \(result.report.reused) reused"
            }
        }
        win.exposed=false
        NotificationCenter.default.post(name:NSWindow.didChangeOcclusionStateNotification,object:win)
        wait(0.25)
        stationary("hidden")
    }
}
