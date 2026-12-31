import SwiftUI
import AppKit
import UserNotifications

final class StateModel: ObservableObject {
    private let migration = AppMigration.run()
    let watch=ProcessWatch()
    let keyboard=ListKeyboard()
    let viewer=QuickViewer()
    weak var listWindow:NSWindow?
    @Published var focusRow:Int?
    @Published var cacheOn=UserDefaults.standard.object(forKey:"restoreResults") as? Bool ?? true
    @Published var recents=RecentIndex.list()
    @Published var askClear=false
    @Published var savingIndex=false
    let accessStatus=AccessStatus()
    @Published var accessPresented=false
    private var didCheckSetup=false
    func offerSetup(){
        guard !didCheckSetup,!AccessStatus.fixture else{return}
        didCheckSetup=true
        accessStatus.start { [weak self] decision in
            guard let self,!self.scanning,self.selected==nil else{return}
            if decision == .intro {self.accessPresented=true}
            if CommandLine.arguments.contains("--access-reopened"){
                NSApp.activate(ignoringOtherApps:true)
                NSApp.windows.first(where:{$0.canBecomeMain})?.makeKeyAndOrderFront(nil)
            }
        }
    }
    @Published var restoring=false
    // Reading the previous index must not replace the launch artwork or
    // suspend the display link. A live scan and a pending move still do.
    var suspendArtwork:Bool {scanning || background || duplicateRunning || comparingCopy || cacheBusy || checkingBatch}
    private var historyLoading=false
    private var pendingReadings=[Sample]()
    @Published var moveNotice:String?
    private var noticeExpiry:DispatchWorkItem?
    func notifyMove(_ count:Int){
        noticeExpiry?.cancel()
        moveNotice=count==1 ? "Moved 1 item to Trash":"Moved "+countText(count)+" items to Trash"
        let expiry=DispatchWorkItem{[weak self] in self?.moveNotice=nil}
        noticeExpiry=expiry
        DispatchQueue.main.asyncAfter(deadline:.now()+4,execute:expiry)
    }
    func stopForQuit(){
        releaseWork?.cancel();releaseWork=nil
        timer?.invalidate();timer=nil
        watch.stopForQuit()
        scanControl?.stop();restoreControl?.stop();queryControl?.stop()
        worker?.stop();duplicateControl?.stop()
        searchWork?.cancel();noticeExpiry?.cancel();dismissPreview()
    }
    @Published var enriching=false
    @Published var cacheWarning=""
    @Published var refreshSummary:RefreshSummary?
    @Published var lastRefresh:RefreshSummary?=UserDefaults.standard.data(forKey:"lastUpdate52").flatMap{try? JSONDecoder().decode(RefreshSummary.self,from:$0)}
    @Published var stageLabel="Scanning…"
    @Published var refreshReason=""
    @Published var incremental=UserDefaults.standard.object(forKey:"incremental52") as? Bool ?? true
    func logRefresh(_ summary:RefreshSummary){
        lastRefresh=summary
        if let data=try? JSONEncoder().encode(summary){UserDefaults.standard.set(data,forKey:"lastUpdate52")}
    }
    var restoreControl:ScanControl?
    let indexQueue=DispatchQueue(label:"local.tidy.savedindex",qos:.utility)
    @Published var toolSearch=""
    @Published var trashRequest:Int?
    @Published var favourites=Set(UserDefaults.standard.stringArray(forKey:"favouriteTools61") ?? [])
    func toggleFavourite(_ page:Page) {
        if favourites.contains(page.rawValue) {favourites.remove(page.rawValue)}
        else {favourites.insert(page.rawValue)}
        UserDefaults.standard.set(Array(favourites),forKey:"favouriteTools61")
    }
    func requestMove(_ s:Storage,_ item:Int){
        guard storage===s,!running else{return}
        dismissPreview()
        if blocked(s,item) != nil {selected=item;return}
        trashRequest=item
    }
    @Published var basket=UserDefaults.standard.stringArray(forKey:"tidy.review") ?? []
    @Published var guarded=UserDefaults.standard.stringArray(forKey:"tidy.keep") ?? []
    @Published var scanOrigin=Hub.home
    private var lastHubChange:TimeInterval = -10
    private(set) var rapidNavigation=false
    private(set) var travel:CGFloat=1
    @Published var lastScan:Date?
    @Published var receipts=TrashReceipt.load()
    @Published var mapMode="Tiles"
    @Published var drives=Drive.all()
    @Published var disk=Drive(dataRoot,"Mac • Data")
    @Published var checked=Set<Int>()
    @Published var disclosure=Set<Int>()
    @Published var batchOpen=false
    @Published var batchIssues=[Int:String]()
    @Published var checkingBatch=false
    @Published var inspectorOpen=true
    @Published var categoriesOpen=true
    @Published var duplicateSearch=""
    @Published var duplicateSort="Size"
    @Published var duplicateFocus:Int?
    @Published var duplicateShow="All"
    @Published var onlyChecked=false
    @Published var trailCursor=[Request:ReviewPosition]()
    @Published var managerSearch=""
    @Published var categoryQuery=""
    @Published var savedSort="Recent"
    var anchor:Int?
    var searchWork:DispatchWorkItem?
    @Published var parkedScope:String?
    var releaseWork:DispatchWorkItem?
    @Published var storage:Storage? {
        didSet {
            if storage != nil {parkedScope=nil}
            if oldValue !== storage {
                clearReviewState()
            }
        }
    }
    @Published var scanning=false
    @Published var scanPath=""
    @Published var scanStep=ScanStep.reading
    @Published var stepCount=0
    @Published var counted:ScanMetrics?
    @Published var stepTotal=0
    @Published var paused=false
    @Published var confirmStop=false
    @Published var interrupted=false
    var retryFull=false
    var deferredFinish:(()->Void)?
    var summaryVisible:Bool {!scanning && req.page.isHero && req.summary && storage != nil}
    @Published var classic=UserDefaults.standard.bool(forKey:"classicReview61") {
        didSet {
            UserDefaults.standard.set(classic,forKey:"classicReview61")
            dismissPreview()
        }
    }
    var compactRail:Bool {scanning || summaryVisible || (managerVisible && !classic)}
    var stepFraction:Double? {stepTotal>0 ? min(1,Double(stepCount)/Double(stepTotal)):nil}
    func setPaused(_ on:Bool) {
        guard scanning else{return}
        paused=on;scanControl?.pause(on)
        if !on {let finish=deferredFinish;deferredFinish=nil;finish?()}
    }
    func stopScan(){
        confirmStop=false
        scanControl?.stop()
        setPaused(false)
    }
    func summary(_ hub:Hub){
        guard !scanning,hub.page.isHero,storage != nil else{return}
        navigate(Request(page:hub.page,summary:true))
    }
    func selectHub(_ hub:Hub){
        if summaryVisible && hub.page.isHero {summary(hub)}
        else {go(hub.page)}
    }
    @Published var busy=false
    @Published var visited=0
    @Published var current=""
    @Published var req=Request(page:.home)
    @Published var trail=[Request]()
    @Published var rows=[Int]()
    @Published var offset=0 {didSet{if oldValue != offset{focusRow=nil}}}
    @Published var typed=""
    @Published var previewURL:URL?
    @Published var selected:Int? {didSet{if oldValue != selected{previewURL=nil;confirm=false}}}
    @Published var message:String?
    @Published var confirm=false
    @Published var moved=Set<Int>()
    var stale:Bool {!moved.isEmpty}
    @Published var change:Int64?
    var scanControl:ScanControl?
    var queryControl:ScanControl?
    let pageSize=80
    @Published var analysis:Insights?
    @Published var history=[Sample]()
    @Published var comparison=Comparison([],days:7)
    var growthDeltas=[String:Int64]()
    @Published var days=7
    @Published var group="All"
    @Published var growthSort="Net growth"
    @Published var growthSearch=""
    @Published var growthLimit=50
    @Published var expandedPath:String?
    @Published var pins=Set(UserDefaults.standard.stringArray(forKey:"pins") ?? [])
    @Published var free=Drive(dataRoot,"Mac").free
    @Published var interval=UserDefaults.standard.object(forKey:"hours") as? Int ?? 3
    @Published var warningGB=UserDefaults.standard.object(forKey:"warningGB") as? Int ?? 20
    @Published var alerts=UserDefaults.standard.bool(forKey:"alerts")
    @Published var background=false
    @Published var bgCount=0
    @Published var autoError=""
    @Published var duplicateCheck:DuplicateCheck?
    @Published var duplicateRunning=false
    @Published var duplicateType="All files"
    @Published var duplicateMin:Int64=1_000_000
    @Published var duplicateStatus=""
    @Published var duplicateLimit=25
    @Published var comparingCopy=false
    @Published var snapshotText=""
    @Published var snapshotPath=dataRoot
    @Published var dockerText=""
    @Published var reportURL:URL?
    @Published var mapLimit=12
    @Published var cacheBusy=false
    var worker:ScanControl?
    var duplicateControl:ScanControl?
    var timer:Timer?
    var lastAttempt=Date.distantPast
    var historyError=false
    var copyStamps=[Int:CopyStamp]()
    var protectedCopy=[Int:Int]() {
        didSet {if protectedCopy.isEmpty {copyStamps.removeAll()}}
    }
    func registerCopies(_ check:DuplicateCheck) {
        // Keep prior reference locks even if another file type filter splits a group.
        for group in check.results {
            for i in group.ids {
                if protectedCopy[i] != i {protectedCopy[i]=group.id}
                copyStamps[i]=check.stamps[i]
            }
        }
        duplicateCheck=check
    }
    func duplicateBlock(_ s:Storage,_ i:Int)->String? {
        guard let keeper=protectedCopy[i] else{return nil}
        if keeper==i {return "Tidy keeps this reference copy for the current scan."}
        guard !moved.contains(keeper),let ref=copyStamps[keeper],let file=copyStamps[i],
              (try? DuplicateCheck.stamp(s,keeper))==ref,(try? DuplicateCheck.stamp(s,i))==file else {
            return "One copy changed or is unavailable. Refresh the scan and compare again."
        }
        return nil
    }
    var running:Bool {checkingBatch || restoring || savingIndex || scanning || background || duplicateRunning || comparingCopy || cacheBusy}
    var moveWait:String? {
        if restoring {return "Opening your saved scan…"}
        if savingIndex {return "Saving the current scan…"}
        if background || scanning {return "Wait for the storage scan to finish."}
        if duplicateRunning || comparingCopy {return "Comparing file contents…"}
        if cacheBusy || checkingBatch {return "Checking the current selection…"}
        return nil
    }
    init(){
        if let migration {autoError=migration}
        if !AccessStatus.fixture {
            historyLoading=true
            let window=days
            DispatchQueue.global(qos:.utility).async{[weak self] in
                do {
                    let journal=Journal()
                    let samples=try journal.load().map{$0.withTempFamilies()}
                    let comparison=Comparison(samples,days:window)
                    let report=try journal.report(samples,reuseIfCurrent:true)
                    DispatchQueue.main.async{[weak self] in
                        guard let self else{return}
                        self.history=samples
                        if self.days==window {self.applyComparison(comparison)} else {self.refreshGrowth()}
                        self.reportURL=report
                        self.historyLoading=false
                        let queued=self.pendingReadings
                        self.pendingReadings=[]
                        for sample in queued {self.record(sample)}
                    }
                }catch{
                    DispatchQueue.main.async{[weak self] in
                        self?.historyLoading=false;self?.historyError=true
                        self?.autoError=error.localizedDescription
                    }
                }
            }
        }
        if CommandLine.arguments.contains("--rebuild-index") {
            DispatchQueue.main.async { self.start(dataRoot,then:.dashboard,force:true) }
        } else if CommandLine.arguments.contains("--initial-mac-scan") && recents.isEmpty {
            DispatchQueue.main.async { self.start(dataRoot,then:.dashboard) }
        } else if !CommandLine.arguments.contains("--tidy-login") { loadLast() }
        timer=Timer.scheduledTimer(withTimeInterval:60,repeats:true){ [weak self] _ in self?.tick() }
        timer?.tolerance=6
    }

