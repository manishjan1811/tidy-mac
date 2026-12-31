import AppKit
import SwiftUI

struct MemoryStats {
    let raw:TidyMemory
    var used:UInt64 {min(raw.total,raw.app+raw.wired+raw.compressed)}
    var percent:Int {raw.total>0 ? Int((100*Double(used)/Double(raw.total)).rounded()):0}
    var pressure:String {
        switch raw.pressure {case 1:return "Normal"; case 2:return "Warning"; case 4:return "Critical"; default:return "Unavailable"}
    }
    static func read()->MemoryStats? {
        var sample=TidyMemory()
        guard tidy_memory(&sample) else{return nil}
        return Self(raw:sample)
    }
    static func format(_ bytes:UInt64)->String {
        bytes >= 1_073_741_824 ? String(format:"%.2f GiB",Double(bytes)/1073741824) : String(format:"%.1f MiB",Double(bytes)/1048576)
    }
}

struct MemoryApp:Identifiable {
    let id:pid_t
    let name:String
    let launch:Date?
    let url:URL?
    let bundle:String?
    let bytes:UInt64
    let hidden:Bool
    let active:Bool

    init?(_ app:NSRunningApplication) {
        guard app.activationPolicy == .regular,!app.isTerminated else{return nil}
        let pid=app.processIdentifier
        let usage=tidy_footprint(pid)
        guard usage>0 else{return nil}
        id=pid;name=app.localizedName ?? "Application"
        url=app.bundleURL?.resolvingSymlinksInPath()
        launch=app.launchDate;bundle=app.bundleIdentifier
        bytes=usage;hidden=app.isHidden;active=app.isActive
    }
    static func eligible(_ pid:pid_t,_ identifier:String?,_ path:String?,_ launch:Date?,active:Bool)->Bool {
        guard !active,pid>1,pid != getpid(),launch != nil,let identifier,!identifier.isEmpty,
              identifier != "local.manish.Tidy",!identifier.hasPrefix("com.apple."),
              let path,path.hasSuffix(".app"),!path.contains("/Contents/"),
              path.hasPrefix("/Applications/") || path.hasPrefix(home+"/Applications/") else{return false}
        return true
    }
    var canQuit:Bool {Self.eligible(id,bundle,url?.path,launch,active:active)}
    func current()->NSRunningApplication? {
        guard canQuit,let app=NSRunningApplication(processIdentifier:id),
              app.activationPolicy == .regular,!app.isTerminated,!app.isActive,
              app.launchDate==launch,app.bundleIdentifier==bundle,
              app.bundleURL?.resolvingSymlinksInPath()==url,tidy_footprint(id)>0 else{return nil}
        return app
    }
}

@MainActor final class MemoryMonitor:ObservableObject {
    static let shared=MemoryMonitor()
    @Published private(set) var stats:MemoryStats?
    @Published private(set) var apps=[MemoryApp]()
    @Published private(set) var own:UInt64=0
    @Published private(set) var samples=[Int]()
    @Published private(set) var updated:Date?
    @Published var query=""
    @Published var pendingApp:MemoryApp?
    @Published var confirmRelease=false
    @Published var notice=""
    @Published var showAll=false
    private var viewers=Set<UUID>()
    private var menu=false
    private var timer:Timer?
    private var inactive=false
    private var ticks=0
    private var tokens=[NSObjectProtocol]()
    private let center=NSWorkspace.shared.notificationCenter
    private var listening:Bool { menu || !viewers.isEmpty }
    var sampling:Bool { timer != nil }
    private init() {
        for (event,paused) in [(NSWorkspace.screensDidSleepNotification,true),(NSWorkspace.screensDidWakeNotification,false)] {
            tokens.append(center.addObserver(forName:event,object:nil,queue:.main){[weak self] _ in
                Task { @MainActor in self?.inactive=paused;self?.configure() }
            })
        }
    }
    func menuEnabled(_ flag:Bool) {
        guard flag != menu else{return}
        menu=flag;configure()
    }
    func show(_ token:UUID,_ visible:Bool) {
        if visible {viewers.insert(token)} else {viewers.remove(token)}
        configure()
    }
    func shutdown() {timer?.invalidate();timer=nil}
    private func configure(){
        shutdown()
        if viewers.isEmpty {apps=[];samples=[]}
        guard !inactive,listening else{return}
        refresh()
        let seconds:TimeInterval=viewers.isEmpty ? 5:2
        let t=Timer(timeInterval:seconds,repeats:true){ [weak self] _ in
            Task { @MainActor in
                guard let self,self.listening,!self.inactive else{return}
                self.ticks+=1
                self.refresh(includeApps:self.ticks%3==0)
            }
        }
        t.tolerance=seconds*0.1
        RunLoop.main.add(t,forMode:.common)
        timer=t
    }
    func refresh(includeApps:Bool=true) {
        let new=MemoryStats.read()
        let detailed = !viewers.isEmpty
        if detailed || new?.percent != stats?.percent {stats=new}
        guard detailed else{return}
        own=tidy_footprint(getpid())
        updated=Date()
        if let new {
            samples.append(new.percent)
            if samples.count>30 {samples.removeFirst(samples.count-30)}
        }
        if includeApps && !AccessStatus.fixture {
            apps=NSWorkspace.shared.runningApplications.compactMap(MemoryApp.init).sorted{$0.bytes>$1.bytes}
        }
    }
    func quit(_ choice:MemoryApp) {
        guard let app=choice.current() else {notice="App changed or no longer eligible. Refresh the list."; refresh();return}
        guard app.terminate() else {notice="Quit was declined. Save your work and use the app’s Quit menu.";return}
        notice="Quit requested. Check \(choice.name) for a save prompt."
        Task { @MainActor in
            try? await Task.sleep(for:.seconds(2))
            if app.isTerminated {self.notice="\(choice.name) closed."}
            self.refresh()
        }
    }
}

