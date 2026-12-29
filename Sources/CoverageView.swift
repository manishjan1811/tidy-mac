import SwiftUI
import AppKit
import Darwin

extension CoverageKind {
    var icon:String {
        switch self {
        case .scanned:return "checkmark.circle.fill"
        case .access:return "key.fill"
        case .system:return "lock.shield.fill"
        case .restricted:return "lock.fill"
        case .cloud:return "icloud.fill"
        case .virtual:return "network"
        case .volume:return "externaldrive.fill"
        case .changed:return "arrow.clockwise.circle.fill"
        case .partial:return "circle.lefthalf.filled"
        case .failure:return "exclamationmark.triangle.fill"
        case .link:return "link"
        }
    }
    var tint:Color {
        switch self {
        case .scanned:return mint
        case .access,.changed:return amber
        case .failure:return salmon
        case .partial,.restricted,.link:return muted
        case .cloud,.volume,.virtual:return lilac
        case .system:return accent
        }
    }
}

private final class CountState:ObservableObject {
    @Published var result:CoverageCounts?
}
private struct CountKey:Hashable {
    let storage:ObjectIdentifier
    let index:Int
}

// Shared between the full inspector, sidebar and scoped manager. No traversal
// of live directories and no work on the UI thread for a large subtree.
private struct CoverageScope<Body:View>:View {
    let s:Storage
    let i:Int
    let content:(CoverageCounts)->Body
    @StateObject private var state=CountState()
    var body:some View {
        Group{
            if i==0 {content(s.coverage)}
            else if let stats=state.result {content(stats)}
            else {ProgressView("Counting indexed entries…").controlSize(.small)}
        }.id(CountKey(storage:ObjectIdentifier(s),index:i)).task(id:CountKey(storage:ObjectIdentifier(s),index:i)){
            guard i>0 else{return}
            state.result=nil
            let worker=Task.detached(priority:.utility){s.coverageCounts(i,includeRoot:false)}
            let value=await withTaskCancellationHandler(operation:{await worker.value},onCancel:{worker.cancel()})
            if !Task.isCancelled {state.result=value}
        }
    }
}

struct CoverageAccess:View {
    @ObservedObject var m:StateModel
    @ObservedObject var status:AccessStatus
    var body:some View {
        ViewThatFits(in:.horizontal){
            HStack(spacing:10){badge;Spacer();controls}
            VStack(alignment:.leading,spacing:8){badge;controls}
        }.onAppear {
            if !status.checkingDisk && Date().timeIntervalSince(status.lastChecked ?? .distantPast)>15 {status.check()}
        }.onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)){_ in
            if !m.accessPresented {status.check()}
        }
    }
    private var badge:some View {
        Label(status.checkingDisk ? "Checking access…":status.disk == .readable ? "Protected folders readable":status.disk == .limited ? "Check protected folder access":"Access unconfirmed",systemImage:status.disk == .readable ? "checkmark.shield.fill":"shield.lefthalf.filled")
            .font(.system(size:13,weight:.semibold)).foregroundStyle(status.disk == .readable ? mint:amber)
            .help("Current readability probe of Mail and Messages. macOS controls Full Disk Access. Saved results retain the permissions at scan time.")
    }
    private var controls:some View {
        HStack{
            Button("Recheck access"){status.check()}.disabled(status.checkingDisk || status.requesting)
            Button("Permissions…"){m.permissions()}
        }.controlSize(.small)
    }
}

