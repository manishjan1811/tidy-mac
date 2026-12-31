import SwiftUI
import AppKit

struct TopLine:View {
    private func headerLabel(_ text:String,_ symbol:String,primary:Bool=false)->some View {
        let shape=RoundedRectangle(cornerRadius:14,style:.continuous)
        return HStack(spacing:7){
            Image(systemName:symbol).font(.system(size:14,weight:.semibold))
                .foregroundStyle(primary ? Color(rgb:0x482979):.white.opacity(0.93)).accessibilityHidden(true)
            Text(text).font(.system(size:14,weight:primary ? .semibold:.medium)).monospacedDigit()
        }.lineLimit(1).foregroundStyle(primary ? Color(rgb:0x251343):Color.white)
            .padding(.horizontal,12).frame(height:40)
            .background(LinearGradient(colors:primary ? [.white,Color(rgb:0xF0ECFF)]:[.white.opacity(0.162),.white.opacity(0.088)],startPoint:.topLeading,endPoint:.bottomTrailing),in:shape)
            .overlay(shape.strokeBorder(LinearGradient(colors:[.white.opacity(0.27),.white.opacity(0.055)],startPoint:.topLeading,endPoint:.bottomTrailing),lineWidth:0.8))
            .contentShape(shape)
    }

    @ObservedObject var m:StateModel
    var body:some View{
        HStack(spacing:12){
            if !m.trail.isEmpty && !m.scanning {
                Button{m.back()}label:{Label("Back",systemImage:"chevron.left").font(.system(size:13,weight:.medium)).padding(9)}.buttonStyle(HighlightButton()).keyboardShortcut("[",modifiers:.command)
            }
            Spacer()
            if m.background || m.cacheBusy || m.comparingCopy {
                ProgressView().controlSize(.small)
                Text(m.background ? "Measuring  ·  "+countText(m.bgCount):"Checking file identity…").font(.callout)
                if m.background {Button("Stop"){m.worker?.stop()}}
            }else if m.duplicateRunning {
                Button("Comparing files…"){m.go(.copies)}.buttonStyle(.link)
            }else if !m.scanning {
                Menu{
                    ForEach(m.drives){drive in Button(drive.name+" • "+size(drive.free)+" free"){m.start(drive.path)}}
                    Divider()
                    Button("Home folder"){m.start(home)}
                    Button("Codex"){m.start(home+"/.codex")}
                    Button("Shared temp"){m.start("/private/tmp")}
                    Button("User caches"){m.start(home+"/Library/Caches")}
                    Button("Select folder…"){m.choose()}
                }label:{
                    Label(m.disk.name+"  ·  "+(m.disk.total>0 ? size(m.disk.free)+" free":"Unavailable"),systemImage:"internaldrive").lineLimit(1).truncationMode(.middle)
                }.frame(maxWidth:240).help("Select a location to scan")
            }
            HStack(spacing:8){
                Button{m.go(.recent)}label:{
                    headerLabel(m.restoring ? "Opening…" : m.savingIndex ? "Saving…" : "Saved scans","clock.arrow.circlepath")
                }.help("Resume without scanning")
                Button{m.go(.review)}label:{
                    headerLabel("Review list  ·  \(m.basket.count)","checklist")
                }
                Button{m.go(.tools)}label:{
                    headerLabel("All tools","square.grid.2x2.fill",primary:true)
                }.keyboardShortcut("k")
            }.buttonStyle(Press()).disabled(m.scanning).fixedSize()
        }.padding(.horizontal,24).frame(height:58)
    }
}

