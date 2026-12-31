import SwiftUI
import Darwin
import AppKit

// Offscreen window for deterministic motion tests. No interaction with the
// user’s window, pointer, saved index or global accessibility settings.
private final class MotionWindow:NSWindow {
    var exposed=true
    override var isKeyWindow:Bool {true}
    override var occlusionState:NSWindow.OcclusionState {exposed ? [.visible]:[]}
}

@main struct SceneTests {
    @MainActor static func checkMotion(){
        let box=CGRect(x:240,y:100,width:420,height:420)
        let a=CGPoint(x:10,y:20),b=CGPoint(x:1100,y:710)
        var sampleRows=(0..<256).map{UInt8($0)}
        let original=sampleRows
        for i in stride(from:255,through:32,by:-1){sampleRows[i] ^= sampleRows[i-32]}
        sampleRows.withUnsafeMutableBytes{tidy_restore_rgba($0.baseAddress,8)}
        precondition(original==sampleRows)
        var track=PoseTrack()
        track.enter(at:0)
        precondition(track.move(a,art:box,at:0.1))
        precondition(!track.move(CGPoint(x:11,y:20),art:box,at:0.2))
        precondition(track.sample(0.51)==CGPoint(x:-4,y:-3))
        track.move(b,art:box,at:0.6)
        let mid=track.sample(0.67)
        track.move(a,art:box,at:0.67)
        precondition(mid==track.sample(0.67))
        track.move(nil,art:box,at:0.8)
        precondition(track.sample(1.1) == .zero)
        var visited=Set<Viewpoint>()
        var pose=Viewpoint.center
        for x in 0...1100 {
            pose=pose.nearest(to:PoseTrack.project(CGPoint(x:CGFloat(x),y:box.midY),art:box))
            visited.insert(pose)
        }
        precondition(visited.count==9 && visited.allSatisfy{$0.y==0})
        let window=MotionWindow(contentRect:NSRect(x:0,y:0,width:1200,height:724),styleMask:.borderless,backing:.buffered,defer:false)
        let v=RenderSurface(frame:box)
        v.wantsLayer=true
        window.contentView!.addSubview(v)
        func wait(_ seconds:Double){RunLoop.current.run(until:Date().addingTimeInterval(seconds))}
        v.configure(hub:.clean,enabled:true)
        guard !ProcessInfo.processInfo.isLowPowerModeEnabled && ProcessInfo.processInfo.thermalState.rawValue < ProcessInfo.ThermalState.serious.rawValue else {
            precondition(!v.pending && !v.followsPointer)
            print("PASS • power protection active, skipping interactive fixture")
            return
        }
        precondition(v.followsPointer)
        v.pointer(a)
        wait(0.68)
        precondition(v.currentPose==Viewpoint(x:-4,y:-3) && !v.pending)
        v.pointer(b)
        wait(0.06)
        v.pointer(a)
        wait(0.3)
        precondition(v.currentPose==Viewpoint(x:-4,y:-3))
        let interactive=Hub.allCases.filter{Viewpoint.supports($0)}
        precondition(interactive.count==8)
        for n in 0..<10 {
            v.configure(hub:interactive[(n+1)%interactive.count],enabled:true)
            v.pointer(a)
        }
        v.pointer(b)
        wait(0.7)
        precondition(v.currentPose==Viewpoint(x:4,y:3) && !v.pending)
        v.pointer(nil)
        wait(0.35)
        precondition(v.currentPose == .center && !v.pending)
        // Three positions within one former grid step must now produce
        // distinct rendered fractions, with no camera index change.
        precondition(PoseBlend.shared != nil && v.blendedFrames>0)
        for dx in [8.0,16.0,24.0] {
            let prior=v.blendedFrames
            v.pointer(CGPoint(x:box.midX+dx,y:box.midY))
            wait(0.24)
            precondition(v.currentPose == .center && v.blendedFrames>prior && !v.pending)
            precondition(abs(v.lastBlend.x-4*dx/(0.83*box.width))<0.001)
        }
        print("PASS • Metal intermediate poses within a single grid cell")
        v.pointer(nil)
        wait(0.32)
        let counts=(v.updates,v.loads)
        let idle=CommandLine.arguments.contains("idle") ? 60.0:0.6
        wait(idle)
        precondition(counts==(v.updates,v.loads) && !v.pending)
        print("PASS • corners, reversal, exit, 10 switches and idle for",idle,"s with zero updates or loads")
        v.pointer(a)
        window.exposed=false
        NotificationCenter.default.post(name:NSWindow.didChangeOcclusionStateNotification,object:window)
        precondition(!v.followsPointer && !v.pending)
        let hidden=(v.updates,v.loads)
        wait(idle)
        precondition(hidden==(v.updates,v.loads))
        window.exposed=true
        NotificationCenter.default.post(name:NSWindow.didChangeOcclusionStateNotification,object:window)
        precondition(v.followsPointer && !v.pending)
        for hub in [Hub.tools,.activity] {
            v.configure(hub:hub,enabled:true)
            precondition(!v.followsPointer && !v.pending)
        }
        v.configure(hub:.map,enabled:false)
        v.pointer(a)
        precondition(!v.pending && !v.followsPointer)
        v.removeFromSuperview()
        print("PASS • hidden for",idle,"s, no replay on return, motion disabled, detached")
    }
    @MainActor static func main() throws {
        setbuf(stdout,nil)
        precondition(ProcessInfo.processInfo.environment["TIDY_FIXTURES"]=="1")
        let fm=FileManager.default
        let base=storageBase.appendingPathComponent("fixture")
        try fm.createDirectory(at:base,withIntermediateDirectories:true)
        defer{try? fm.removeItem(at:storageBase)}
        let app=NSApplication.shared
        app.appearance=NSAppearance(named:.darkAqua)
        let effectsWindow=MotionWindow(contentRect:NSRect(x:0,y:0,width:600,height:400),styleMask:.borderless,backing:.buffered,defer:false)
        let effects=Atmosphere(frame:NSRect(x:0,y:0,width:600,height:400))
        effects.wantsLayer=true
        effectsWindow.contentView!.addSubview(effects)
        effects.configure(.sky,enabled:true)
        if !ProcessInfo.processInfo.isLowPowerModeEnabled && ProcessInfo.processInfo.thermalState.rawValue<ProcessInfo.ThermalState.serious.rawValue {
            precondition(effects.animating && effects.layer?.sublayers?.count == (MotionBudget.unplugged ? 10:16))
            effects.settle()
            precondition(effects.resting && effects.layer?.speed==0)
            NotificationCenter.default.post(name:MotionBudget.activity,object:effectsWindow)
            precondition(!effects.resting && effects.layer?.speed==1)
            effects.configure(.sky,enabled:true,balance:"Economy")
            precondition(effects.layer?.sublayers?.count==10)
            precondition(MotionBudget.limit(120,onBattery:true,mode:"Automatic")==60)
            precondition(MotionBudget.limit(120,onBattery:false,mode:"Automatic")==120)
            precondition(MotionBudget.limit(90,onBattery:true,mode:"Smooth")==90)
            precondition(MotionBudget.limit(120,onBattery:false,mode:"Economy")==60)
            print("PASS • idle suspension and wake, economy particles and automatic power limits")
            effectsWindow.exposed=false
            NotificationCenter.default.post(name:NSWindow.didChangeOcclusionStateNotification,object:effectsWindow)
            precondition(!effects.animating && (effects.layer?.sublayers ?? []).isEmpty)
            effectsWindow.exposed=true
            effects.configure(.halo(.home),enabled:true)
            precondition(effects.animating && effects.layer?.sublayers?.count==4)
        }
        effects.configure(.halo(.home),enabled:false)
        precondition(!effects.animating && effects.layer!.sublayers!.allSatisfy{$0.animationKeys()==nil})
        effects.removeFromSuperview()
        print("PASS • animated light layers, particles, occlusion and static fallback")
        let m=StateModel()
        m.interval=0;m.timer?.invalidate()
        for state in [DirectoryAccess.readable,.limited,.unknown] {
            for seen in [true,false] {
                for pending in [true,false] {
                    let decision=AccessStatus.presentation(seen:seen,pending:pending,disk:state)
                    precondition((decision == .intro) == (!seen && !pending && state != .readable))
                    precondition((decision == .success) == (pending && state == .readable))
                    if state == .readable {precondition(decision != .review)}
                }
            }
        }
        precondition(DirectoryAccess.probe([base.path]) == .readable)
        precondition(DirectoryAccess.probe([base.path+"/absent"]) == .unknown)
        m.accessStatus.alertError="Old denial"
        m.accessStatus.updateNotifications(.authorized)
        precondition(m.accessStatus.alertError.isEmpty)
        m.permissions()
        precondition(m.accessPresented)
        m.performPrimary()
        precondition(!m.scanning)
        m.accessPresented=false
        print("PASS • first launch, skip, pending reopen, probe statuses and scan gate")
        let standard=SceneLayout(size:CGSize(width:1200,height:724))
        precondition(standard.center==CGPoint(x:725,y:708) && standard.diameter==96)
        for size in [standard.size,CGSize(width:970,height:654),CGSize(width:1050,height:699),CGSize(width:1512,height:982)] {
            let layout=SceneLayout(size:size)
            let lower=layout.center.y+layout.diameter/2
            precondition(layout.center.x==(layout.sidebar+size.width)/2)
            if layout.compact {precondition(lower<size.height && layout.diameter==86)}
            else {
                precondition(lower-size.height==32)
                let parent=CGRect(origin:CGPoint(x:30,y:90),size:size)
                let panel=ActionAnchor.frame(for:parent,sidebar:layout.sidebar)
                precondition(abs(panel.midX-parent.minX-layout.center.x)<=0.5 && panel.midY==parent.minY+16)
                precondition(!ActionAnchor.needsInset(frame:panel,visible:CGRect(x:0,y:0,width:1800,height:1100),fullScreen:false))
                precondition(ActionAnchor.needsInset(frame:panel,visible:CGRect(x:0,y:60,width:1800,height:1100),fullScreen:false))
            }
        }
        precondition(ToolCatalog.items.count==32 && Set(ToolCatalog.items).count==32)
        precondition(ToolCatalog.search("   ")==ToolCatalog.items)
        precondition(ToolCatalog.search(" CoDEx ").contains(.ai))
        precondition(ToolCatalog.search("Monitoring").contains(.monitor))
        precondition(ToolCatalog.search("wifi").contains(.networkSpeed))
        precondition(ToolCatalog.search("ram").contains(.memory) && !Page.memory.needsIndex && !Page.memory.hasRows)
        precondition(!Page.networkSpeed.needsIndex && !Page.networkSpeed.hasRows)
        precondition(ToolCatalog.search("unmatched search string").isEmpty)
        precondition(ToolCatalog.status(.big,m)=="Scan needed")
        for hub in Hub.allCases {
            precondition(Atelier.still(hub,thumbnail:true)!.width<=184)
            precondition(Atelier.still(hub)!.width>=640)
        }
        let overview=MainScene(m:m,hub:.home,layout:standard)
        precondition(overview.actionTitle=="Scan")
        m.go(.safety);precondition(m.primaryTitle=="Scan");m.go(.home)
        m.restoring=true
        precondition(overview.actionTitle=="Opening")
        overview.primary()
        precondition(!m.scanning && m.req.page == .home)
        m.restoring=false
        m.scanning=true
        precondition(overview.actionTitle=="Stop")
        m.scanning=false
        m.basket=[];m.guarded=[]
        m.review("/tmp/Sample/one.mp4")
        precondition(m.basket.count==1)
        m.protect("/private/tmp/Sample")
        precondition(m.basket.isEmpty && m.protectedPath("/tmp/Sample/one.mp4") && m.protectedPath("/tmp") && !m.protectedPath("/tmp/SampleExtra"))
        m.review("/tmp/Sample/one.mp4")
        precondition(m.basket.isEmpty)
        m.message=nil;m.guarded=[]
        print("PASS • review and protection including aliases, ancestors and descendants")
        for name in ["Applications/Fixture.app/Contents/app","Library/Application Support/Fixture/notes","Library/Group Containers/org.example/testing","Library/CloudStorage/Drive/movie.mov","Library/Mobile Documents/Documents/guide.pdf",".hidden/one","Code/package.json","Downloads/test.zip","Downloads/notes.txt","Downloads/clip.mov","Downloads/photo.jpeg","Downloads/audio.aiff"] {
            let u=base.appendingPathComponent(name)
            try fm.createDirectory(at:u.deletingLastPathComponent(),withIntermediateDirectories:true)
            try Data(repeating:65,count:4200).write(to:u)
        }
        m.go(.cloud)
        m.start(base.path,then:.cloudRoots)
        let until=Date().addingTimeInterval(12)
        while (m.scanning || m.busy) && Date()<until {RunLoop.current.run(until:Date().addingTimeInterval(0.1))}
        let s=m.storage!
        precondition(ToolCatalog.status(.folder,m)==countText(s.files)+" files")
        precondition(ToolCatalog.status(.temp,m)==size(s.categories[1].bytes+s.categories[2].bytes+s.categories[3].bytes))
        precondition(ToolCatalog.status(.dashboard,m)==size(s.nodes[0].bytes))
        print("PASS • 32 unique tool destinations, search, missing scan, live fixture sizes and counts")
        precondition(overview.actionTitle=="Explore")
        print("PASS • floating and compact button geometry, five action states and restore guard")
        print("Scope:",s.count,"apps",s.apps.count,"cloud",s.cloudRoots.count,"local",s.localCloud.count,"app data",s.containers.count,"groups",s.shared.count)
        precondition(s.apps.count==1 && s.containers.count==1 && s.shared.count==1)
        precondition(s.localCloud.count==2 && s.cloudRoots.count==2 && s.hiddenRoots.count==1 && m.req.page == .cloudRoots && m.rows.count==2)
        for filename in ["notes.txt","clip.mov","photo.jpeg","audio.aiff","test.zip"]{
            let id=s.nodes.indices.first{s.name($0)==filename}!
            precondition(s.previewable(id) != nil)
        }
        let textID=s.nodes.indices.first{s.name($0)=="notes.txt"}!
        try Data("updated".utf8).write(to:base.appendingPathComponent("Downloads/notes.txt"))
        precondition(s.previewable(textID)==nil)
        let waitEnd=Date().addingTimeInterval(5)
        while m.savingIndex && Date()<waitEnd{RunLoop.current.run(until:Date().addingTimeInterval(0.03))}
        precondition(m.recents.first?.read(ScanControl())?.count==s.count)
        print("PASS • extension-independent Quick Look eligibility, changed files and cached scan")
        let local=s.query(Request(page:.localFiles),ScanControl())
        precondition(local.count==2 && m.blocked(s,local[0]) != nil)
        m.protect(s.path(s.apps[0]))
        precondition(m.blocked(s,s.apps[0]) != nil)
        precondition(Hub.allCases.count==10 && Set(Hub.allCases.map{$0.page}).count==10)
        for h in Hub.allCases {
            m.go(h.page)
            precondition(m.activeHub==h)
            precondition(Atelier.still(h) != nil)
            if Viewpoint.supports(h) {
                precondition(Set(Viewpoint.grid.map{$0.filename(h)}).count==63)
                for pose in Viewpoint.grid {
                    autoreleasepool {
                        guard let image=pose.image(h) else{fatalError("Missing "+pose.filename(h))}
                        precondition(image.width==image.height && image.width>=640)
                    }
                }
            } else {precondition(h == .tools || h == .activity)}
        }
        print("PASS • ten routes, eight 9 × 7 grids and two card posters")
        checkMotion()
        if s.tracked {
            func settle(){
                let end=Date().addingTimeInterval(12)
                while (m.running || m.busy || m.enriching) && Date()<end{RunLoop.current.run(until:Date().addingTimeInterval(0.05))}
                precondition(!m.running && !m.busy)
            }
            m.incremental=true
            let folder=s.resolveFolder(["Downloads"])!
            m.navigate(Request(page:.folder,folder:folder,search:"notes"))
            settle()
            RunLoop.current.run(until:Date().addingTimeInterval(0.55))
            m.start(base.path)
            settle()
            guard let latest=m.storage, let report=m.refreshSummary else{fatalError("Missing refresh")}
            print("Fixture",report.label,report.reason ?? "")
            precondition(report.kind=="Incremental" && report.reused>0)
            precondition(m.req.search=="notes" && m.rows.count==1 && latest.nodes[m.rows[0]].logical==7)
            precondition(latest.name(m.req.folder)=="Downloads")
            let restored=m.recents.first!.read(ScanControl())!
            precondition(restored.count==latest.count && restored.nodes[0].bytes==latest.nodes[0].bytes)
            precondition(m.recents.first?.patch==true)
            m.start(base.path)
            settle()
            precondition(m.refreshSummary?.kind=="No changes")
            m.start(base.path,force:true)
            settle()
            precondition(m.refreshSummary?.kind=="Full scan" && m.recents.first?.patch==false)
            print("PASS • live update, retained folder and search, saved patch, no-op, forced full scan")
        }
        m.go(.home)
        precondition(m.primaryTitle=="Results")
        m.performPrimary()
        precondition(m.summaryVisible && !m.scanning)
        m.performPrimary()
        precondition(m.req.page == .dashboard && !m.scanning)
        m.back()
        precondition(m.summaryVisible)
        m.back()
        precondition(m.req.page == .home)
        for page in ToolCatalog.items {
            m.go(page)
            let until=Date().addingTimeInterval(5)
            while m.busy && Date()<until { RunLoop.current.run(until:Date().addingTimeInterval(0.01)) }
            precondition(!m.busy && m.req.page==page && !m.scanning)
            precondition(m.rows.allSatisfy{m.storage!.nodes.indices.contains($0)})
            if [.installed,.shared,.containers,.cloudRoots,.localFiles,.hidden,.folder].contains(page){
                precondition(!m.rows.isEmpty,"Missing fixture content in "+page.rawValue)
            }
            print("ROUTE",page.rawValue,m.rows.count)
        }
        let chosen=Set(CommandLine.arguments.dropFirst())
        if chosen.contains("memory") {
            let system=MemoryStats.read()!
            precondition(system.raw.total == ProcessInfo.processInfo.physicalMemory)
            precondition(system.percent>=0 && system.percent<=100 && tidy_footprint(getpid())>0)
            let stamp=Date()
            func block(_ pid:pid_t,_ bundle:String,_ path:String,_ stamp:UInt64=1,accessory:Bool=false,active:Bool=false)->Bool {
                MemoryApp.blocked(pid,bundle,path,stamp,active:active,accessory:accessory) != nil
            }
            precondition(block(getpid(),"example","/Applications/Example.app"))
            precondition(block(100,"com.apple.finder","/System/Library/CoreServices/Finder.app"))
            precondition(block(100,"example","/System/Applications/Test.app"))
            precondition(block(100,"example","/Applications/Test.app",active:true))
            precondition(block(100,"example","/Applications/A.app/Contents/Helpers/Child.app"))
            precondition(block(100,"example","/Applications/Test.app",0))
            precondition(!block(100,"com.apple.TextEdit","/System/Applications/TextEdit.app"))
            precondition(!block(100,"example","/Volumes/External/Test.app"))
            precondition(!block(100,"example","/Applications/Menu.app",accessory:true))
            let monitor=MemoryMonitor.shared
            precondition(monitor.updated==nil && monitor.samples.isEmpty)
            monitor.scan()
            let firstScan=monitor.updated
            RunLoop.current.run(until:Date().addingTimeInterval(2.25))
            precondition(firstScan != nil && monitor.updated==firstScan && monitor.samples.count==1)
            monitor.scan()
            precondition(monitor.samples.count==2)
            let tester=StateModel()
            tester.timer?.invalidate()
            tester.cacheOn=true
            let scan=Storage(base.path,ScanControl())!
            tester.storage=scan;tester.lastScan=stamp
            tester.go(.memory)
            tester.recents=[]
            precondition(!tester.releaseScan(automatic:false))
            try RecentIndex.save(scan,at:stamp)
            tester.recents=RecentIndex.list()
            tester.checked=[1]
            precondition(!tester.releaseScan(automatic:false))
            tester.checked=[];tester.savingIndex=true
            precondition(!tester.releaseScan(automatic:false))
            tester.savingIndex=false
            precondition(!tester.releaseScan(automatic:true))
            precondition(tester.releaseScan(automatic:false) && tester.storage==nil)
            tester.go(.home)
            let deadline=Date().addingTimeInterval(8)
            while (tester.restoring || tester.enriching) && Date()<deadline {RunLoop.current.run(until:Date().addingTimeInterval(0.02))}
            precondition(tester.storage?.count==scan.count && tester.storage?.nodes[0].bytes==scan.nodes[0].bytes)
            tester.trail=[];tester.go(.home)
            precondition(tester.releaseScan(automatic:true))
            print("PASS • memory totals, protected apps, manual RAM snapshots, manual release, guards, restore and automatic release")
        }
        if chosen.contains("coverage") {
            let initial=m.classic
            defer {m.classic=initial}
            let location=base.appendingPathComponent("Coverage Demo")
            for path in ["Camera/Online","Camera/Local","Work/Changed","Work/Failed","Work/Restricted","Volume","Skipped"]{
                try fm.createDirectory(at:location.appendingPathComponent(path),withIntermediateDirectories:true)
            }
            let scan=Storage(location.path,ScanControl())!
            func id(_ name:String)->Int {scan.nodes.indices.first{scan.name($0)==name}!}
            // Only the disposable test index is modified. Load the snapshot anew
            // so the real classification pipeline builds all category totals.
            let nodes=UnsafeMutablePointer(mutating:scan.nodes.baseAddress!)
            for name in ["Camera","Online","Work","Changed","Failed","Restricted","Volume","Skipped"] {
                nodes[id(name)].flags |= UInt8(ST_PART)
                if name != "Camera" && name != "Online" {nodes[id(name)].unreadable=1}
            }
            nodes[0].flags |= UInt8(ST_PART);nodes[0].unreadable=1
            nodes[id("Online")].flags |= UInt8(ST_CLOUD)
            nodes[id("Changed")].issue=UInt16(ESTALE)
            nodes[id("Failed")].issue=UInt16(EIO)
            nodes[id("Restricted")].issue=UInt16(EACCES)
            nodes[id("Volume")].flags |= UInt8(ST_MOUNT)
            nodes[id("Skipped")].issue=UInt16(EPERM)
            let saved=storageBase.appendingPathComponent("coverage-demo.gz")
            precondition(scan.writeSnapshot(saved,at:Date()))
            let index=Storage(location.path,ScanControl(),cache:saved)!
            let stats=index.coverage
            precondition(stats.total==index.count && stats[.cloud]==1 && stats.cloudParents==1)
            precondition(stats[.restricted]==2 && stats[.failure]==1 && stats[.changed]==1 && stats[.volume]==1)
            precondition(index.coverageWarning(id("Camera"))=="Online-only items inside")
            precondition(index.itemCount(id("Restricted"))=="Not counted" && index.measuredSize(id("Failed"))=="—")
            precondition(index.technicalDetail(id("Changed")).contains("ESTALE"))
            let cloudScope=index.coverageCounts(id("Camera"),includeRoot:false)
            precondition(cloudScope[.scanned]==1 && cloudScope[.cloud]==1 && cloudScope.direct==0)
            m.storage=index;m.disk=Drive(index.root,"Coverage Demo");m.analysis=Insights(index);m.lastScan=index.date
            m.accessStatus.disk = .readable;m.classic=false;m.refreshSummary=nil;m.inspectorOpen=true
            func settle(){
                let deadline=Date().addingTimeInterval(10)
                while (m.busy || m.running) && Date()<deadline {RunLoop.current.run(until:Date().addingTimeInterval(0.025))}
                precondition(!m.busy && !m.running)
            }
            m.go(.gaps);settle()
            precondition(m.rows.count==stats.direct)
            try capture("coverage-overview")
            for kind in CoverageKind.allCases {
                m.navigate(Request(page:.gaps,coverageFilter:kind));settle()
                precondition(m.rows.count==stats[kind])
                if kind == .restricted {
                    m.focusRow=id("Restricted")
                    try capture("coverage-restricted")
                }
                m.back();settle()
                precondition(m.req.page == .gaps && m.req.coverageFilter==nil)
            }
            m.navigate(Request(page:.gaps,folder:id("Work"),search:"Changed",coverageFilter:.changed))
            settle()
            precondition(m.rows==[id("Changed")])
            m.navigate(Request(page:.gaps,folder:id("Camera"),coverageFilter:.cloud));settle()
            precondition(m.rows==[id("Online")])
            m.focusRow=m.rows.first
            try capture("coverage-scoped")
            m.go(.folder);settle();m.focusRow=id("Camera")
            try capture("coverage-inspector")
            m.classic=true;m.go(.gaps);settle()
            try capture("coverage-classic")
            m.classic=false
            m.start(index.root,recheck:true);settle()
            precondition(m.storage?.issues==0 && m.req.page == .gaps)
            print("PASS • saved coverage partitions, technical reason, inaccessible size, scoped filtering, all categories, both designs and recovery")
            return
        }
        if chosen.contains("phase2") {
            func idle(){
                let deadline=Date().addingTimeInterval(18)
                while (m.busy || m.running || m.enriching) && Date()<deadline {
                    RunLoop.current.run(until:Date().addingTimeInterval(0.025))
                }
                precondition(!m.running && !m.busy)
            }
            let initialStyle=m.classic
            defer{m.classic=initialStyle}
            m.classic=false
            for p in ToolCatalog.items {
                m.go(p);idle()
                precondition(m.managerVisible && m.compactRail && m.req.page==p)
                if !chosen.contains("quick"){try capture("tool-"+String(describing:p))}
            }
            print("PASS • 32 manager routes including read-only and no-result views")
            let temp=fm.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent("TidyReview-"+UUID().uuidString)
            try fm.createDirectory(at:temp,withIntermediateDirectories:true)
            defer{try? fm.removeItem(at:temp)}
            let stamp=Date(timeIntervalSinceNow:-60)
            func demo(_ name:String,_ bytes:Int)throws{
                let file=temp.appendingPathComponent(name)
                try fm.createDirectory(at:file.deletingLastPathComponent(),withIntermediateDirectories:true)
                try Data(repeating:33,count:bytes).write(to:file)
            }
            try demo("Exports/Trip/Film.mov",8020)
            try demo("Photos/Album.png",16000)
            try demo("Reports/Budget.txt",900)
            try demo("Protected/.git/config",100)
            try demo("Linked/Audio.wav",2048)
            try fm.createSymbolicLink(atPath:temp.appendingPathComponent("Linked/Alias").path,withDestinationPath:temp.appendingPathComponent("Photos").path)
            try demo("Private/Other.txt",1100)
            try demo("Private/Link.txt",3300)
            try fm.linkItem(at:temp.appendingPathComponent("Private/Link.txt"),to:temp.appendingPathComponent("Private/Name.txt"))
            for f in fm.enumerator(at:temp,includingPropertiesForKeys:nil)!.compactMap({$0 as? URL}) where f.lastPathComponent != "Alias" {
                try fm.setAttributes([.modificationDate:stamp],ofItemAtPath:f.path)
            }
            let scan=Storage(temp.path,ScanControl())!
            m.storage=scan;m.analysis=Insights(scan);m.refreshSummary=nil;m.guarded=[];m.moved=[]
            m.go(.folder);idle()
            func item(_ name:String)->Int {scan.nodes.indices.first{scan.name($0)==name}!}
            let parent=item("Exports"),nested=item("Trip"),file=item("Film.mov"),photo=item("Photos")
            precondition(m.blocked(scan,parent)==nil && scan.verifyTree(parent))
            precondition(m.blocked(scan,0)==nil && m.blocked(scan,item("Protected")) != nil)
            precondition(!scan.verifyTree(0))
            for root in ["/","/System","/Library","/private/tmp","/private/var/tmp",userTemp,home,home+"/Library/Caches",home+"/Desktop",home+"/.ssh/keys",home+"/Library/Application Support/Tidy Native"] {
                precondition(Storage.folderArea(root)==nil,root)
            }
            precondition(Storage.folderArea(home+"/Library/Caches/ExampleRenderer")?.0 == .cache)
            precondition(Storage.folderArea(home+"/Custom/Exports")?.0 == .personal)
            precondition(Storage.folderArea("/private/tmp/mj-pico-generated")?.0 == .scratch)
            let freshDir=URL(fileURLWithPath:scan.path(parent))
            let freshRoot=Storage(freshDir.path,ScanControl())!
            precondition(freshRoot.folderBlock(0)==nil && freshRoot.verifyTree(0))
            let handle=try FileHandle(forReadingFrom:URL(fileURLWithPath:scan.path(file)))
            precondition(m.blocked(scan,file)==nil)
            let usage=FolderUse.issues([scan.path(parent),scan.path(photo),scan.path(file)])
            precondition(usage[scan.path(file)] != nil)
            m.checked=[file];m.presentSelection();idle()
            precondition(m.batchIssues[file]?.contains("In use")==true)
            m.batchOpen=false;m.checked=[]
            precondition(usage[scan.path(parent)]?.contains("In use")==true && usage[scan.path(photo)]==nil)
            try handle.close()
            precondition(FolderUse.decode(Data(),[scan.path(parent)])==nil)
            print("PASS • system and cache roots blocked, manual scan root review, custom locations, live open-file detection")
            precondition(!scan.verifyTree(item("Linked")) && !scan.verifyTree(item("Private")))
            // Simulate flags on generated entries, then restore the fixture before testing moves.
            let flags=UnsafeMutablePointer(mutating:scan.nodes.baseAddress!)
            let hold=[parent,nested,file].map{flags[$0]}
            flags[parent].flags |= UInt8(ST_PART)
            flags[nested].flags |= UInt8(ST_PART | ST_CLOUD)
            flags[file].issue=UInt16(EACCES)
            let partialStats=scan.coverageCounts(parent,includeRoot:false)
            precondition(partialStats[.cloud]==1 && partialStats.direct==1)
            precondition(m.blocked(scan,parent) != nil)
            m.focusRow=parent
            try capture("partial-explained")
            for (k,index) in [parent,nested,file].enumerated(){flags[index]=hold[k]}
            print("PASS • inherited partial counts separate online-only entries from read failures")
            m.protect(scan.path(nested))
            precondition(m.blocked(scan,parent) != nil && m.blocked(scan,file) != nil)
            m.unprotect(scan.path(nested))
            precondition(!m.protectedPath(scan.path(file)))
            m.checkItems([parent,nested,file,photo])
            precondition(m.checked==[parent,photo])
            precondition(m.checkedBytes==scan.nodes[parent].bytes+scan.nodes[photo].bytes)
            m.presentSelection();idle()
            precondition(m.batchOpen && m.batchIssues.isEmpty)
            m.batchOpen=false
            m.checked=[]
            m.navigate(Request(page:.folder,sort:.name),remember:false);idle()
            m.toggleItem(m.rows[0]);m.toggleItem(m.rows[2],range:true)
            precondition(m.checked==Set(m.rows.prefix(3)))
            m.checked=[parent,photo]
            m.toggleDisclosure(parent)
            m.focusRow=parent
            try capture("selected-folders")
            m.open(parent);idle();m.back();idle()
            precondition(m.focusRow==parent && m.req.sort == .name && m.disclosure.contains(parent) && m.checked.count==2)
            m.classic=true
            precondition(!m.compactRail && UserDefaults.standard.bool(forKey:"classicReview61"))
            try capture("classic-folders")
            m.classic=false
            precondition(m.compactRail && m.checked.count==2 && m.focusRow==parent)
            m.searchFiles("Film")
            RunLoop.current.run(until:Date().addingTimeInterval(0.36));idle()
            precondition(m.rows==[file])
            m.focusRow=file;m.go(.review);m.back();idle()
            precondition(m.req.search=="Film" && m.rows==[file] && m.focusRow==file)
            m.showPreview(file)
            precondition(m.viewer.panel?.title.contains("Film.mov")==true)
            m.dismissPreview()
            precondition(m.viewer.panel==nil)
            m.navigate(Request(page:.folder,fileGroup:"Folders"),remember:false);idle()
            precondition(!m.rows.isEmpty && m.rows.allSatisfy{scan.nodes[$0].dir})
            let photos=scan.query(Request(page:.folder,folder:photo,fileGroup:"Photos"),ScanControl())
            precondition(photos.count==1 && scan.name(photos[0])=="Album.png")
            try demo("Exports/Trip/Film.mov",400)
            precondition(!scan.verifyTree(parent))
            m.presentSelection();idle()
            precondition(m.batchIssues[parent] != nil && m.moved.isEmpty)
            m.batchOpen=false
            if chosen.contains("roundtrip") {
                // The only move targets are two folders created in this private fixture.
                precondition(m.storage===scan && scan.root==temp.path && temp.lastPathComponent.hasPrefix("TidyReview-"))
                let two=[item("Photos"),item("Reports")]
                let urls=two.map{URL(fileURLWithPath:scan.path($0))}
                precondition(urls.allSatisfy{$0.deletingLastPathComponent().path==temp.path})
                m.checked=Set(two)
                m.presentSelection();idle()
                precondition(m.batchIssues.isEmpty)
                m.moveConfirmed(two,in:scan)
                idle()
                for url in urls {
                    let receipt=m.receipts.first{$0.original==url.path}!
                    let source=URL(fileURLWithPath:receipt.destination!)
                    precondition(!fm.fileExists(atPath:url.path))
                    try fm.moveItem(at:source,to:url)
                }
                precondition(m.moved==Set(two) && m.checked.isEmpty)
                precondition(m.message==nil && m.moveNotice != nil)
                let solo=temp.appendingPathComponent("Individual.txt")
                try Data("recent test file".utf8).write(to:solo)
                let individual=Storage(temp.path,ScanControl())!
                m.storage=individual;m.moved=[];m.analysis=Insights(individual)
                let id=individual.nodes.indices.first{individual.name($0)=="Individual.txt"}!
                precondition(individual.path(id)==solo.path && m.blocked(individual,id)==nil)
                m.protect(solo.path);precondition(m.blocked(individual,id) != nil);m.unprotect(solo.path)
                m.requestMove(individual,id);precondition(m.trashRequest==id)
                m.trashRequest=nil;m.trash(id);idle()
                precondition(m.message==nil && m.moved.contains(id) && m.moveNotice=="Moved 1 item to Trash")
                let result=m.receipts.first{$0.original==solo.path}!
                try fm.moveItem(at:URL(fileURLWithPath:result.destination!),to:solo)
                precondition(fm.fileExists(atPath:solo.path))
                print("PASS • recent individual file, explicit protection, open-handle rejection, nonblocking move receipt and restore")
                precondition(fm.fileExists(atPath:temp.appendingPathComponent("Photos/Album.png").path))
                m.message=nil
                print("PASS • Finder Trash, two generated folders, nested data, receipts and restore")
            }
            if chosen.contains("mediaQA") {
                let media=URL(fileURLWithPath:fm.currentDirectoryPath).appendingPathComponent("Media")
                for name in ["Photo.png","Sample.mov","Silence.wav"] {
                    try fm.copyItem(at:media.appendingPathComponent(name),to:temp.appendingPathComponent(name))
                }
                let previewIndex=Storage(temp.path,ScanControl())!
                m.storage=previewIndex;m.analysis=Insights(previewIndex);m.moved=[]
                m.navigate(Request(page:.folder,sort:.name),remember:false)
                idle()
                m.focusRow=previewIndex.nodes.indices.first{previewIndex.name($0)=="Photo.png"}!
                try capture("photo-inspector")
                m.togglePreview()
                for name in ["Photo.png","Sample.mov","Silence.wav"] {
                    if name != "Photo.png" {m.stepRow(1,preview:true)}
                    RunLoop.current.run(until:Date().addingTimeInterval(0.55))
                    precondition(m.viewer.panel?.title.hasPrefix(name)==true)
                    precondition(previewIndex.name(m.focusRow!)==name)
                }
                m.togglePreview()
                precondition(m.viewer.panel==nil)
                print("PASS • Quick Look on PNG, MOV and WAV, next file and close")
            }
            print("PASS • persistent classic/light switch, protected descendants, explicit unprotect, symlink and hard-link rejection, selection overlap, Shift range, staged totals, changed nested file, back/search/sort, native Quick Look window")
            return
        }
        if chosen.contains("phase") {
            func idle(){
                let deadline=Date().addingTimeInterval(20)
                while (m.running || m.enriching || m.busy) && Date()<deadline {
                    RunLoop.current.run(until:Date().addingTimeInterval(0.02))
                }
                precondition(!m.running && !m.enriching && !m.busy)
            }
            let modules=Array(Hub.allCases.prefix(8))
            for hub in modules {
                m.go(hub.page)
                idle()
                precondition(!m.compactRail && m.activeHub==hub)
                let old=m.storage
                m.start(base.path,force:true)
                precondition(m.scanning && m.compactRail && m.primaryTitle=="Stop")
                m.performPrimary()
                precondition(m.paused && m.confirmStop)
                m.stopScan()
                idle()
                precondition(m.interrupted && m.storage===old && m.req.page==hub.page && !m.summaryVisible)
                m.start(base.path,force:true)
                m.setPaused(true)
                RunLoop.current.run(until:Date().addingTimeInterval(0.04))
                precondition(m.scanning && m.paused)
                m.setPaused(false)
                idle()
                precondition(m.summaryVisible && m.activeHub==hub && !m.interrupted)
                let index=m.storage!
                let results=m.resultCards(hub,index)
                precondition(!results.isEmpty)
                for fact in results {
                    m.review(fact)
                    idle()
                    precondition(m.req.page==fact.page)
                    m.back()
                    idle()
                    precondition(m.summaryVisible && m.activeHub==hub)
                }
                m.performPrimary()
                idle()
                precondition(m.req.page==m.destination(hub))
                m.back()
                idle()
                precondition(m.summaryVisible && m.activeHub==hub)
                if !chosen.contains("quiet") {
                    let saved=index.issues
                    if hub == .protect {index.issues=3}
                    try capture("summary-"+hub.rawValue)
                    index.issues=saved
                    m.scanOrigin=hub
                    m.scanning=true
                    m.current=base.path+"/Example/Media/Clips/Original.mov"
                    m.scanStep = .reading;m.stepTotal=0;m.visited=12
                    m.counted=nil
                    try capture("working-"+hub.rawValue)
                    if hub == .home {
                        m.scanStep = .analysing;m.counted=ScanMetrics(index)
                        m.stepCount=3;m.stepTotal=index.count
                        precondition(m.stepFraction==Double(3)/Double(index.count))
                        try capture("analysing-home")
                    }
                    m.scanning=false
                }
                print("PHASE PASS",hub.rawValue,"cancel, resume, completion, routes, primary and Back")
            }
            let retained=m.storage
            m.start(base.appendingPathComponent("missing").path,force:true)
            idle()
            precondition(m.storage===retained && m.message != nil && m.summaryVisible)
            m.message=nil
            m.restore(m.recents.first!,automatic:true)
            idle()
            precondition(m.storage?.restored==true)
            m.summary(.home)
            precondition(m.summaryVisible)
            print("PASS • retained results on missing scope, saved scan restored")
            return
        }
        if chosen.contains("copySafety") {
            let temp=fm.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent("TidyCopies-"+UUID().uuidString)
            try fm.createDirectory(at:temp,withIntermediateDirectories:true)
            defer{try? fm.removeItem(at:temp)}
            for (offset,name) in ["Lake.mov","Lake copy.mov","Film/Lake.mov","Lake (2).mov","Other.mov"].enumerated() {
                let url=temp.appendingPathComponent(name)
                try fm.createDirectory(at:url.deletingLastPathComponent(),withIntermediateDirectories:true)
                try Data(repeating:offset==4 ? 27:15,count:1_100_000).write(to:url)
                try fm.setAttributes([.modificationDate:Date(timeIntervalSinceNow:Double(offset)-Double(month*2))],ofItemAtPath:url.path)
            }
            let store=Storage(temp.path,ScanControl())!
            m.storage=store
            m.go(.copies)
            m.compareFiles()
            let deadline=Date().addingTimeInterval(6)
            while m.duplicateRunning && Date()<deadline {RunLoop.current.run(until:Date().addingTimeInterval(0.03))}
            let checked=m.duplicateCheck!
            precondition(checked.results.count==1 && checked.results[0].ids.count==4)
            let ids=checked.results[0].ids
            let ref=ids[0],extra=ids[1],backup=ids[2],locked=ids[3]
            func label(_ id:Int)->CopyAdvice {m.advice(store,id,block:m.blocked(store,id))}
            precondition(label(ref) == .keep && m.blocked(store,ref) != nil)
            precondition(label(extra) == .candidate && m.blocked(store,extra)==nil)
            precondition(label(backup).title=="Review first")
            let other=store.nodes.indices.first{store.name($0)=="Other.mov"}!
            precondition(label(other).title=="Review first")
            m.guarded=[store.path(locked)]
            precondition(label(locked).title=="Move unavailable")
            let prompt=m.trashPrompt(store,extra)
            precondition(prompt.contains(store.path(ref)) && prompt.contains(store.path(extra)))
            try capture("duplicate-safety")
            try Data([1]).write(to:temp.appendingPathComponent("Lake copy.xmp"))
            precondition(label(extra).title=="Review first")
            try fm.removeItem(at:temp.appendingPathComponent("Lake.mov"))
            precondition(label(extra).title=="Move unavailable")
            m.trash(extra)
            precondition(m.moved.isEmpty && fm.fileExists(atPath:store.path(extra)))
            print("PASS • keep, candidate, separate folder, unique file, protection, confirmation, sidecar, vanished reference blocked")
            return
        }
        if chosen.contains("access") {
            let status=m.accessStatus
            let setup=AccessSetup(model:m,status:status)
            let host=NSHostingView(rootView:setup)
            let sheetWindow=NSWindow(contentRect:NSRect(x:0,y:0,width:618,height:560),styleMask:[.borderless],backing:.buffered,defer:false)
            sheetWindow.contentView=host
            for (name,mode,waiting) in [("limited",DirectoryAccess.limited,false),("return",.limited,true),("ready",.readable,false)] {
                status.disk=mode
                status.waiting=waiting
                status.updateNotifications(.authorized)
                status.checkedFolders=mode == .readable
                status.folders=mode == .readable ? .readable:nil
                RunLoop.current.run(until:Date().addingTimeInterval(0.1))
                let area=NSRect(origin:.zero,size:host.fittingSize)
                precondition(area.height<654 && area.width==618)
                sheetWindow.setContentSize(area.size)
                host.frame=area
                host.layoutSubtreeIfNeeded()
                let bit=host.bitmapImageRepForCachingDisplay(in:area)!
                host.cacheDisplay(in:area,to:bit)
                try bit.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:"Shots/setup-"+name+".png"))
                print("PASS • permission layout",name,area.size)
            }
            sheetWindow.contentView=nil
        }
        if chosen.contains("edge") {
            guard let screen=NSScreen.main else{fatalError("Missing test screen")}
            let origin=CGPoint(x:screen.visibleFrame.midX-580,y:screen.visibleFrame.minY+65)
            let window=NSWindow(contentRect:CGRect(origin:origin,size:CGSize(width:1160,height:690)),
                                styleMask:[.titled,.resizable,.fullSizeContentView],backing:.buffered,defer:false)
            window.title="Tidy · Window test"
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent=true
            m.go(.home)
            let host=NSHostingView(rootView:MainView(m:m).tint(accent).environment(\.colorScheme,.dark))
            window.contentView=host
            window.orderFront(nil)
            func layout(){
                host.layoutSubtreeIfNeeded()
                RunLoop.current.run(until:Date().addingTimeInterval(0.28))
            }
            func checkEdge(){
                layout()
                guard let button=window.childWindows?.first(where:{$0 is NSPanel}) else{fatalError("Missing edge button")}
                let panel=window.convertToScreen(host.convert(host.bounds,to:nil))
                precondition(abs(window.frame.minY-panel.minY)<1)
                precondition(abs(button.frame.midY-panel.minY-16)<1)
                precondition(abs(button.frame.midX-panel.minX-SceneLayout(size:panel.size).center.x)<=1)
                precondition(button.frame.height==108 && !button.styleMask.contains(.resizable))
            }
            checkEdge()
            window.setFrame(NSRect(x:origin.x+30,y:origin.y+5,width:1100,height:712),display:true)
            checkEdge()
            m.go(.tools);layout()
            precondition((window.childWindows ?? []).isEmpty)
            m.go(.clean);checkEdge()
            window.setContentSize(NSSize(width:970,height:654));layout()
            precondition((window.childWindows ?? []).isEmpty)
            window.orderOut(nil)
            window.contentView=nil
            print("PASS • native panel, moved and resized window, report removal, compact fallback")
        }
        let routes=Hub.allCases.map(\.page)+[.recent,.dashboard,.localFiles,.map,.guarded,.review,.monitor,.memory,.networkSpeed,.growth,.processes,.types,.folder,.gaps,.copies,.renders,.remnants,.users,.big,.dev,.temp,.ai,.installed,.containers,.shared,.online,.sync,.snapshots,.ideas,.bin,.hidden]
        for page in routes {
            m.go(page)
            let end=Date().addingTimeInterval(4)
            while m.busy && Date()<end {RunLoop.current.run(until:Date().addingTimeInterval(0.03))}
            precondition(!m.busy)
            let name=String(describing:page)
            guard chosen.contains(name) || chosen.contains("all") else{continue}
            try capture(name)
        }
        if chosen.contains("cards") {
            m.go(.activity)
            let date=Date()
            let points=(0..<4).map{ n -> Sample in
                let items=[Point(path:"/tmp/Fixture studio/Portfolio",group:"Projects",bytes:Int64(n+1)*1_400_000_000,partial:false),
                           Point(path:"/tmp/mj-pico-fixture",group:"Temp",bytes:Int64(n+1)*165_000_000,partial:false)]
                return Sample(date:date.addingTimeInterval(Double(n-4)*3600),root:dataRoot,total:0,free:0,errors:2,points:items)
            }
            m.history=points
            m.refreshGrowth()
            precondition(m.comparison.lines.filter{$0.hits>1}.count==2)
            try capture("activity-history")
            m.go(.tools)
            m.toolSearch="Codex"
            try capture("tools-search")
            m.toolSearch=""
        }
        if chosen.contains("stress") {
            m.go(.home)
            m.disk=Drive(base.path,String(repeating:"A long drive name ",count:6))
            m.scanning=true
            m.stageLabel="Updating changed folders"
            m.current=base.path+String(repeating:"/long folder with spaces",count:18)+"/video.mov"
            m.visited=5_307_753
            m.refreshReason="Some folders could not be read. Results may be incomplete."
            try capture("long-path")
            m.scanning=false
            m.go(.changes)
            try capture("contrast")
        }
        if chosen.contains("scan") || chosen.contains("all") {
            m.go(.home)
            m.storage=nil
            m.lastScan=nil
            m.trail=[]
            try capture("scan")
            if chosen.contains("cards") {
                m.go(.tools)
                try capture("tools-empty")
            }
        }
        func capture(_ name:String) throws {
            let compact=chosen.contains("compact")
            let wide=chosen.contains("wide")
            let w=compact ? 970:wide ? 1512:1200,h=compact ? 654:wide ? 982:720
            let frame=NSRect(x:0,y:0,width:w,height:h)
            let window=MotionWindow(contentRect:frame,styleMask:[.borderless],backing:.buffered,defer:false)
            let host=NSHostingView(rootView:MainView(m:m).tint(accent).environment(\.colorScheme,.dark).frame(width:CGFloat(w),height:CGFloat(h)))
            window.appearance=name=="contrast" ? NSAppearance(named:.accessibilityHighContrastDarkAqua):app.appearance;window.contentView=host
            host.frame=frame;host.layoutSubtreeIfNeeded()
            RunLoop.current.run(until:Date().addingTimeInterval(0.65))
            func artwork(_ root:NSView)->RenderSurface? {
                if let surface=root as? RenderSurface {return surface}
                for child in root.subviews {if let result=artwork(child){return result}}
                return nil
            }
            if m.scanning && m.activeHub != .home {
                guard let view=artwork(host) else{fatalError("Missing scan illustration")}
                precondition(!view.followsPointer && !view.pending && view.currentPose == .center)
                print("PASS • no motion or tracking while scanning")
            }
            if chosen.contains("sweep"),!m.running,m.req.page.isHero,Viewpoint.supports(m.activeHub),
               !ProcessInfo.processInfo.isLowPowerModeEnabled,
               ProcessInfo.processInfo.thermalState.rawValue < ProcessInfo.ThermalState.serious.rawValue,
               !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                guard let view=artwork(host),view.followsPointer else{fatalError("Missing tracking area "+name)}
                precondition(host.trackingAreas.contains{$0.owner as? RenderSurface === view})
                let before=view.updates,frames=view.blendedFrames
                for i in 0...60 {
                    let f=CGFloat(i)/60
                    // Pass a local event directly to the test view. Never post to the system.
                    let point=NSPoint(x:CGFloat(w)*f,y:CGFloat(h)*f)
                    let event=NSEvent.mouseEvent(with:.mouseMoved,location:point,modifierFlags:[],
                        timestamp:CACurrentMediaTime(),windowNumber:window.windowNumber,context:nil,
                        eventNumber:i,clickCount:0,pressure:0)!
                    view.mouseMoved(with:event)
                    RunLoop.current.run(until:Date().addingTimeInterval(i==0 || i==60 ? 0.28:0.016))
                    if i==0 {precondition(view.currentPose==Viewpoint(x:-4,y:-3))}
                }
                precondition(view.currentPose==Viewpoint(x:4,y:3) && !view.pending)
                print("Measured",name,"updates",view.updates-before,"frames",view.blendedFrames-frames)
                precondition(view.blendedFrames-frames>20)
                print("PASS •",name,"hosted sweep, input samples 61, artwork updates",view.updates-before,"Metal frames",view.blendedFrames-frames)
                let exit=NSEvent.enterExitEvent(with:.mouseExited,location:.zero,modifierFlags:[],
                    timestamp:CACurrentMediaTime(),windowNumber:window.windowNumber,context:nil,
                    eventNumber:62,trackingNumber:0,userData:nil)!
                view.mouseExited(with:exit)
                RunLoop.current.run(until:Date().addingTimeInterval(0.30))
                precondition(view.currentPose == .center && !view.pending)
            }
            // AppKit cacheDisplay does not composite a CAMetalLayer. Return
            // to the neutral Blender view before saving the static snapshot.
            if let view=artwork(host),view.followsPointer,view.lastBlend != .zero {
                view.pointer(nil)
                RunLoop.current.run(until:Date().addingTimeInterval(0.33))
            }
            let bitmap=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:w,pixelsHigh:h,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
            bitmap.size=frame.size
            host.cacheDisplay(in:frame,to:bitmap)
            if m.req.page.isHero && !compact && !m.summaryVisible {
                // The entire main window must be filled right to its actual resize edge.
                let center=Int(SceneLayout(size:frame.size).center.x)
                precondition(bitmap.colorAt(x:center,y:h-20)!.alphaComponent>0.95)
                precondition(bitmap.colorAt(x:center+130,y:h-1)!.alphaComponent>0.95)
            }
            try bitmap.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:"Shots/"+(compact ? "small-":wide ? "wide-":"")+name+".png"))
            print(name)
            window.contentView=nil
        }
        print("PASS • report navigation completed")
    }
}