    var title:String {
        if let k=req.kind {return groups[k]}
        if let owner=req.owner {return username(owner)}
        if req.page == .folder && req.folder != 0 {return storage?.name(req.folder) ?? "Explorer"}
        return req.page.rawValue
    }
    func username(_ uid:UInt32)->String {
        if let entry=getpwuid(uid) {return String(cString:entry.pointee.pw_name)}
        return "UID \(uid)"
    }
    func choose(){
        let p=NSOpenPanel()
        p.canChooseFiles=false;p.canChooseDirectories=true;p.allowsMultipleSelection=false
        p.showsHiddenFiles=true;p.prompt="Scan folder"
        if p.runModal() == .OK, let u=p.url {
            let path=u.resolvingSymlinksInPath().path
            start(path=="/" ? dataRoot:path)
        }
    }
    func start(_ path:String,then target:Page?=nil,force:Bool=false,recheck:Bool=false){
        guard !running,selected==nil,!batchOpen else{message="Wait for the active task or stop it first.";return}
        dismissPreview();focusRow=nil;restoreControl?.stop();restoreControl=nil;enriching=false
        let origin=req.page
        let targetPage=self.destination(origin.hub)
        let destination=target ?? (origin.needsIndex ? origin : (origin.isHero && targetPage.needsIndex ? targetPage : Page.dashboard))
        let same=storage?.root==path
        let oldRequest=req
        let parts=same ? (storage?.components(req.folder) ?? []):[]
        let slot=cacheOn ? recents.first{$0.root==path}:nil
        let useMemory=same && (slot?.time ?? .distantPast) <= (lastScan ?? .distantPast)
        let currentIndex=useMemory ? storage:nil
        let previousInsights=useMemory ? analysis:nil
        let full=force || !incremental
        scanOrigin=origin.isHero ? origin.hub : (origin.hub.page.isHero ? origin.hub:.home)
        counted=nil;retryFull=full;scanPath=path;scanStep = .reading;stepCount=0;stepTotal=0
        paused=false;confirmStop=false;interrupted=false;deferredFinish=nil
        if path==dataRoot {lastAttempt=Date()}
        queryControl?.stop();queryControl=nil;busy=false
        visited=0;current=path
        refreshReason=""
        stageLabel=full || (slot==nil && currentIndex==nil) ? "Full scan…":"Checking changes…"
        if recheck && !full {stageLabel="Rechecking skipped paths…"}
        scanning=true
        let c=ScanControl()
        scanControl=c
        // One scan worker emits thousands of callbacks on large drives.
        // Throttle only view updates, leaving all cancellation checkpoints active.
        var lastPathUpdate:TimeInterval = -1
        c.report={ [weak self,weak c] n,p in
            let now=ProcessInfo.processInfo.systemUptime
            guard now-lastPathUpdate>=0.10 else{return}
            lastPathUpdate=now
            DispatchQueue.main.async {
                guard let self,let c,self.scanControl===c else{return}
                self.visited=n;self.current=normalPath(p)
            }
        }
        c.counted={ [weak self,weak c] metrics in
            DispatchQueue.main.async {
                guard let self,let c,self.scanControl===c else{return}
                self.counted=metrics
            }
        }
        c.progress={ [weak self,weak c] analysing,n,total in
            DispatchQueue.main.async {
                guard let self,let c,self.scanControl===c else{return}
                self.scanStep=analysing ? .analysing:.indexing
                self.stepCount=n;self.stepTotal=total
            }
        }
        let watched=pins
        DispatchQueue.global(qos:.userInitiated).async {
            let base=full ? nil : currentIndex ?? slot?.read(c)
            let outcome=Storage.measure(path,base:base,control:c,force:full,recheck:recheck){reason in
                DispatchQueue.main.async {
                    guard self.scanControl===c else{return}
                    self.stageLabel="Full scan…";self.refreshReason=reason
                }
            }
            let insights=outcome.flatMap{result->Insights? in
                if c.cancelled {return nil}
                c.counted?(ScanMetrics(result.storage))
                if result.unchanged,let previousInsights{return previousInsights}
                return Insights(result.storage,pins:watched,control:c)
            }
            let finish:()->Void = {
                guard self.scanControl===c else{return}
                self.scanControl=nil;self.scanning=false
                guard !c.cancelled else{
                    self.interrupted=true
                    self.navigate(oldRequest,remember:false)
                    return
                }
                guard let outcome,let insights,outcome.storage.nodes[0].issue==0 else{
                    if let failed=outcome?.storage,failed.nodes[0].issue != 0 {
                        self.message=failed.coverageKind(0).reason+" Previous results were kept. "+failed.technicalDetail(0)
                    }else{
                        self.message=self.refreshReason.nonempty ?? "Could not read this location. Previous results were retained. Check permissions or reconnect the drive."
                    }
                    self.navigate(oldRequest,remember:false);return
                }
                let index=outcome.storage,report=outcome.report
                if !outcome.unchanged || self.storage !== index {
                    self.duplicateCheck=nil;self.duplicateStatus="";self.protectedCopy=[:];self.duplicateLimit=25;self.moved=[];self.clearReviewState()
                }
                self.trail=[];self.req=Request(page:self.scanOrigin.page)
                self.storage=index;self.lastScan=report.date;self.analysis=insights
                self.change=nil;self.refreshSummary=report;self.logRefresh(report)
                self.storeUpdate(outcome,foreground:true)
                if path==dataRoot {
                    var sample=insights.sample
                    sample.date=report.date;sample.free=Drive(path,"Mac").free
                    self.record(sample)
                    let key="lastDataTotal"
                    let total=index.nodes[0].bytes
                    if let previous=UserDefaults.standard.object(forKey:key) as? NSNumber {self.change=total-previous.int64Value}
                    UserDefaults.standard.set(total,forKey:key)
                }
                self.drives=Drive.all()
                self.disk=self.drives.first(where:{$0.path==path}) ?? Drive(path,URL(fileURLWithPath:path).lastPathComponent)
                if origin.isHero && target==nil {
                    self.summary(self.scanOrigin)
                }else if same && oldRequest.page==destination && target==nil {
                    var next=oldRequest
                    next.folder=index.resolveFolder(parts) ?? 0
                    self.navigate(next)
                }else{self.go(destination)}
            }
            DispatchQueue.main.async {
                guard self.scanControl===c else{return}
                if self.paused {self.deferredFinish=finish} else {finish()}
            }
        }
    }
    func storeUpdate(_ result:RefreshResult,foreground:Bool){
        if result.unchanged {
            if foreground {UserDefaults.standard.set(result.storage.root,forKey:"foregroundRoot")}
            return
        }
        remember(result.storage,result.report.date,foreground:foreground,report:result.report)
    }
    func navigate(_ request:Request,remember:Bool=true){
        searchWork?.cancel()
        if remember && managerVisible && request != req {
            trailCursor[req]=ReviewPosition(self)
            if trailCursor.count>120 {trailCursor=trailCursor.filter{trail.contains($0.key) || $0.key==req}}
        }
        if request.page.hub != req.page.hub {
            let now=ProcessInfo.processInfo.systemUptime
            travel=(Hub.allCases.firstIndex(of:request.page.hub) ?? 0) > (Hub.allCases.firstIndex(of:req.page.hub) ?? 0) ? 1:-1
            rapidNavigation=now-lastHubChange<0.285
            lastHubChange=now
        }
        if request != req {
            if !disclosure.isEmpty {disclosure=[]}
            if onlyChecked {onlyChecked=false}
            if !managerSearch.isEmpty {managerSearch=""}
            anchor=nil
        }
        dismissPreview();focusRow=nil
        queryControl?.stop();queryControl=nil
        if remember && request != req {trail.append(req);if trail.count>120 {trail.removeFirst()}}
        req=request;typed=req.search;offset=0;rows=[];busy=false
        if request.page.isHero || request.page.needsIndex { resumeReleasedScan() }
        guard let storage, request.page.needsIndex && ![Page.dashboard,.map,.copies].contains(request.page), !(request.page == .types && request.kind==nil) else{return}
        var custom:[Int]?
        switch request.page {
        case .installed:custom=storage.apps
        case .containers:custom=storage.containers
        case .shared:custom=storage.shared
        case .cloudRoots:custom=storage.cloudRoots
        case .hidden:custom=storage.hiddenRoots
        case .renders:custom=analysis?.renders ?? []
        case .remnants:custom=analysis?.leftovers ?? []
        case .dev:custom=Array(Set((analysis?.tools ?? [])+(storage.locations[.dev] ?? [])))
        default:break
        }
        let explicit=custom
        let c=ScanControl();queryControl=c;busy=true
        DispatchQueue.global(qos:.userInitiated).async{
            let result=storage.query(request,c,custom:explicit)
            DispatchQueue.main.async {
                guard self.queryControl===c && !c.cancelled else{return}
                self.rows=result;self.busy=false
            }
        }
    }
    func go(_ page:Page){
        if scanning || batchOpen || trashRequest != nil {return}
        if page == .tools {toolSearch=""}
        navigate(Request(page:page))
    }
    func back(){
        if let r=trail.popLast(){
            let state=trailCursor[r]
            navigate(r,remember:false)
            state?.restore(self)
        }else if managerVisible {go(.tools)}
    }
    func open(_ i:Int){
        guard let s=storage else{return}
        if s.nodes[i].dir && !s.nodes[i].mount && !s.nodes[i].cloud && (s.nodes[i].issue==0 || s.nodes[i].end>i+1) {
            navigate(Request(page:.folder,folder:i))
        } else {selected=i}
    }
    func reveal(_ i:Int){
        guard let s=storage else{return}
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath:s.path(i))])
    }
    func copyPath(_ i:Int){
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(storage?.path(i) ?? "",forType:.string)
    }
    func permissions(){
        guard selected==nil,!scanning else{return}
        dismissPreview()
        accessStatus.check()
        accessPresented=true
    }
    func blocked(_ s:Storage,_ i:Int)->String? {
        if s.path(i).hasPrefix(storageBase.path+"/"){return "Tidy keeps its own saved scans and history protected."}
        if protectedPath(s.path(i)){return "This location overlaps a protected path."}
        if s.cloudSpans.contains(where:{$0.overlaps(i..<Int(s.nodes[i].end))}) {return "Synced contents are Finder-only."}
        if wasMoved(i,s){return "Already moved to Trash."}
        if let location=Storage.folderArea(s.path(i)),location.0 == .cache {
            let identifier=String(s.path(i).dropFirst(location.1.count+1).split(separator:"/").first ?? "")
            if identifier.contains("."),NSRunningApplication.runningApplications(withBundleIdentifier:identifier).contains(where:{!$0.isTerminated}) {
                return "Quit the app using this cache, then review it again."
            }
        }
        if watch.folders.contains(where:{overlaps($0.path,s.path(i)) && watch.label($0)=="In use"}) {return "An active workspace overlaps this location."}
        if let issue=duplicateBlock(s,i){return issue}
        if let a=analysis,a.leftovers.contains(i){return "Review in Finder. An unmatched identifier may belong to another app."}
        if s.nodes[i].dir {
            let span=i..<Int(s.nodes[i].end)
            if protectedCopy.keys.contains(where:span.contains){return "This folder contains compared files. Review each duplicate separately to keep a reference copy."}
            if moved.contains(where:span.contains){return "Items in this folder were moved. Refresh the scan first."}
            if s.cacheTarget(i) != nil {return s.restored ? "Refresh the scan before moving an entire cache folder.":nil}
            return s.folderBlock(i)
        }
        return s.trashBlock(i)
    }
    func trash(_ i:Int) {
        guard let s=storage,!running else{return}
        if let why=blocked(s,i){selected=nil;message=why;return}
        selected=nil
        moveConfirmed([i],in:s)
    }

}