struct ReportShell:View{
    let compact:Bool
    @ObservedObject var m:StateModel
    var page:Page{m.req.page}
    @ViewBuilder var header:some View {
        HStack(spacing:12){
            VStack(alignment:.leading,spacing:6){
                Text(page == .dashboard ? "Scan results":m.title).font(.system(size:page == .activity ? 43:32,weight:.regular)).tracking(-0.3).lineLimit(1).truncationMode(.middle).textSelection(.enabled)
                if let s=m.storage,page.needsIndex{
                    Text(s.path(m.req.folder)).font(.callout).lineLimit(1).truncationMode(.middle).textSelection(.enabled)
                    Text((s.restored ? "Saved scan  ·  ":"")+m.scanNote+"   ·   "+(m.lastScan?.formatted() ?? "")).font(.caption).foregroundStyle(muted).lineLimit(2).help(m.scanNote)
                }else if !page.needsIndex && page != .activity {Text(page.hint).foregroundStyle(muted)}
            }
            Spacer()
            if page.needsIndex && m.storage != nil{
                Button(m.incremental ? "Update changes":"Refresh"){m.start(m.disk.path)}.disabled(m.running)
                Menu("Scan tools"){
                    Button("Full scan of location"){m.start(m.disk.path,force:true)}
                    Button("Scan results"){m.go(.dashboard)}
                    Button("Coverage"){m.go(.gaps)}
                    Button("Access settings"){m.permissions()}
                }.frame(width:112).disabled(m.running)
            }
        }
    }
    @ViewBuilder var contents:some View{
        if page == .recent {RecentScans(m:m)}
        else if page == .tools {ToolsView(m:m)}
        else if page == .activity{ActivityView(m:m,compact:compact)}
        else if page == .guarded || page == .review {SavedPlaces(m:m,protecting:page == .guarded)}
        else if page == .processes {ProcessView(watch:m.watch,m:m)}
        else if page == .growth {GrowthView(m:m)}
        else if page == .monitor {MonitorView(m:m)}
        else if page == .memory {MemoryView(m:m)}
        else if page == .networkSpeed {NetworkSpeedView()}
        else if page == .snapshots {SnapshotView(m:m)}
        else if page == .sync {SyncView(m:m)}
        else if let s=m.storage{
            switch page {
            case .dashboard:Overview(m:m,s:s)
            case .map:StorageMap(m:m,s:s)
            case .copies:DuplicateView(m:m,s:s)
            default:BrowserPane(m:m,s:s)
            }
        }else if m.restoring {ProgressView("Opening saved results…").frame(maxWidth:.infinity,minHeight:250)}else{
            VStack(spacing:18){
                Jewel(hub:page.hub,edge:155).frame(width:155,height:155)
                Text(page.hint).font(.title3.weight(.medium)).multilineTextAlignment(.center)
                Text("Choose a location to scan. Results will open here.").foregroundStyle(muted)
                HStack{
                    Button("Scan Mac data"){m.start(dataRoot,then:page)}.buttonStyle(.borderedProminent)
                    Button("Choose folder…"){m.choose()}
                    Button("Access settings"){m.permissions()}
                }.disabled(m.running).controlSize(.large)
            }.frame(maxWidth:.infinity).padding(28).panel()
        }
    }
    var body:some View{
        ScrollViewReader{proxy in ScrollView{
            VStack(alignment:.leading,spacing:19){
                if page != .tools {header}
                if page.needsIndex,let summary=m.refreshSummary {
                    HStack{
                        Image(systemName:summary.reused>0 ? "bolt.fill":"internaldrive")
                        Text(summary.label).lineLimit(2)
                        Spacer()
                        Button("Details"){m.go(.recent)}.buttonStyle(.link)
                    }.font(.callout).foregroundStyle(mint)
                    if let reason=summary.reason{Text(reason).foregroundStyle(amber).font(.caption)}
                }
                if page.needsIndex,let time=m.lastScan,let newer=m.recents.first(where:{$0.root==m.storage?.root && $0.time>time.addingTimeInterval(1)}){
                    Button("Newer results available • "+newer.time.formatted()){m.restore(newer)}
                }
                if m.stale && page.needsIndex {Label("This scan predates a move to Trash. Press ⌘R to refresh.",systemImage:"arrow.clockwise").foregroundStyle(amber)}
                if m.storage?.nodes[0].issue != 0 && m.storage != nil && page.needsIndex && page != .dashboard {
                    HStack {Label("Location unreadable. No complete total is available.",systemImage:"exclamationmark.triangle").foregroundStyle(amber);Button("Access settings"){m.permissions()}}
                }
                contents
            }.padding(.horizontal,34).padding(.top,7).padding(.bottom,30).frame(maxWidth:.infinity,alignment:.leading)
        }.onChange(of:m.focusRow){_,row in
            if let row {DispatchQueue.main.async{proxy.scrollTo(row,anchor:nil)}}
        }}.id("\(page.rawValue)-\(m.req.folder)-\(m.req.kind ?? 0)-\(m.req.owner ?? UInt32.max)-\(m.offset)-\(m.req.search)")
    }
}
struct MainView:View {
    @ObservedObject var m:StateModel
    @Environment(\.accessibilityReduceMotion) var reduced
    var body:some View {
        let hub=m.activeHub
        GeometryReader{geo in
            let layout=SceneLayout(size:geo.size,collapsed:m.compactRail)
            let hero=m.req.page.isHero || m.scanning
            ZStack(alignment:.topLeading) {
                // Crossfade the static fields as a unit instead of interpolating
                // every gradient stop on every display refresh.
                ZStack {
                    LightField(hub:hub,detailed:!hero && ![.tools,.activity].contains(m.req.page),layout:layout)
                        .id(hub).transition(.opacity)
                    if m.req.page.isHero && !m.compactRail {
                        Ambience(kind:hub == .home ? .sky:.field(hub),paused:m.suspendArtwork || m.selected != nil || m.message != nil || m.accessPresented)
                            .allowsHitTesting(false).accessibilityHidden(true)
                    }
                }
                    .animation(reduced || ProcessInfo.processInfo.isLowPowerModeEnabled ? nil:.easeInOut(duration:m.rapidNavigation || MotionBudget.economical ? 0.16:0.30),value:hub)
                    .background(Color(rgb:0x100D24))
                    .allowsHitTesting(false)
                HStack(spacing:0){
                    Sidebar(m:m).frame(width:layout.sidebar)
                    if m.managerVisible && !m.classic {
                        Manager(m:m).padding(.top,10).padding(.trailing,8).padding(.bottom,8)
                    } else {
                    VStack(spacing:0){
                        if m.compactRail {PhaseHeader(m:m)} else {TopLine(m:m)}
                        if m.interrupted && !m.scanning {
                            HStack{
                                Label("Scan stopped. Incomplete results were discarded.",systemImage:"pause.circle")
                                Button("Retry"){m.start(m.scanPath,force:m.retryFull)}.disabled(m.running)
                                Button("Dismiss"){m.interrupted=false}
                            }.font(.callout).padding(.bottom,4)
                        }
                        if m.managerVisible && m.classic {ClassicActions(m:m)}
                        if !m.compactRail && m.req.page == .home {
                            AccessBanner(status:m.accessStatus,model:m)
                        }
                        if m.disk.total>0 && m.disk.free<Int64(m.warningGB)*1_000_000_000 && m.req.page == .home && !m.compactRail {
                            Label("Low storage on this volume",systemImage:"exclamationmark.triangle.fill").foregroundStyle(Color(rgb:0xFFDDAD)).font(.callout.weight(.medium)).frame(maxWidth:.infinity,alignment:.trailing).padding(.trailing,27)
                        }
                        if m.summaryVisible,let storage=m.storage {
                            SummaryScene(m:m,s:storage,hub:hub)
                                .id(hub).transition(.opacity.combined(with:.offset(y:6)))
                        }else if m.scanning || m.req.page.isHero {
                            MainScene(m:m,hub:hub,layout:layout)
                        }else{ReportShell(compact:layout.column<415,m:m)}
                    }.frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.top)
                        .animation(reduced ? nil:.easeOut(duration:0.3),value:m.summaryVisible)
                    }
                }
            }
        }.ignoresSafeArea(.container,edges:.top).frame(minWidth:970,minHeight:654)
        .overlay(alignment:.bottomTrailing){
            if let message=m.moveNotice {
                VStack(alignment:.leading,spacing:4){
                    Label(message,systemImage:"checkmark.circle.fill").font(.headline)
                    Text("Restore in Finder with Put Back · ⌘R to refresh").font(.callout)
                }.foregroundStyle(.white).padding(15)
                    .background(Color(rgb:0x21383B),in:RoundedRectangle(cornerRadius:14))
                    .shadow(color:.black.opacity(0.15),radius:10,y:4)
                    .padding(.trailing,22).padding(.bottom,85)
                    .allowsHitTesting(false).transition(.opacity)
            }
        }.animation(reduced ? nil:.easeOut(duration:0.18),value:m.moveNotice)
        .onAppear{m.keyboard.install(m);m.cancelRelease();m.offerSetup()}
        .onReceive(NotificationCenter.default.publisher(for:NSApplication.didHideNotification)){_ in m.scheduleRelease()}
        .onReceive(NotificationCenter.default.publisher(for:NSApplication.didUnhideNotification)){_ in m.cancelRelease()}
        .onReceive(NotificationCenter.default.publisher(for:NSWindow.didMiniaturizeNotification)){_ in m.scheduleRelease()}
        .onReceive(NotificationCenter.default.publisher(for:NSWindow.didDeminiaturizeNotification)){_ in m.cancelRelease()}
        .tidyAccessSheet(isPresented:$m.accessPresented,onDismiss:{
            m.accessStatus.afterDismiss(m)
        }){AccessSetup(model:m,status:m.accessStatus)}
        .onDisappear{m.dismissPreview();m.scheduleRelease()}
        .onReceive(NotificationCenter.default.publisher(for:NSApplication.willResignActiveNotification)){_ in m.dismissPreview()}
        .sheet(isPresented:Binding(get:{m.selected != nil},set:{if !$0{m.selected=nil}})){
            if let i=m.selected,let s=m.storage,i<s.count {
                Inspector(m:m,s:s,i:i).tint(m.classic ? accent:berry).preferredColorScheme(m.classic ? .dark:.light)
            }
        }
        .sheet(isPresented:$m.batchOpen){
            if let s=m.storage {SelectionSheet(m:m,s:s).tint(berry).preferredColorScheme(.light)}
        }
        .alert("Move to Trash?",isPresented:Binding(get:{m.trashRequest != nil},set:{if !$0{m.trashRequest=nil}}),presenting:m.trashRequest){i in
            Button("Cancel",role:.cancel){}
            Button("Move to Trash",role:.destructive){m.trash(i)}
        }message:{i in
            if let s=m.storage,s.nodes.indices.contains(i){Text(m.trashPrompt(s,i))}
        }
        .alert("Stop this scan?",isPresented:$m.confirmStop){
            Button("Resume",role:.cancel){m.setPaused(false)}
            Button("Stop scan",role:.destructive){m.stopScan()}
        }message:{Text("The unfinished scan will be discarded. Your previous results and files will stay intact.")}
        .alert("Tidy",isPresented:Binding(get:{m.message != nil},set:{if !$0{m.message=nil}})){
            Button("OK"){m.message=nil}
        }message:{Text(m.message ?? "")}
    }
}
@MainActor final class TidyLifecycle:NSObject,NSApplicationDelegate {
    let status=TidyStatusItem()
    weak var model:StateModel?
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool {false}
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool)->Bool {
        if LoginWindow.shared.waiting,let model { LoginWindow.shared.reveal(model);return false }
        return true
    }
    func applicationWillTerminate(_ notification:Notification) {TrafficMeter.shared.shutdown();MemoryMonitor.shared.shutdown()}
    private var waiting=false
    func applicationShouldTerminate(_ sender:NSApplication)->NSApplication.TerminateReply {
        guard let model else{return .terminateNow}
        if model.cacheBusy || model.savingIndex {
            if !waiting {waiting=true;finishAfterWrite(sender)}
            return .terminateLater
        }
        model.stopForQuit()
        return .terminateNow
    }
    private func finishAfterWrite(_ app:NSApplication){
        DispatchQueue.main.asyncAfter(deadline:.now()+0.10){[weak self] in
            guard let self else{app.reply(toApplicationShouldTerminate:true);return}
            if self.model?.cacheBusy==true || self.model?.savingIndex==true {self.finishAfterWrite(app);return}
            self.waiting=false;self.model?.stopForQuit()
            app.reply(toApplicationShouldTerminate:true)
        }
    }
}
@main struct Tidy:App {
    @NSApplicationDelegateAdaptor(TidyLifecycle.self) private var lifecycle
    @StateObject private var model=StateModel()
    var body:some Scene {
        Window("Tidy",id:"main"){
            LaunchContent(model:model)
                .modifier(MenuBridge(model:model,status:lifecycle.status))
                .onAppear{lifecycle.model=model}
        }.windowStyle(.hiddenTitleBar).defaultSize(width:1200,height:684)
        .commands{
            CommandMenu("Storage"){
                Button(model.primaryTitle){model.performPrimary()}.keyboardShortcut(.return,modifiers:.command)
                    .disabled(model.accessPresented || model.selected != nil || (!model.scanning && (model.running || !model.req.page.isHero)))
                Button("Update changes"){model.start(model.disk.path)}.keyboardShortcut("r").disabled(model.accessPresented || model.running || model.selected != nil)
                Button("Full scan"){model.start(model.disk.path,force:true)}.keyboardShortcut("r",modifiers:[.shift,.command]).disabled(model.accessPresented || model.running || model.selected != nil)
                Button("Choose folder…"){model.choose()}.keyboardShortcut("o").disabled(model.accessPresented || model.running || model.selected != nil)
                Button("Review list"){model.go(.review)}.keyboardShortcut("l").disabled(model.accessPresented || model.scanning || model.selected != nil)
                Button("RAM usage…"){model.go(.memory)}.disabled(model.accessPresented || model.scanning || model.selected != nil)
                Button("Network speed…"){model.go(.networkSpeed)}.disabled(model.accessPresented || model.scanning || model.selected != nil)
                Button("Saved scans"){model.go(.recent)}.keyboardShortcut("j").disabled(model.accessPresented || model.scanning || model.selected != nil)
                Button("Permissions & Full Disk Access…"){model.permissions()}.disabled(model.accessPresented || model.scanning || model.selected != nil)
            }
        }
        Settings {TidySettings(m:model)}
    }
}