extension StateModel {
    var releaseBlock:String? {
        guard let s=storage else{return parkedScope == nil ? "No scan is loaded.":"Scan released. The saved copy remains on disk."}
        if running || enriching || busy || batchOpen || trashRequest != nil || selected != nil || viewer.panel != nil || accessPresented || deferredFinish != nil {
            return "Finish the current task or close the preview first."
        }
        if !checked.isEmpty || duplicateCheck != nil || !protectedCopy.isEmpty || stale {
            return "Keep this scan while selections, duplicate results or file changes are pending."
        }
        guard cacheOn,cacheWarning.isEmpty,let time=lastScan,
              recents.contains(where:{$0.root==s.root && $0.time==time && $0.count==s.count}) else {
            return "The current scan has no matching saved copy. Keeping it in memory."
        }
        return nil
    }

    @discardableResult func releaseScan(automatic:Bool)->Bool {
        guard releaseBlock==nil,let s=storage,let time=lastScan,
              RecentIndex.list().contains(where:{$0.root==s.root && $0.time==time && $0.count==s.count}) else {return false}
        if automatic {
            guard req.page.isHero,!req.summary,trail.isEmpty,typed.isEmpty,focusRow==nil else{return false}
        } else {
            guard req.page == .memory else{return false}
            // Older folder offsets cannot be applied to a subsequently updated index.
            trail.removeAll{$0.page.needsIndex || $0.summary}
        }
        queryControl?.stop();queryControl=nil
        parkedScope=s.root
        rows=[];analysis=nil;storage=nil
        refreshSummary=nil;lastScan=nil
        Atelier.releaseImages()
        return true
    }

    func resumeReleasedScan() {
        guard let scope=parkedScope,storage==nil,!running else{return}
        guard cacheOn,let slot=recents.first(where:{$0.root==scope}) else {parkedScope=nil;return}
        parkedScope=nil
        restore(slot,automatic:true)
    }

    func scheduleRelease() {
        releaseWork?.cancel();releaseWork=nil
        guard !AccessStatus.fixture,storage != nil else{return}
        let work=DispatchWorkItem{ [weak self] in
            guard let self,UserDefaults.standard.object(forKey:"idleRelease75") as? Bool ?? true,
                  NSApp.isHidden || !NSApp.windows.contains(where:{$0.canBecomeMain && $0.isVisible && !$0.isMiniaturized}) else{return}
            self.releaseScan(automatic:true)
        }
        releaseWork=work
        DispatchQueue.main.asyncAfter(deadline:.now()+90,execute:work)
    }
    func cancelRelease() {
        releaseWork?.cancel();releaseWork=nil
        if req.page.isHero {resumeReleasedScan()}
    }
}