extension StateModel {
    func refreshGrowth(){
        applyComparison(Comparison(history,days:days))
    }
    private func applyComparison(_ result:Comparison){
        comparison=result
        growthDeltas=Dictionary(comparison.lines.compactMap{r in r.delta.map{(r.id,$0)}},uniquingKeysWith:{a,_ in a})
        growthLimit=50
    }
    func record(_ point:Sample){
        guard !historyError else{return}
        if historyLoading {pendingReadings.append(point);return}
        let journal=Journal()
        history=Journal.keep(history+[point.withTempFamilies()])
        free=point.free
        refreshGrowth()
        do {
            try journal.save(history)
            reportURL=try journal.report(history)
            autoError=""
        }catch{autoError="Could not save history. "+error.localizedDescription}
        checkSpace()
    }
    func tick(){
        watch.checkLegacy()
        let next=Drive(disk.path,disk.name)
        if disk.total != next.total || disk.free != next.free {disk=next}
        let nextFree=next.path==dataRoot ? next.free : Drive(dataRoot,"Mac").free
        if nextFree != free {free=nextFree}
        checkSpace()
        if ProcessInfo.processInfo.isLowPowerModeEnabled && (UserDefaults.standard.object(forKey:"pauseOnLowPower") as? Bool ?? true) {return}
        let prev=max(history.last?.date ?? .distantPast,lastAttempt)
        guard !historyLoading,!accessPresented,!accessStatus.restarting,!legacyRunning(),interval>0,!historyError,!running,selected==nil,Date().timeIntervalSince(prev)>=Double(interval*3600) else{return}
        background=true;bgCount=0;lastAttempt=Date()
        let c=ScanControl(),watched=pins
        worker=c
        c.report={ [weak self] n,_ in
            if n%65536==0 {DispatchQueue.main.async{self?.bgCount=n}}
        }
        let slot=cacheOn ? recents.first{$0.root==dataRoot}:nil
        let same=storage?.root==dataRoot && (slot?.time ?? .distantPast)<=(lastScan ?? .distantPast)
        let base=same ? storage:nil
        let prior=same ? analysis:nil
        let full = !incremental
        DispatchQueue.global(qos:.utility).async{
            let previous=full ? nil : base ?? slot?.read(c)
            var reason=""
            let result=Storage.measure(dataRoot,base:previous,control:c,force:full,scheduled:true){reason=$0}
            let failure=reason
            let measured=result.flatMap{update -> Insights? in
                if c.cancelled {return nil}
                if update.unchanged,let prior{return prior}
                return Insights(update.storage,pins:watched)
            }
            DispatchQueue.main.async{
                self.background=false;self.worker=nil
                guard !c.cancelled else{return}
                guard let result,let measured,result.storage.nodes[0].issue==0 else{
                    self.autoError=failure.nonempty ?? "The background update failed. The last index is intact.";return
                }
                var point=measured.sample
                point.date=result.report.date;point.free=Drive(dataRoot,"Mac").free
                self.record(point);self.logRefresh(result.report);self.storeUpdate(result,foreground:false)
                // Never swap the index under an open row, selection or preview.
                if self.storage?.root==dataRoot && self.req.page.isHero && self.selected==nil &&
                    self.viewer.panel==nil && !self.stale && self.duplicateCheck==nil && self.trail.isEmpty {
                    self.protectedCopy=[:]
                    self.storage=result.storage;self.analysis=measured;self.lastScan=result.report.date
                    self.refreshSummary=result.report
                }
            }
        }
    }
    func checkSpace(){
        let defaults=UserDefaults.standard,key="lastWarning"
        guard free>0,alerts else{return}
        if free>=Int64(warningGB)*1_000_000_000 {defaults.removeObject(forKey:key);return}
        if Date().timeIntervalSince1970-defaults.double(forKey:key)<86400{return}
        let content=UNMutableNotificationContent()
        content.title="Low storage on your Mac"
        content.body=size(free)+" free. Open Tidy to review growing projects and apps."
        defaults.set(Date().timeIntervalSince1970,forKey:key)
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier:"Tidy.low",content:content,trigger:nil)){error in
            if let error{DispatchQueue.main.async{self.autoError=error.localizedDescription}}
        }
    }
    func toggleAlerts(){
        if alerts {alerts=false;UserDefaults.standard.set(false,forKey:"alerts");return}
        UNUserNotificationCenter.current().requestAuthorization(options:[.alert,.sound]){granted,error in
            DispatchQueue.main.async {
                self.alerts=granted;UserDefaults.standard.set(granted,forKey:"alerts")
                self.accessStatus.check()
                if !granted{
                    let reason=error?.localizedDescription ?? "Allow notifications for Tidy in System Settings."
                    if self.accessPresented {self.accessStatus.alertError=reason}else{self.message=reason}
                }
                else{self.accessStatus.alertError="";self.checkSpace()}
            }
        }
    }
    func pin(_ path:String){
        if pins.contains(path){pins.remove(path)}else{pins.insert(path)}
        UserDefaults.standard.set(Array(pins),forKey:"pins")
    }
    func showPoint(_ p:Point){
        if p.group=="Temp patterns" {
            group="Temp";growthSearch=String(p.label.dropLast());growthLimit=50;return
        }
        if let s=storage,let i=analysis?.tracks[p.path],s.path(i)==p.path{open(i)}
        else{NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath:p.path)])}
    }
    func compareFiles(){
        guard let s=storage,!running else{return}
        let c=ScanControl(),mode=duplicateType,minimum=duplicateMin
        dismissPreview();focusRow=nil;duplicateFocus=nil;duplicateShow="All";duplicateSearch=""
        duplicateCheck=nil;duplicateRunning=true;duplicateControl=c;duplicateLimit=25
        duplicateStatus="Grouping local files by length…"
        c.report={ [weak self] n,text in DispatchQueue.main.async{self?.duplicateStatus="\(n) of "+text} }
        DispatchQueue.global(qos:.utility).async{
            let result=DuplicateCheck(s,minimum:minimum,filter:mode,control:c)
            DispatchQueue.main.async{
                self.duplicateRunning=false;self.duplicateControl=nil
                if c.cancelled {self.duplicateStatus="Check stopped.";return}
                guard self.storage===s else{return}
                self.registerCopies(result);self.duplicateStatus=""
            }
        }
    }
    func loadSystem(_ docker:Bool=false){
        let path=snapshotPath
        if docker{dockerText="Reading…"}else{snapshotText="Reading…"}
        DispatchQueue.global(qos:.utility).async{
            let text=docker ? SystemRead.docker():SystemRead.snapshots(path)
            DispatchQueue.main.async{
                if docker{self.dockerText=text}else if self.snapshotPath==path{self.snapshotText=text}
            }
        }
    }
}
