import SwiftUI
import AppKit

func countText(_ n:Int)->String {n.formatted(.number)}
func heading(_ label:String)->some View { Text(label.uppercased()).font(.system(size:10,weight:.bold)).tracking(1.15).foregroundStyle(muted) }
extension View {
    func panel(_ p:CGFloat=16)->some View {
        self.padding(p).background(LinearGradient(colors:[Color.white.opacity(0.123),Color.white.opacity(0.061)],startPoint:.topLeading,endPoint:.bottomTrailing),in:RoundedRectangle(cornerRadius:16))
            .overlay(RoundedRectangle(cornerRadius:16).stroke(LinearGradient(colors:[.white.opacity(0.25),.white.opacity(0.105)],startPoint:.topLeading,endPoint:.bottomTrailing),lineWidth:0.85))
    }
}
struct Meter:View {
    let ratio:Double
    var color=accent
    var body:some View {
        GeometryReader{ g in
            ZStack(alignment:.leading){
                Capsule().fill(Color.secondary.opacity(0.14))
                Capsule().fill(color).frame(width:max(0,min(ratio,1)*g.size.width))
            }
        }.frame(height:5)
    }
}
struct ScanMenu:View {
    @ObservedObject var m:StateModel
    var body:some View {
        Menu {
            ForEach(m.drives){ d in Button(d.name+"  •  "+size(d.free)+" free"){m.start(d.path)} }
            Divider()
            Button("Home folder"){m.start(home)}
            Button("System library"){m.start("/System/Library")}
            Button("Codex"){m.start(home+"/.codex")}
            Button("Shared temp"){m.start("/private/tmp")}
            Button("My temp"){m.start(userTemp)}
            Button("Choose folder…"){m.choose()}
        }label:{Label("Scan location",systemImage:"internaldrive")}.fixedSize()
    }
}
struct StorageRow: View {
    @ObservedObject var m:StateModel
    let s:Storage
    let i:Int
    let base:Int64
    var n:STNode{s.nodes[i]}
    var body:some View {
        HStack(spacing:12){
            Button{m.pickRow(i)}label:{
                HStack(spacing:11){
                    Image(systemName:n.cloud ? "icloud" : n.linked ? "link" : n.dir ? "folder.fill":icons[Int(n.kind)]).font(.system(size:18)).foregroundStyle(n.dir ? accent:sea).frame(width:24)
                    VStack(alignment:.leading,spacing:4){
                        HStack(spacing:6) {
                            Text(s.name(i)).font(.system(size:13,weight:.medium)).lineLimit(1).truncationMode(.middle)
                            if let w=n.warning {Text(w).font(.caption2).foregroundStyle(.orange).lineLimit(1)}
                        }
                        Text(s.path(i)).font(.system(size:11)).foregroundStyle(muted).lineLimit(1).truncationMode(.middle)
                    }
                    Spacer(minLength:4)
                    if let delta=m.deltaForPath(s.path(i)),delta != 0 {
                        Text(signedSize(delta)).font(.caption.monospacedDigit()).foregroundStyle(delta>0 ? amber:mint).help("Mac history change for this path")
                    }
                    VStack(alignment:.trailing,spacing:4){
                        Text(n.dir ? countText(Int(n.end)-i-1)+" items":n.category).lineLimit(1)
                        if n.modified>0 {Text(Date(timeIntervalSince1970:Double(n.modified)),format:.dateTime.day().month(.abbreviated).year())}
                    }.foregroundStyle(muted).font(.caption).frame(width:114,alignment:.trailing)
                    VStack(alignment:.trailing,spacing:6){
                        Text(n.issue != 0 && n.bytes==0 ? "Unknown":size(n.bytes)).font(.system(size:13,weight:.semibold,design:.rounded)).monospacedDigit()
                        Meter(ratio:Double(n.bytes)/Double(max(base,1)),color:n.dir ? accent:sea)
                    }.frame(width:94)
                }.contentShape(Rectangle())
            }.buttonStyle(.plain).help(s.path(i))
            Button{m.review(s.path(i))}label:{Image(systemName:m.basket.contains(s.path(i)) ? "bookmark.fill":"bookmark")}.help("Toggle review list").disabled(m.protectedPath(s.path(i)))
            if n.file {
                Button{m.pickRow(i);m.showPreview(i)}label:{Image(systemName:"eye")}.help("Quick Look · Space").disabled(n.cloud || n.issue != 0)
            }
            Button{m.dismissPreview();m.selected=i}label:{Image(systemName:"info.circle")}.help("Inspect & review")
            Button{m.reveal(i)}label:{Image(systemName:"magnifyingglass")}.help("Show in Finder")
        }.buttonStyle(.borderless).padding(.vertical,10).padding(.horizontal,10)
            .background(RoundedRectangle(cornerRadius:9).fill(m.focusRow==i ? accent.opacity(0.23):.clear))
            .overlay(RoundedRectangle(cornerRadius:9).stroke(accent.opacity(m.focusRow==i ? 0.75:0)))
            .id(i)
            .accessibilityAddTraits(m.focusRow==i ? .isSelected:[])
            .contextMenu {
                if n.file {Button("Quick Look"){m.pickRow(i);m.showPreview(i)}.disabled(n.cloud)}
                Button("Inspect"){m.dismissPreview();m.selected=i}
                Button("Protect this location"){m.protect(s.path(i))}
                Button("Toggle review list"){m.review(s.path(i))}.disabled(m.protectedPath(s.path(i)))
                Button("Show in Finder"){m.reveal(i)}
                Button("Copy path"){m.copyPath(i)}
                if i>0 {Button("Open parent"){m.open(Int(n.parent))}}
            }
    }
}
struct Overview:View {
    @ObservedObject var m:StateModel
    let s:Storage
    func metric(_ label:String,_ value:String,_ foot:String,_ page:Page)->some View {
        Button{m.go(page)}label:{
            VStack(alignment:.leading,spacing:6){
                HStack{heading(label);Spacer();Image(systemName:"arrow.up.right").foregroundStyle(muted).font(.caption)}
                Text(value).font(.system(size:23,weight:.semibold,design:.rounded)).minimumScaleFactor(0.7).lineLimit(1)
                Text(foot).font(.caption).foregroundStyle(muted).lineLimit(1)
            }.frame(maxWidth:.infinity,alignment:.leading).panel(14)
        }.buttonStyle(.plain)
    }
    var body:some View {
        VStack(alignment:.leading,spacing:16){
            HStack{
                VStack(alignment:.leading,spacing:6){
                    Text(m.disk.name).font(.headline)
                    Text(size(m.disk.free)+" free").font(.system(size:28,weight:.semibold))
                    Text(size(m.disk.used)+" used of "+size(m.disk.total)).foregroundStyle(muted)
                    Meter(ratio:m.disk.ratio,color:m.disk.ratio>0.9 ? amber:accent)
                }.frame(maxWidth:420)
                Spacer()
                Button("Explorer"){m.go(.folder)}
                Button("Map"){m.go(.map)}
                Button(m.incremental ? "Update changes":"Scan again"){m.start(m.disk.path)}.disabled(m.running)
            }.panel()
            if !m.scanning && !m.history.isEmpty {GrowthLink(m:m)}
            HStack(spacing:12){
                metric("Scanned files",size(s.nodes[0].bytes),countText(s.files)+" files",.folder)
                metric("Cache & temp",size(s.categories[1].bytes+s.categories[2].bytes+s.categories[3].bytes),"Includes logs • review first",.temp)
                metric("Read errors",countText(s.issues),countText(s.clouds)+" cloud placeholders",.gaps)
            }
            if let c=m.change {Text("Scanned size since last Mac scan   "+(c>0 ? "+":c<0 ? "−":"")+size(abs(c))+"   •   Access changes can affect this number.").font(.caption).foregroundStyle(muted)}
            if s.nodes[0].issue != 0 {Label(s.nodes[0].warning ?? "Cannot open folder",systemImage:"exclamationmark.triangle").foregroundStyle(.orange)}
            if !s.top.isEmpty {
                VStack(spacing:4){
                    HStack {Text("Largest locations").font(.title3.bold());Spacer();Button("Explore all"){m.go(.folder)}.buttonStyle(.link)}.padding(8)
                    ForEach(s.top.prefix(6),id:\.self){i in StorageRow(m:m,s:s,i:i,base:s.nodes[0].bytes)}
                }.panel(9)
            }
            HStack{
                Text("Storage by category").font(.title3.bold());Spacer();Button("All categories"){m.go(.types)}.buttonStyle(.link)
            }
            CategoryRows(m:m,s:s,limit:5)
            Text("Sizes use allocated file blocks. Hard links count once. APFS clones, snapshots, shared space, protected files and other volumes can change the relationship between file totals and volume usage.").font(.caption).foregroundStyle(muted)
        }
    }
}
struct CategoryRows:View {
    @ObservedObject var m:StateModel
    let s:Storage
    var limit=15
    var sorted:[Int] {Array(groups.indices.dropFirst().sorted{s.categories[$0].bytes>s.categories[$1].bytes}.prefix(limit))}
    var body:some View {
        VStack(spacing:10){
            ForEach(sorted,id:\.self){k in
                let t=s.categories[k]
                Button{m.navigate(Request(page:.types,kind:k))}label:{
                    HStack(spacing:12){
                        Image(systemName:icons[k]).foregroundStyle(palette[k%palette.count]).frame(width:22)
                        Text(groups[k]).frame(width:148,alignment:.leading)
                        Text(countText(t.count)).foregroundStyle(muted).frame(width:85,alignment:.trailing)
                        Meter(ratio:Double(t.bytes)/Double(max(1,s.nodes[0].bytes)),color:palette[k%palette.count])
                        Text(size(t.bytes)).bold().frame(width:93,alignment:.trailing)
                        Image(systemName:"chevron.right").font(.caption).foregroundStyle(muted)
                    }.frame(height:24).contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
        }.panel()
    }
}
struct BrowserPane:View {
    @ObservedObject var m:StateModel
    let s:Storage
    var r:Request {m.req}
    var description:String {
        switch r.page {
        case .installed:return "Application bundles in this scan. Sizes include files inside each bundle. Review support locations separately."
        case .containers:return "Application Support and sandbox container folders. Names can be shared or different from the displayed app name."
        case .shared:return "Group containers can hold documents or messages for several apps. Inspect them in the owning apps."
        case .cloudRoots:return "Synced directories detected in this scan. Sizes use allocated file blocks on this Mac. Remote quota and sync completion are not measured."
        case .localFiles:return "Regular files with allocated blocks inside detected cloud roots. Changes in Finder may sync to other devices."
        case .online:return "macOS marked these entries dataless. File contents were not requested. A skipped directory can hide additional items."
        case .hidden:return "Hidden items directly inside this scan root. Explorer also includes hidden entries inside every subfolder."
        case .renders:return "Render, proxy and export folders plus videos ≥50 MB with output-like names unchanged for 30 days. These may be your only masters. Check the source project in its editor."
        case .remnants:return "Review leads only. These cache or support folders are ≥1 MB and at least 30 days old. No installed app matched the identifier. Helpers, plug-ins and renamed apps can still use them. Finder review only."
        case .folder:return "Click a folder to go deeper. Search checks every filename below this location."
        case .types:return "Each file belongs to one category, based on location and extension. Other files includes unmatched data. Apple’s System Data can span multiple categories."
        case .big:return "All regular files using at least 1 MB locally. Sizes shown are allocated blocks. Inspect a file to compare its logical size."
        case .users:return "Home folders show where files live. Ownership counts files across the whole scan. These views overlap."
        case .ideas:return "Review only. Cache, temp and log files ≥1 MB or archives ≥50 MB unchanged for 30 days, plus personal or media files ≥500 MB unchanged for 90 days. Last modified does not mean last used."
        case .ai:return "Open a tool’s folder to separate sessions, models and attachments from temporary files. Preserve history and project assets."
        case .temp:return "These locations can contain active work. Inspect folders before moving anything. Quit the owning app first."
        case .dev:return "Dependencies, build output and developer tools. Verify source files and lockfiles before rebuilding. Use the project’s clean command when available."
        case .bin:return "Trash folders in this scan, including .Trash and .Trashes. Review and restore with Finder. This app never empties Trash."
        case .gaps:return "Unreadable paths are partial or unknown. Other volumes must be scanned separately. Cloud placeholders are flagged without requesting file contents. Symbolic links are listed in Explorer and never followed."
        default:return ""
        }
    }
    func filter(_ mutate:(inout Request)->Void){
        var q=r;mutate(&q);m.navigate(q,remember:false)
    }
    var filters:some View {
        HStack(spacing:8){
            TextField(r.page == .folder ? "Search subtree and press Return":"Filter names and press Return",text:$m.typed)
                .textFieldStyle(.roundedBorder).onSubmit{filter{$0.search=m.typed.trimmingCharacters(in:.whitespacesAndNewlines)}}
            if !r.search.isEmpty {Button{filter{$0.search=""}}label:{Image(systemName:"xmark.circle.fill")}.buttonStyle(.plain)}
            Menu(r.minimum==0 ? "All sizes":"≥ "+size(r.minimum)){
                ForEach([Int64(0),10_000_000,100_000_000,1_000_000_000,5_000_000_000],id:\.self){v in
                    Button(v==0 ? "All sizes":"≥ "+size(v)){filter{$0.minimum=v}}
                }
            }.frame(width:113)
            Menu(r.sort.rawValue){
                ForEach(SortOrder.allCases,id:\.self){v in Button(v.rawValue){filter{$0.sort=v}}}
            }.frame(width:151)
        }
    }
    var pages:some View {
        HStack {
            Text(m.rows.isEmpty ? "0 items":"\(countText(m.offset+1))–\(countText(min(m.rows.count,m.offset+m.pageSize))) of \(countText(m.rows.count))").monospacedDigit().foregroundStyle(muted)
            Spacer()
            if m.rows.count>m.pageSize {
                Button("First"){m.offset=0}.disabled(m.offset==0)
                Button("Previous"){m.offset=max(0,m.offset-m.pageSize)}.disabled(m.offset==0)
                Button("Next"){m.offset+=m.pageSize}.disabled(m.offset+m.pageSize>=m.rows.count)
                Button("Last"){m.offset=(m.rows.count-1)/m.pageSize*m.pageSize}.disabled(m.offset+m.pageSize>=m.rows.count)
            }
        }.font(.callout)
    }
    var owners:some View {
        VStack(alignment:.leading,spacing:7){
            Text("Files by owner").font(.headline)
            ForEach(s.owners.keys.sorted{ s.owners[$0]!.bytes>s.owners[$1]!.bytes },id:\.self){uid in
                let t=s.owners[uid]!
                Button{m.navigate(Request(page:.users,owner:uid))}label:{
                    HStack{
                        Label(m.username(uid),systemImage:"person.crop.circle").frame(width:170,alignment:.leading)
                        Meter(ratio:Double(t.bytes)/Double(max(1,s.nodes[0].bytes)))
                        Text(countText(t.count)+" files").frame(width:120,alignment:.trailing).foregroundStyle(muted)
                        Text(size(t.bytes)).bold().frame(width:100,alignment:.trailing)
                        Image(systemName:"chevron.right").font(.caption)
                    }.frame(height:25).contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
        }.panel()
    }
    var body:some View {
        VStack(alignment:.leading,spacing:15){
            Text(description).foregroundStyle(muted).fixedSize(horizontal:false,vertical:true)
            HStack(spacing:8){
                Image(systemName:"eye")
                Text("Select a file, then press Space to preview")
                Spacer()
                Text("↑ ↓ Browse   ·   Return Inspect").foregroundStyle(muted)
            }.font(.callout).foregroundStyle(.white.opacity(0.92))
            if r.page == .types && r.kind==nil { CategoryRows(m:m,s:s) }
            else {
                RelatedTools(m:m)
                if r.page == .dev {DeveloperPanel(m:m)}
                if r.page == .gaps {
                    HStack{
                        Button("Errors & mounts (\(countText(s.issues+s.mounts)))"){filter{$0.placeholders=false}}.disabled(!r.placeholders)
                        Button("Cloud (\(countText(s.clouds)))"){filter{$0.placeholders=true}}.disabled(r.placeholders)
                        Spacer()
                        Text(countText(s.links)+" links").foregroundStyle(muted)
                        Button("Access settings"){m.permissions()}
                    }
                }
                if r.page == .ideas {
                    let focus=(s.locations[.temp] ?? []).filter{s.nodes[$0].bytes>=100_000_000}.sorted{s.nodes[$0].bytes>s.nodes[$1].bytes}
                    if !focus.isEmpty {
                        VStack(alignment:.leading,spacing:5){
                            Text("Large locations to inspect").font(.headline).padding(.leading,9)
                            ForEach(focus.prefix(4),id:\.self){i in StorageRow(m:m,s:s,i:i,base:s.nodes[focus[0]].bytes)}
                        }.panel(10)
                    }
                    Text("Older files to review").font(.headline)
                }
                if r.page == .users && r.owner==nil {Text("Home folders & Shared").font(.headline)}
                if r.page == .folder && r.folder>0 {
                    HStack {
                        Button{m.open(Int(s.nodes[r.folder].parent))}label:{Label("Up",systemImage:"arrow.up")}
                        Text(size(s.nodes[r.folder].bytes)+" on disk").bold()
                        Spacer()
                        Button(m.pins.contains(s.path(r.folder)) ? "Unpin":"Track folder"){m.pin(s.path(r.folder))}
                        Button("Folder details"){m.selected=r.folder}
                        Button("Show in Finder"){m.reveal(r.folder)}
                    }
                }
                filters
                if m.busy || (m.enriching && [Page.dev,.renders,.remnants].contains(r.page)) {ProgressView("Organizing results…").frame(maxWidth:.infinity).padding(35)}
                else {
                    pages
                    if m.rows.isEmpty {
                        Text("No matching entries in this scan. Try a wider location or check Scan coverage.").frame(maxWidth:.infinity).padding(24).foregroundStyle(muted).panel()
                    } else {
                        LazyVStack(spacing:0) {
                            ForEach(m.rows.dropFirst(m.offset).prefix(m.pageSize),id:\.self){i in
                                StorageRow(m:m,s:s,i:i,base:s.nodes[m.rows.first ?? 0].bytes)
                                Divider().opacity(0.45)
                            }
                        }.panel(6)
                        if m.rows.count>m.pageSize {pages}
                    }
                    if r.page == .users && r.owner==nil { owners }
                }
            }
        }
    }
}
struct Inspector:View {
    @ObservedObject var m:StateModel
    let s:Storage
    let i:Int
    func line(_ label:String,_ value:String)->some View {
        HStack(alignment:.top){Text(label).foregroundStyle(muted).frame(width:138,alignment:.leading);Text(value).textSelection(.enabled);Spacer()}
    }
    var body:some View {
        let n=s.nodes[i]
        let reason=m.blocked(s,i)
        VStack(alignment:.leading,spacing:11){
            HStack{
                Image(systemName:n.dir ? "folder.fill":"doc.fill").foregroundStyle(accent).font(.title)
                Text(s.name(i)).font(.title2.bold()).lineLimit(2).truncationMode(.middle)
                Spacer()
                if s.previewable(i) != nil {
                    Button(m.previewURL == nil ? "Quick Look":"Hide preview"){m.previewURL = m.previewURL==nil ? s.previewable(i):nil}.keyboardShortcut(.space,modifiers:[])
                }
                Button("Done"){m.selected=nil}.keyboardShortcut(.cancelAction)
            }
            ScrollView {VStack(alignment:.leading,spacing:11){
            Text(s.path(i)).font(.system(size:12,design:.monospaced)).textSelection(.enabled).fixedSize(horizontal:false,vertical:true)
            Divider()
            if let url=m.previewURL {MediaPreview(url:url).frame(height:215).id(url)}
            VStack(alignment:.leading,spacing:9){
                SafetyNote(advice:m.advice(s,i,block:reason))
                if let keeper=m.protectedCopy[i],keeper != i {
                    Text("Keep on Mac").font(.callout.bold())
                    Text(s.path(keeper)).font(.system(size:12,design:.monospaced)).textSelection(.enabled).fixedSize(horizontal:false,vertical:true)
                    HStack{
                        Button("Show kept copy in Finder"){m.reveal(keeper)}
                        Text("Contents matched during comparison. Tags and linked media may differ.").font(.caption).foregroundStyle(muted).fixedSize(horizontal:false,vertical:true)
                    }
                } else if n.file && reason==nil && !m.stale && DuplicateCheck.allowed(s,i) {
                    Button("Open Duplicates…"){
                        m.selected=nil
                        if m.duplicateType != "All files" || n.logical<m.duplicateMin {
                            m.duplicateCheck=nil
                            m.duplicateType="All files"
                            if n.logical<m.duplicateMin {m.duplicateMin=1}
                        }
                        m.go(.copies)
                    }.disabled(m.running)
                }
            }.panel(12)
            line("Category",n.category)
            line("On disk",n.issue != 0 && n.bytes==0 ? "Unknown":size(n.bytes))
            line("Logical size",size(n.logical))
            line("Owner",m.username(n.uid))
            line("File identity","Device "+String(s.device)+"  ·  Inode "+String(n.ino))
            if let delta=m.deltaForPath(s.path(i)){line("Mac history",signedSize(delta))}
            if let f=m.watch.folders.first(where:{s.path(i)==$0.path || s.path(i).hasPrefix($0.path+"/")}) {
                if let source=m.watch.links[f.id] {line("Codex project",source.workspace);line("Session",source.session)}
                if let hit=m.watch.live.hits[f.id]?.first {line("Sampled use",hit.chain)}
                Button("Show process evidence"){m.selected=nil;m.watch.filter="All";m.watch.expanded=f.id;m.go(.processes)}
            }
            if n.modified>0 {line("Last modified",Date(timeIntervalSince1970:Double(n.modified)).formatted())}
            if let w=n.warning {line("Coverage",w)}
            if m.protectedPath(s.path(i)) {Label("Protected location",systemImage:"lock.fill").foregroundStyle(mint)}
            Text(s.advice(i)).font(.callout).fixedSize(horizontal:false,vertical:true).frame(maxWidth:.infinity,alignment:.leading).panel(12)
            if let cache=s.cacheTarget(i) {
                Text(cache+" • Quit the tool first. This moves the entire cache folder, including nested files. Offline installs or builds may need downloads.").foregroundStyle(.orange).fixedSize(horizontal:false,vertical:true)
            }

            }}.frame(maxHeight:415)
            HStack{
                Button(m.basket.contains(s.path(i)) ? "Unsave":"Save"){m.review(s.path(i))}.disabled(m.protectedPath(s.path(i)))
                Button("Protect"){m.protect(s.path(i));m.selected=nil}.disabled(m.protectedPath(s.path(i)))
                Button("Copy path"){m.copyPath(i)}
                Button("Show in Finder"){m.reveal(i)}
                Spacer()
                if n.dir && n.issue==0 && !n.cloud && !n.mount {Button("Explore"){m.selected=nil;m.open(i)}.buttonStyle(.borderedProminent)}
                if !n.dir || s.cacheTarget(i) != nil {Button("Move to Trash…",role:.destructive){m.confirm=true}.disabled(reason != nil || m.running)}
            }
        }.padding(24).frame(width:740)
        .alert(n.dir ? "Move this entire cache folder to Trash?" : "Move this file to Trash?",isPresented:$m.confirm){
            Button("Cancel",role:.cancel){}
            Button("Move to Trash",role:.destructive){m.trash(i)}
        }message:{Text(m.trashPrompt(s,i))}
    }
}
