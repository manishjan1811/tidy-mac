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
    let start:UInt64
    let url:URL?
    let bundle:String?
    let bytes:UInt64
    let hidden:Bool
    let active:Bool
    let accessory:Bool

    init?(_ app:NSRunningApplication) {
        guard app.activationPolicy == .regular || app.activationPolicy == .accessory,
              !app.isTerminated else{return nil}
        let pid=app.processIdentifier
        let stamp=tidy_process_start(pid)
        let usage=tidy_footprint(pid)
        guard usage>0,stamp != 0,stamp==tidy_process_start(pid) else{return nil}
        id=pid;name=app.localizedName ?? "Application"
        url=app.bundleURL?.resolvingSymlinksInPath()
        start=stamp;bundle=app.bundleIdentifier
        bytes=usage;hidden=app.isHidden;active=app.isActive
        accessory=app.activationPolicy == .accessory
    }

    static func blocked(_ pid:pid_t,_ identifier:String?,_ path:String?,_ start:UInt64,active:Bool,accessory:Bool)->String? {
        guard pid>1,pid != getpid(),identifier != "local.manish.Tidy" else{return "Tidy or system process"}
        guard let identifier,!identifier.isEmpty,let path,path.hasSuffix(".app"),start>0 else{return "Unverified app identity"}
        if identifier=="com.apple.finder" {return "Finder manages the desktop"}
        if identifier=="com.apple.systempreferences" || identifier=="com.apple.SystemSettings" {return "System Settings is protected"}
        if path.contains("/Contents/") || path.contains("/Helpers/") || path.contains("/Library/LoginItems/") {return "Helper · quit the parent app"}
        if path.hasPrefix("/System/Applications/") {
            guard !accessory,identifier.hasPrefix("com.apple.") else{return "System service"}
        } else if path.hasPrefix("/System/") || path.hasPrefix("/usr/") || path.hasPrefix("/Library/") || path.hasPrefix("/private/") {
            return "System-managed location"
        } else if accessory && identifier.hasPrefix("com.apple.") {return "macOS background service"}
        if active {return "Active at scan · rescan in Tidy"}
        return nil
    }
    var reason:String? {Self.blocked(id,bundle,url?.path,start,active:active,accessory:accessory)}
    func current()->NSRunningApplication? {
        guard reason==nil,let app=NSRunningApplication(processIdentifier:id),
              !app.isTerminated,!app.isActive,
              app.activationPolicy == (accessory ? .accessory:.regular),
              app.bundleIdentifier==bundle,app.bundleURL?.resolvingSymlinksInPath()==url,
              start==tidy_process_start(id) else{return nil}
        return app
    }
}

struct MemoryAction {
    let app:MemoryApp
    let force:Bool
}

@MainActor final class MemoryMonitor:ObservableObject {
    static let shared=MemoryMonitor()
    @Published private(set) var stats:MemoryStats?
    @Published private(set) var apps=[MemoryApp]()
    @Published private(set) var own:UInt64=0
    @Published private(set) var samples=[Int]()
    @Published private(set) var updated:Date?
    @Published var query=""
    @Published var pending:MemoryAction?
    @Published var confirmRelease=false
    @Published var notice=""
    @Published var showAll=false
    private init() {}

    // No polling, background wakeups or implicit scans on window activation.
    func scan() {
        guard pending==nil,!confirmRelease else{return}
        notice=""
        stats=MemoryStats.read()
        own=tidy_footprint(getpid())
        if let stats {
            samples.append(stats.percent)
            if samples.count>30 {samples.removeFirst(samples.count-30)}
        }
        apps=AccessStatus.fixture ? [] : NSWorkspace.shared.runningApplications.compactMap(MemoryApp.init).sorted{$0.bytes>$1.bytes}
        updated=Date()
    }

    func perform(_ request:MemoryAction) {
        let choice=request.app
        guard let app=choice.current() else {notice="App changed or no longer eligible. Scan RAM again.";return}
        let accepted=request.force ? app.forceTerminate():app.terminate()
        guard accepted else {notice="macOS declined the request for \(choice.name).";return}
        let stamp=updated
        notice=request.force ? "Force quit requested for \(choice.name)." : "Quit requested. Check \(choice.name) for a save prompt."
        Task { @MainActor in
            try? await Task.sleep(for:.seconds(2))
            guard self.updated==stamp else{return}
            if app.isTerminated {
                self.apps.removeAll{$0.id==choice.id && $0.start==choice.start}
                self.notice="\(choice.name) closed. Scan RAM again for updated totals."
            } else if request.force {self.notice="\(choice.name) is still running. Check Activity Monitor."}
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