struct CoverageDashboard:View {
    @ObservedObject var m:StateModel
    let s:Storage
    @Environment(\.colorScheme) private var scheme
    private var scope:Int {m.req.folder}
    private var chosen:CoverageKind? {m.req.placeholders ? .cloud:m.req.coverageFilter}
    private func select(_ category:CoverageKind?){
        var q=m.req
        q.coverageFilter=category;q.placeholders=false
        q.minimum=0;q.fileGroup="All";q.ageDays=0;q.search=""
        m.onlyChecked=false
        if category==nil,let last=m.trail.last,last.page == .gaps,last.folder==q.folder,last.coverageFilter==nil {
            m.back()
        }else{m.navigate(q,remember:category != nil && chosen==nil)}
    }
    private func metric(_ kind:CoverageKind,_ value:Int)->some View {
        let active=chosen==kind
        let tint=kind.tint
        let shape=RoundedRectangle(cornerRadius:12,style:.continuous)
        return Button{select(kind)}label:{
            VStack(alignment:.leading,spacing:6){
                HStack(spacing:5){
                    Image(systemName:kind.icon).foregroundStyle(tint).accessibilityHidden(true)
                    Text(kind.title).font(.system(size:12,weight:.medium)).lineLimit(1).minimumScaleFactor(0.8)
                }
                Text(countText(value)).monospacedDigit().font(.system(size:20,weight:.semibold,design:.rounded))
            }.padding(.horizontal,11).padding(.vertical,10).frame(maxWidth:.infinity,alignment:.leading)
                .background((active ? accent.opacity(0.13):Color.primary.opacity(scheme == .dark ? 0.085:0.04)),in:shape)
                .overlay(shape.strokeBorder(active ? accent:Color.primary.opacity(0.1),lineWidth:active ? 1.6:0.8))
                .contentShape(shape)
        }.buttonStyle(.plain).help(kind.reason)
         .accessibilityLabel(kind.title).accessibilityValue(countText(value))
         .accessibilityAddTraits(active ? .isSelected:[])
    }
    private func line(_ kinds:[CoverageKind],_ stats:CoverageCounts)->some View {
        HStack(spacing:8){
            ForEach(kinds){kind in metric(kind,stats[kind])}
        }
    }
    private func board(_ stats:CoverageCounts)->some View {
        VStack(alignment:.leading,spacing:12){
            CoverageAccess(m:m,status:m.accessStatus)
            HStack(spacing:10){
                VStack(alignment:.leading,spacing:4){
                    Text(scope==0 ? "Coverage by outcome":"Inside "+s.name(scope)).font(.system(size:20,weight:.semibold)).lineLimit(1).truncationMode(.middle)
                    Text(countText(stats.total)+" indexed  ·  "+countText(stats.attention)+" to review").font(.callout).foregroundStyle(muted)
                }
                Spacer()
                if scope>0 {Button("All locations"){m.navigate(Request(page:.gaps))}}
                else {
                    Button("Retry unreadable"){m.start(s.root,recheck:true)}
                        .disabled(m.running || stats.attention+stats[.restricted]==0)
                        .help("Recheck access, restricted, changed and failed entries alongside journal changes. A full scan may be required if the journal is unavailable.")
                }
            }
            if let chosen {
                HStack {
                    Label(chosen.title,systemImage:chosen.icon).font(.headline).foregroundStyle(chosen.tint)
                    Text(countText(stats[chosen])).monospacedDigit()
                    Spacer()
                    Button("All categories"){select(nil)}
                }
            }else{
                ViewThatFits(in:.horizontal){
                    VStack(spacing:8){
                        line([.scanned,.partial,.cloud,.link],stats)
                        line([.system,.restricted,.virtual,.volume],stats)
                        line([.access,.changed,.failure],stats)
                    }.frame(minWidth:630)
                    VStack(spacing:8){
                        line([.scanned,.partial,.cloud],stats)
                        line([.system,.restricted,.access],stats)
                        line([.virtual,.volume,.link],stats)
                        line([.changed,.failure],stats)
                    }
                }
                Text("Exceptions and volume boundaries · "+countText(stats.direct)).font(.headline)
            }
            if stats.cloudParents>0 && (chosen==nil || chosen == .partial){
                Label(countText(stats.cloudParents)+(stats.cloudParents==1 ? " folder is partial":" folders are partial")+" only because of online-only entries. No additional permission is needed for those placeholders.",systemImage:"icloud")
                    .font(.callout).foregroundStyle(muted).fixedSize(horizontal:false,vertical:true)
            }
            Text(chosen?.reason ?? "These paths were inaccessible or outside the selected volume. Online-only entries, links and partial parents have their own filters.")
                .font(.callout).foregroundStyle(muted).fixedSize(horizontal:false,vertical:true)
            DisclosureGroup("How to read these results"){
                VStack(alignment:.leading,spacing:8){
                    Text("Each indexed entry appears in one category. A partial parent is listed once, even if many children were skipped. Unknown contents cannot be counted.")
                    Text("To review includes permission checks, changed paths and scan issues. System and service restrictions can remain even with Full Disk Access.")
                    Text("Access is checked now. Counts reflect the scan date. A full scan after granting access can discover previously invisible items.")
                    if let report=m.refreshSummary,let attempts=report.retries {
                        Text("Automatic retries · \(attempts) attempted, \(report.recovered ?? 0) recovered")
                    }
                    Text("Raw scanner errors across this index · \(s.issues)").monospacedDigit()
                    Button("Full scan of this location"){m.start(s.root,force:true)}.disabled(m.running)
                }.padding(.vertical,8).frame(maxWidth:.infinity,alignment:.leading).font(.callout)
            }
        }
    }
    var body:some View {
        CoverageScope(s:s,i:scope){stats in board(stats)}
    }
}

