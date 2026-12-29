import SwiftUI
import AppKit

extension Page {
    var hasRows:Bool {needsIndex && ![Page.dashboard,.map,.copies].contains(self)}
    var managerTitle:String {
        switch self {
        case .guarded:return "Protected locations"
        case .folder:return "File explorer"
        case .copies:return "Exact duplicates"
        case .dashboard:return "Storage overview"
        default:return rawValue
        }
    }
}

struct Manager:View {
    @ObservedObject var m:StateModel
    @FocusState private var searching:Bool
    var page:Page {m.req.page}
    var list:Bool {page.hasRows && !(page == .types && m.req.kind==nil) && m.storage != nil}
    var saved:Bool {page == .guarded || page == .review}
    var search:Binding<String> {
        if page == .copies {return $m.duplicateSearch}
        if list {return Binding(get:{m.typed},set:{m.searchFiles($0)})}
        return $m.managerSearch
    }
    var toolbar:some View {
        ZStack{
            HStack(spacing:14){
                Button{m.back()}label:{Label("Back",systemImage:"chevron.left").foregroundStyle(berry)}.keyboardShortcut("[")
                Button{
                    if m.focusRow != nil && m.inspectorOpen {m.inspectorOpen=false;m.categoriesOpen=true}
                    else {m.categoriesOpen.toggle()}
                }label:{Image(systemName:"sidebar.left")}.help("Show or hide categories").accessibilityLabel("Toggle categories")
                Button{m.go(.tools)}label:{Label("All tools",systemImage:"square.grid.2x2")}.keyboardShortcut("k")
                Spacer()
                if list || saved || (page == .copies && m.duplicateCheck != nil) {
                    HStack(spacing:5){
                        Image(systemName:"magnifyingglass").foregroundStyle(muted)
                        TextField(page == .folder ? "Search subtree":"Search",text:search)
                            .focused($searching).textFieldStyle(.plain)
                        if !search.wrappedValue.isEmpty {
                            Button{search.wrappedValue=""}label:{Image(systemName:"xmark.circle.fill")}.accessibilityLabel("Clear search")
                        }
                    }.padding(.horizontal,10).frame(width:140,height:31)
                        .background(.primary.opacity(0.06),in:RoundedRectangle(cornerRadius:9))
                    Button("Find"){searching=true}.keyboardShortcut("f").frame(width:0,height:0).clipped().accessibilityHidden(true)
                    sortMenu
                }
                if list || page == .copies || page == .map {
                    Button{m.inspectorOpen.toggle()}label:{Image(systemName:"sidebar.right")}.accessibilityLabel("Toggle inspector").help("Show or hide inspector")
                }
                Menu {
                    Button("Saved scans"){m.go(.recent)}
                    Button("Review list (\(m.basket.count))"){m.go(.review)}
                    Button("Protected locations"){m.go(.guarded)}
                    SettingsLink{Text("Appearance…")}
                    Button("Access settings"){m.permissions()}
                    Divider()
                    Button("Update changes"){m.start(m.disk.path)}.disabled(m.running)
                    Button("Full scan"){m.start(m.disk.path,force:true)}.disabled(m.running)
                    Button("Scan another folder…"){m.choose()}.disabled(m.running)
                    Button("Scan coverage"){m.go(.gaps)}
                }label:{Image(systemName:"ellipsis.circle")}.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().accessibilityLabel("Scan options")
            }.buttonStyle(.plain)
            Text(page.managerTitle).font(.system(size:16,weight:.semibold)).lineLimit(1)
                .frame(maxWidth:178).minimumScaleFactor(0.74).allowsHitTesting(false)
        }.padding(.horizontal,19).frame(height:56).background(paper)
    }
    var sortMenu:some View {
        Menu{
            if saved {
                Picker("Sort by",selection:$m.savedSort){ForEach(["Recent","Name","Path"],id:\.self){Text($0)}}
            }else if page == .copies {
                Picker("Sort groups",selection:$m.duplicateSort){ForEach(["Size","Name","Copies","Date"],id:\.self){Text($0)}}
            }else{
                if page == .gaps {
                    Button("Scan order"){var q=m.req;q.coverageSorted=false;q.sort = .disk;q.reverse=false;m.navigate(q,remember:false)}
                }
                ForEach(SortOrder.allCases,id:\.self){sort in
                    Button{var r=m.req;r.sort=sort;r.coverageSorted=true;r.reverse=false;m.navigate(r,remember:false)}label:{
                        if m.req.sort==sort && (page != .gaps || m.req.coverageSorted) {Label(sort.rawValue,systemImage:"checkmark")}else{Text(sort.rawValue)}
                    }
                }
            }
            if !saved {
                Divider()
                Toggle("Reverse order",isOn:Binding(get:{m.req.reverse},set:{v in
                    var r=m.req;r.reverse=v
                    if page == .copies {m.req=r}else{m.navigate(r,remember:false)}
                }))
            }
        }label:{Label("Sort by",systemImage:"arrow.up.arrow.down")}
            .menuStyle(.borderlessButton).fixedSize().help("Sort results")
    }
    var scope:some View{
        HStack(spacing:11){
            ScanMenu(m:m).disabled(m.running)
            if let s=m.storage,page.needsIndex {
                Text(shortPath(s.path(m.req.folder))).lineLimit(1).truncationMode(.middle).help(s.path(m.req.folder)).textSelection(.enabled)
                if m.stale {Text("Refresh after Trash").foregroundStyle(amber)}
                else {Text((s.restored ? "Saved · ":"")+(m.lastScan ?? s.date).formatted(date:.abbreviated,time:.shortened)).fixedSize()}
                Spacer()
                Button{m.go(.gaps)}label:{Label(s.coverage.compact,systemImage:"shield.lefthalf.filled")}
                    .buttonStyle(.plain).foregroundStyle(s.coverage.attention>0 ? amber:muted)
                Button{m.start(m.disk.path)}label:{Image(systemName:"arrow.clockwise")}.disabled(m.running).help("Update changes").accessibilityLabel("Update changes")
            }else{
                Text(page.hint).lineLimit(1).foregroundStyle(muted)
                Spacer()
            }
        }.font(.system(size:12)).padding(.horizontal,18).frame(height:38).background(paper)
    }
    var navigation:some View {
        VStack(spacing:10){
            HStack{
                Image(systemName:"magnifyingglass").foregroundStyle(muted)
                TextField("Find a tool",text:$m.categoryQuery).textFieldStyle(.plain)
                if !m.categoryQuery.isEmpty {Button{m.categoryQuery=""}label:{Image(systemName:"xmark.circle.fill")}.buttonStyle(.plain).accessibilityLabel("Clear tool filter")}
            }.padding(8).background(.primary.opacity(0.055),in:RoundedRectangle(cornerRadius:8)).padding(.horizontal,12)
            ScrollViewReader {proxy in
                ScrollView{
                    LazyVStack(alignment:.leading,spacing:4){
                        let matches=ToolCatalog.search(m.categoryQuery)
                        if matches.isEmpty {Text("No matching tools").foregroundStyle(muted).padding()}
                        ForEach(Hub.allCases,id:\.self){hub in
                            let pages=matches.filter{$0.hub==hub}
                            if !pages.isEmpty{
                                Text(hub.label).font(.system(size:12,weight:.semibold)).foregroundStyle(muted).padding(.leading,9).padding(.top,10)
                                ForEach(pages,id:\.self){p in navRow(p).id(p)}
                            }
                        }
                    }.padding(.horizontal,10).padding(.bottom,12)
                }.onAppear{proxy.scrollTo(page,anchor:.center)}
                 .onChange(of:page){_,p in proxy.scrollTo(p,anchor:.center)}
            }
        }.padding(.top,13).background(Color(rgb:0xF9F8FB))
    }
    func navRow(_ p:Page)->some View {
        Button{if p != page {m.go(p)}}label:{
            HStack(spacing:9){
                TaskBadge(page:p,theme:p.hub,edge:25)
                VStack(alignment:.leading,spacing:2){
                    Text(p.managerTitle).font(.system(size:13,weight:.medium)).lineLimit(1)
                    if let status=ToolCatalog.status(p,m){Text(status).font(.system(size:11)).monospacedDigit().foregroundStyle(muted).lineLimit(1)}
                }
                Spacer(minLength:0)
            }.padding(.horizontal,9).frame(height:45).contentShape(Rectangle())
                .background{if p==page {RoundedRectangle(cornerRadius:10).fill(lavender)}}
        }.buttonStyle(.plain).accessibilityAddTraits(page==p ? .isSelected:[]).help(p.hint)
    }
    var center:some View {
        ScrollViewReader {proxy in
            ScrollView {
                VStack(alignment:.leading,spacing:14){
                    if m.interrupted {
                        HStack{Text("Scan stopped. Previous results retained.");Button("Retry"){m.start(m.scanPath,force:m.retryFull)};Button("Dismiss"){m.interrupted=false}}.foregroundStyle(amber)
                    }
                    if page.needsIndex,let report=m.refreshSummary {
                        DisclosureGroup(report.label){
                            Text(m.scanNote).frame(maxWidth:.infinity,alignment:.leading)
                            if let reason=report.reason {Text(reason).foregroundStyle(amber)}
                            Button("Saved scans"){m.go(.recent)}
                        }.font(.callout).foregroundStyle(muted)
                    }
                    if page.needsIndex,let last=m.lastScan,let newer=m.recents.first(where:{$0.root==m.storage?.root && $0.time>last.addingTimeInterval(1)}){
                        Button("Open newer results"){m.restore(newer)}
                    }
                    if m.storage?.nodes[0].issue != 0 && m.storage != nil && page.needsIndex {
                        Label("Incomplete results. Check access before reviewing.",systemImage:"exclamationmark.triangle").foregroundStyle(amber)
                    }
                    ReportShell(compact:true,m:m).contents
                }.padding(17).frame(maxWidth:.infinity,alignment:.leading)
            }.onChange(of:m.focusRow){_,row in if let row {DispatchQueue.main.async{proxy.scrollTo(row,anchor:nil)}}}
            .onChange(of:m.busy){_,busy in if !busy,let row=m.focusRow {DispatchQueue.main.async{proxy.scrollTo(row,anchor:.center)}}}
            .onAppear{if let row=m.focusRow {DispatchQueue.main.async{proxy.scrollTo(row,anchor:.center)}}}
        }.id("\(page.rawValue)-\(m.req.coverageFilter?.rawValue ?? -1)-\(m.req.folder)-\(m.req.owner ?? 0)-\(m.req.kind ?? 0)-\(m.offset)")
    }
    var footer:some View {
        HStack(spacing:12){
            if m.cacheBusy || m.comparingCopy || m.checkingBatch {
                ProgressView().controlSize(.small);Text("Checking items…")
            }else if m.duplicateRunning {
                Button("Stop comparison"){m.duplicateControl?.stop()}
            }else if list || page == .copies || page == .map || page == .dashboard {
                Button("Select page"){m.checkItems(m.visibleSelectionRows)}.disabled(list ? m.rows.isEmpty:m.visibleSelectionRows.isEmpty)
                if !m.checked.isEmpty {Button("Clear"){m.checked=[];m.onlyChecked=false}}
                else {Text("⌘ click · Shift click · Space preview").font(.callout).foregroundStyle(muted).lineLimit(1)}
            }else{
                Button("Review list (\(m.basket.count))"){m.go(.review)}
            }
            Spacer()
            if !m.checked.isEmpty {
                Text("\(countText(m.checked.count)) selected  ·  "+size(m.checkedBytes)).monospacedDigit().font(.system(size:14,weight:.medium))
            }else if list {Text(m.rows.count==1 ? "1 item":"\(countText(m.rows.count)) items").monospacedDigit().foregroundStyle(muted)}
            Spacer()
            if !m.checked.isEmpty || list || page == .copies || page == .map || page == .dashboard {
                Button("Review selection…"){m.presentSelection()}.buttonStyle(.borderedProminent).controlSize(.large)
                    .disabled(m.checked.isEmpty || m.running)
            }else{Button("Done"){m.back()}.controlSize(.large)}
        }.padding(.horizontal,16).frame(height:64).background(Color(rgb:0xF7F6FA))
    }
    var body:some View {
        VStack(spacing:0){
            toolbar
            Divider()
            scope
            Divider()
            GeometryReader{g in
                let inspect=m.inspectorOpen && (page != .gaps || m.focusRow != nil) && m.storage != nil && (list || page == .copies || page == .map) && (g.size.width>990 || m.focusRow != nil)
                let nav=m.categoriesOpen && (!inspect || g.size.width>1000)
                HSplitView{
                    if nav {navigation.frame(minWidth:184,idealWidth:222,maxWidth:270)}
                    center.frame(minWidth:inspect ? 455:545,maxWidth:.infinity,maxHeight:.infinity)
                    if inspect,let s=m.storage {
                        SideInspector(m:m,s:s).frame(minWidth:255,idealWidth:286,maxWidth:350,maxHeight:.infinity)
                    }
                }
            }
            Divider()
            footer
        }.background(Color.white).foregroundStyle(graphite).tint(berry)
            .environment(\.colorScheme,.light).clipShape(RoundedRectangle(cornerRadius:16,style:.continuous))
    }
}
