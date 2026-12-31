import AppKit
import SwiftUI

// A static tinted rim and specular corner keep large scrolling surfaces cheap.
struct GlassCard:ViewModifier {
    let tint:Color
    let highlighted:Bool
    @Environment(\.accessibilityReduceTransparency) var solid
    @Environment(\.colorSchemeContrast) var contrast
    func body(content:Content)->some View {
        let shape=RoundedRectangle(cornerRadius:19,style:.continuous)
        content
            .background {
                ZStack {
                    if solid {shape.fill(Color(rgb:0x2D2645))}
                    shape.fill(LinearGradient(colors:[.white.opacity(0.132),.white.opacity(0.063)],startPoint:.topLeading,endPoint:.bottomTrailing))
                    shape.fill(RadialGradient(colors:[tint.opacity(highlighted ? 0.24:0.105),.clear],center:.topLeading,startRadius:0,endRadius:220))
                    if highlighted {shape.fill(.white.opacity(0.045))}
                }
            }
            .overlay {
                shape.strokeBorder(LinearGradient(colors:[.white.opacity(contrast == .increased ? 0.86:0.30),.white.opacity(0.105),tint.opacity(highlighted ? 0.58:0.23)],startPoint:.topLeading,endPoint:.bottomTrailing),lineWidth:1)
                    .allowsHitTesting(false)
            }
            .clipShape(shape).contentShape(shape)
    }
}
extension View {
    func glassCard(_ tint:Color,highlighted:Bool=false)->some View {
        modifier(GlassCard(tint:tint,highlighted:highlighted))
    }
}

enum ToolCatalog {
    static let items:[Page]=[.recent,.networkSpeed,.memory,.ai,.processes,.dev,.big,.copies,.renders,.temp,.ideas,.bin,.installed,.containers,.shared,.remnants,.localFiles,.online,.sync,.users,.folder,.hidden,.types,.map,.snapshots,.gaps,.guarded,.review,.monitor,.growth,.dashboard,.cloudRoots]
    static func search(_ text:String)->[Page]{
        let query=text.trimmingCharacters(in:.whitespacesAndNewlines)
        return items.filter{query.isEmpty || ($0 == .memory && "ram memory pressure swap free memory cleanup".localizedCaseInsensitiveContains(query)) || ($0 == .networkSpeed && "wifi wi-fi network speed speedtest bandwidth menu bar Mbps download upload".localizedCaseInsensitiveContains(query)) || ($0.rawValue+" "+$0.hint+" "+$0.hub.label).localizedCaseInsensitiveContains(query)}
    }
    // The gallery reads existing aggregates. Opening it never enumerates the disk.
    static func status(_ page:Page,_ m:StateModel)->String? {
        guard let value=rawStatus(page,m) else{return nil}
        if ["1 apps","1 files","1 homes","1 items","1 gaps","1 groups","1 readings"].contains(value) {return String(value.dropLast())}
        return value
    }
    private static func rawStatus(_ page:Page,_ m:StateModel)->String? {
        if page.needsIndex && m.storage == nil {return m.restoring ? "Opening…":"Scan needed"}
        switch page {
        case .recent:return m.recents.isEmpty ? "No saved scans":"\(m.recents.count) saved"
        case .guarded:return "\(countText(m.guarded.count)) protected"
        case .review:return "\(countText(m.basket.count)) selected"
        case .memory:return "On demand"
        case .networkSpeed:return "Live"
        case .monitor:return m.interval>0 ? "Every \(m.interval) h":"Manual"
        case .growth,.sync:return "\(countText(m.history.count)) readings"
        case .processes:return m.watch.prefix+"*"
        case .copies:return m.duplicateCheck.map{countText($0.results.count)+" groups"}
        case .renders:return m.analysis.map{countText($0.renders.count)+" items"}
        case .remnants:return m.analysis.map{countText($0.leftovers.count)+" items"}
        default:break
        }
        guard let s=m.storage else{return nil}
        switch page {
        case .ai:return size(s.categories[6].bytes+s.categories[7].bytes)
        case .dev:return size(s.categories[4].bytes+s.categories[5].bytes+s.categories[11].bytes)
        case .temp:return size(s.categories[1].bytes+s.categories[2].bytes+s.categories[3].bytes)
        case .bin:return size(s.categories[8].bytes)
        case .big:return countText(s.largeCount)+" files"
        case .ideas:return countText(s.ideasCount)+" items"
        case .installed:return countText(s.apps.count)+" apps"
        case .containers:return countText(s.containers.count)+" items"
        case .shared:return countText(s.shared.count)+" shared"
        case .localFiles:return size(s.localCloud.bytes)
        case .online:return countText(s.clouds)+" items"
        case .users:return countText(s.homes.count)+" homes"
        case .folder:return countText(s.files)+" files"
        case .hidden:return countText(s.hiddenRoots.count)+" items"
        case .gaps:return s.coverage.compact
        case .map,.types,.dashboard:return size(s.nodes[0].bytes)
        default:return nil
        }
    }
}
struct ToolsView:View {
    @ObservedObject var m:StateModel
    @FocusState var focused:Bool
    var body:some View {
        let results=ToolCatalog.search(m.toolSearch)
        let matching=results.filter{m.favourites.contains($0.rawValue)}+results.filter{!m.favourites.contains($0.rawValue)}
        VStack(alignment:.leading,spacing:24){
            HStack(spacing:20){
                VStack(alignment:.leading,spacing:8){
                    HStack(spacing:12){
                        SettingsLink{Image(systemName:"gearshape.fill").font(.title2)}.buttonStyle(.plain).accessibilityLabel("Appearance settings").help("Appearance · ⌘,")
                        Text("All tools").font(.system(size:43,weight:.regular)).tracking(-0.3)
                    }
                    if let s=m.storage,let time=m.lastScan {
                        HStack(spacing:8) {
                            Button {m.go(.recent)}label:{
                                Text((s.restored ? "Saved  ·  ":"Scanned  ·  ")+time.formatted(date:.abbreviated,time:.shortened))
                            }.buttonStyle(.plain).foregroundStyle(muted).help(m.scanNote)
                            if s.coverage.direct>0 {
                                Button {m.go(.gaps)}label:{
                                    Label(s.coverage.compact,systemImage:"shield.lefthalf.filled")
                                }.buttonStyle(.plain).foregroundStyle(amber).help("See skipped locations and read errors")
                            }
                        }.font(.system(size:14)).fixedSize(horizontal:false,vertical:true)
                        if m.stale {Text("Results predate a move to Trash. Press ⌘R to update.").font(.callout).foregroundStyle(amber)}
                    }else{
                        Text("Explore storage, track growth and review files.").font(.system(size:17)).foregroundStyle(muted)
                            .fixedSize(horizontal:false,vertical:true)
                    }
                }
                Spacer(minLength:0)
                HStack(spacing:9){
                    Image(systemName:"magnifyingglass").foregroundStyle(muted).accessibilityHidden(true)
                    TextField("Search tools…",text:$m.toolSearch).textFieldStyle(.plain).focused($focused)
                        .onSubmit{if let first=matching.first{m.go(first)}}
                    if !m.toolSearch.isEmpty{
                        Button{m.toolSearch="";focused=true}label:{Image(systemName:"xmark.circle.fill")}
                            .buttonStyle(.plain).accessibilityLabel("Clear search")
                    }
                }.font(.system(size:15)).padding(.horizontal,13).frame(width:235,height:41)
                    .background(.white.opacity(0.12),in:RoundedRectangle(cornerRadius:12))
                    .overlay(RoundedRectangle(cornerRadius:12).stroke(.white.opacity(focused ? 0.38:0.18)))
            }
            HStack{
                Text("\(matching.count) of \(ToolCatalog.items.count) tools").foregroundStyle(muted)
                Spacer()
                if !m.favourites.isEmpty {Label("Favourites first",systemImage:"star.fill").foregroundStyle(amber)}
                ScanMenu(m:m).disabled(m.running)
            }.font(.callout)
            if matching.isEmpty {
                ContentUnavailableView.search(text:m.toolSearch)
            }else{
                LazyVGrid(columns:[GridItem(.adaptive(minimum:237),spacing:16)],spacing:16){
                    ForEach(matching,id:\.self){p in
                        ToolCard(page:p,status:ToolCatalog.status(p,m)){m.go(p)}
                            .overlay(alignment:.bottomLeading){
                                Button{m.toggleFavourite(p)}label:{
                                    Image(systemName:m.favourites.contains(p.rawValue) ? "star.fill":"star")
                                        .foregroundStyle(m.favourites.contains(p.rawValue) ? amber:muted)
                                        .frame(width:32,height:32)
                                }.buttonStyle(.plain).padding(17).help("Toggle favourite").accessibilityLabel("Toggle favourite "+p.rawValue)
                            }
                    }
                }
            }
        }.onAppear{focused=true}
    }
}