struct CoverageDetails:View {
    @ObservedObject var m:StateModel
    let s:Storage
    let i:Int
    var body:some View {
        let kind=s.coverageKind(i)
        let n=s.nodes[i]
        VStack(alignment:.leading,spacing:9){
            Label(s.coverageWarning(i) ?? kind.title,systemImage:kind.icon).font(.headline).foregroundStyle(kind.tint)
            Text(kind.reason).font(.callout).fixedSize(horizontal:false,vertical:true)
            if n.dir && kind == .partial {
                CoverageScope(s:s,i:i){stats in
                    VStack(alignment:.leading,spacing:6){
                        Text("\(countText(stats[.scanned])) fully indexed · \(countText(stats.skipped)) skipped").font(.callout.weight(.semibold))
                        if stats.direct==0 && stats[.cloud]>0 {Text("The missing content is online only. No permission change is needed.").font(.callout).foregroundStyle(mint)}
                        Text(size(n.bytes)+" measured on disk").font(.callout).foregroundStyle(muted)
                        ForEach(CoverageKind.allCases.filter{$0 != .scanned && $0 != .partial && stats[$0]>0}){k in
                            Button{
                                m.selected=nil
                                m.navigate(Request(page:.gaps,folder:i,coverageFilter:k))
                            }label:{
                                HStack{
                                    Label(k.title,systemImage:k.icon)
                                    Spacer()
                                    Text(countText(stats[k])).monospacedDigit()
                                    Image(systemName:"chevron.right").font(.caption)
                                }.contentShape(Rectangle())
                            }.buttonStyle(.plain).foregroundStyle(k.tint)
                        }
                        if stats[.partial]>0 {
                            Text("\(countText(stats[.partial])) partial subfolders · counted separately").font(.caption).foregroundStyle(muted)
                        }
                    }
                }
            }
            DisclosureGroup("Technical details"){
                Text(s.technicalDetail(i)).font(.system(.caption,design:.monospaced)).textSelection(.enabled).fixedSize(horizontal:false,vertical:true)
            }
            if kind == .access {
                Button("Check Tidy access"){m.selected=nil;DispatchQueue.main.async{m.permissions()}}
            }else if kind == .changed || kind == .failure {
                Button("Retry unreadable"){m.selected=nil;DispatchQueue.main.async{m.start(s.root,then:.gaps,recheck:true)}}.disabled(m.running)
            }
            if m.req.page != .gaps {
                Button("Scan coverage"){
                    m.selected=nil
                    m.navigate(Request(page:.gaps,folder:kind == .partial ? i:0,coverageFilter:kind == .partial ? nil:kind))
                }
            }
        }.frame(maxWidth:.infinity,alignment:.leading).panel(12)
    }
}