struct ToolCard:View {
    let page:Page
    let status:String?
    let open:()->Void
    @StateObject private var hover=HoverState()
    @Environment(\.accessibilityReduceMotion) private var reduced
    var body:some View{
        let tint=page.hub.colors[4]
        Button(action:open){
            VStack(alignment:.leading,spacing:0){
                HStack(spacing:10){
                    TaskBadge(page:page,theme:page.hub,edge:40)
                    Spacer(minLength:0)
                    if let status {
                        Text(status).font(.system(size:13,weight:.medium)).monospacedDigit()
                            .lineLimit(1).truncationMode(.middle).foregroundStyle(.white.opacity(0.85)).help(status)
                    }
                }
                Text(page.rawValue).font(.system(size:17,weight:.semibold)).padding(.top,19)
                Text(page.hint).font(.system(size:14.5)).foregroundStyle(muted).lineSpacing(3)
                    .fixedSize(horizontal:false,vertical:true).padding(.top,8)
                Spacer(minLength:10)
                HStack{
                    Spacer()
                    Text("Open").font(.system(size:14,weight:.medium)).foregroundStyle(Color(rgb:0x21152E))
                        .padding(.horizontal,16).frame(height:32).background(.white.opacity(hover.active ? 1:0.91),in:RoundedRectangle(cornerRadius:9))
                }
            }.multilineTextAlignment(.leading).frame(maxWidth:.infinity,minHeight:187,alignment:.leading)
                .padding(21).glassCard(tint,highlighted:hover.active)
        }.buttonStyle(Press()).onHover{hover.active=$0}.animation(reduced ? nil:.easeOut(duration:0.12),value:hover.active)
            .accessibilityLabel("Open "+page.rawValue).accessibilityValue(status ?? "").accessibilityHint(page.hint)
    }
}
