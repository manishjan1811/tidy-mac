import SwiftUI

extension StateModel {
    func review(_ fact:Fact){
        if fact.page.isHero {summary(fact.art)}
        else if let group=fact.group {growth(group)}
        else {go(fact.page)}
    }

    var growthAmount:String {
        let samples=comparison.samples
        guard samples.count>1,let a=samples.first,let b=samples.last else{return "Needs 2 scans"}
        return signedSize(b.total-a.total)
    }

    func resultCards(_ hub:Hub,_ s:Storage)->[Fact] {
        let list=facts(hub)
        switch hub {
        case .home:
            return [Fact("Cleanup",.clean,size(s.categories[1].bytes+s.categories[2].bytes+s.categories[3].bytes),.clean),
                    Fact("Protection",.protect,countText(guarded.count),.safety),
                    Fact("Growth",.growth,growthAmount,.changes),
                    Fact("Applications",.apps,countText(s.apps.count),.apps),
                    Fact("Files",.files,countText(s.files),.media)]
        case .growth:
            let repeated=comparison.lines.filter{$0.hits>1}.count
            return [Fact("Recurring growth",.growth,countText(repeated),.growth,"All"),
                    Fact("Process evidence",.activity,watch.prefix+"*",.processes)]
        case .protect:return [list[0],list[2]]
        case .files:return [list[1],list[0],list[2]]
        case .map:return list
        case .cloud:return [Fact("Synced folders",.cloud,countText(s.cloudRoots.count),.cloudRoots)]+list
        default:return list
        }
    }
}

private struct CardReveal:ViewModifier {
    let position:Int
    @StateObject private var arrival=HoverState()
    @Environment(\.accessibilityReduceMotion) var reduced
    func body(content:Content)->some View {
        content.opacity(arrival.active || reduced ? 1:0)
            .offset(y:arrival.active || reduced ? 0:9)
            .onAppear{
                if reduced {arrival.active=true}
                else {withAnimation(.easeOut(duration:0.23).delay(Double(position)*0.032)){arrival.active=true}}
            }
    }
}

private struct ResultCard:View {
    let fact:Fact
    let note:String
    let index:Int
    let action:()->Void
    @Environment(\.accessibilityReduceTransparency) var solid
    @StateObject private var hover=HoverState()
    @FocusState private var focus:Bool
    @Environment(\.accessibilityReduceMotion) private var reduced
    private func contents(_ w:CGFloat,_ h:CGFloat,_ tall:Bool,_ side:CGFloat,_ inset:CGFloat)->some View {
        let titleWidth:CGFloat=tall ? w-inset*2:w-side*0.71-inset
        return VStack(alignment:.leading,spacing:5){
                        Text(fact.title).font(.system(size:17,weight:.semibold)).lineLimit(2)
                            .frame(maxWidth:titleWidth,alignment:.leading)
                        Spacer(minLength:4)
                        Text(fact.value).font(.system(size:h<175 ? 24:30,weight:.medium)).monospacedDigit()
                            .minimumScaleFactor(0.66).lineLimit(1).shadow(color:.black.opacity(0.26),radius:4)
                        foot
                    }.padding(inset)
    }
    var foot:some View {
        HStack(alignment:.center,spacing:10) {
                            Text(note).foregroundStyle(muted).font(.system(size:13))
                                .lineLimit(2).fixedSize(horizontal:false,vertical:true)
                            Spacer(minLength:0)
                            Text("Review").font(.system(size:13,weight:.semibold)).fixedSize()
                                .padding(.horizontal,14).frame(height:30)
                                .background(.white.opacity(hover.active ? 0.29:0.16),in:RoundedRectangle(cornerRadius:10))
                        }
    }
    private var surface:some View {
        let top:Color=Color.white.opacity(hover.active ? 0.24:0.16)
        let base:Color=solid ? Color(rgb:0x322949):Color.black.opacity(0.09)
        return LinearGradient(colors:[top,Color.white.opacity(0.06)],startPoint:.topLeading,endPoint:.bottomTrailing)
            .background(base)
    }
    private func panelView(_ w:CGFloat,_ h:CGFloat)->some View {
        let tall=h>300 && h>w*0.9 && (fact.page == .temp || fact.page == .installed || fact.page == .copies)
        let shape=RoundedRectangle(cornerRadius:17,style:.continuous)
        let side:CGFloat=min(w*0.58,h*(tall ? CGFloat(0.54):CGFloat(0.74)))
        let inset:CGFloat=h<175 ? 16:21
        let x:CGFloat=tall ? w/2:w-side*0.36
        let y:CGFloat=tall ? h*0.42:side*0.34
        let color:Color=fact.art.colors[3].opacity(0.36)
        let stroke:Color=Color.white.opacity(focus ? 0.95:hover.active ? 0.49:0.19)
        return ZStack(alignment:.topLeading){
            surface
            RadialGradient(colors:[color,Color.clear],center:.topTrailing,startRadius:0,endRadius:side*1.7)
            StudioArt(hub:fact.art,edge:side)
                .shadow(color:fact.art.colors[4].opacity(0.27),radius:14)
                .scaleEffect(hover.active && !reduced ? 1.045:1)
                .position(x:x,y:y)
            contents(w,h,tall,side,inset)
        }.frame(width:w,height:h).clipShape(shape)
            .overlay(shape.strokeBorder(stroke,lineWidth:focus ? 2:1)).contentShape(shape)
            .animation(reduced ? nil:.easeOut(duration:0.16),value:hover.active)
    }
    private var description:String { [fact.title,fact.value,note].joined(separator:" · ") }
    private func control(_ dimensions:CGSize)->some View {
        Button(action:action){panelView(dimensions.width,dimensions.height)}
            .buttonStyle(.plain)
            .foregroundStyle(Color.white)
            .onHover { value in hover.active=value }
            .focused($focus).focusEffectDisabled()
            .accessibilityLabel(Text("Review \(description)"))
            .help(Text(description))
    }
    var body:some View {
        GeometryReader { geo in control(geo.size) }.modifier(CardReveal(position:index))
    }
}

struct SummaryScene:View {
    @ObservedObject var m:StateModel
    let s:Storage
    let hub:Hub
    @StateObject private var showDetails=HoverState()
    var cards:[Fact] {m.resultCards(hub,s)}
    var heading:String {
        switch hub {
        case .home:return size(s.nodes[0].bytes)+" on disk across "+countText(s.files)+" files"
        case .clean:
            let amount=(1...8).reduce(s.categories[11].bytes){$0+s.categories[$1].bytes}
            return size(amount)+" across cleanup categories"
        case .apps:return s.apps.count==1 ? "1 application found":countText(s.apps.count)+" applications found"
        case .protect:return s.coverage.attention>0 ? s.coverage.compact : s.coverage.skipped>0 ? "Some locations were skipped":"All indexed entries were read"
        case .files:return s.files==1 ? "1 file in this location":countText(s.files)+" files in this location"
        case .growth:return m.comparison.samples.count>1 ? m.growthAmount+" net change on Mac data":"Track growth across Mac data scans"
        case .map:return size(s.nodes[0].bytes)+" mapped on disk"
        case .cloud:return size(s.localCloud.bytes)+" stored locally in synced folders"
        default:return hub.label
        }
    }
    var mainAction:String {
        switch hub {
        case .home:return "Storage breakdown"
        case .clean:return "Review cleanup ideas"
        case .apps:return "Manage applications"
        case .protect:return "Manage protected locations"
        case .growth:return "View all growth"
        case .files:return "Review all files"
        case .map:return "Explore storage map"
        case .cloud:return "Explore synced folders"
        default:return "Review"
        }
    }
    func note(_ f:Fact)->String {
        switch f.page {
        case .clean:return "Caches, temporary files and logs"
        case .safety:return "Protected locations"
        case .changes:return "Mac data history"
        case .apps:return "Application bundles"
        case .media:return s.largeCount==1 ? "1 file of 1 MB or more":countText(s.largeCount)+" files of 1 MB or more"
        case .guarded:return "Locations protected from moves to Trash"
        case .gaps:return "Inspect skipped paths"
        case .growth:return "Paths that grew more than once"
        case .processes:return "PID and workspace links"
        case .copies:return m.duplicateRunning ? "Comparison in progress":m.duplicateCheck==nil ? "Opt in to byte comparison":"Verified groups from this comparison"
        case .big:return "1 MB or more on disk"
        case .renders:return "Review exports and proxies before moving originals"
        case .temp:return "Allocated space, including recent files"
        case .ai:return "Keep assistant sessions"
        case .dev:return "Build output and dependencies"
        case .bin:return "Already in Trash"
        case .installed:return "Bundles under this location"
        case .shared:return "May be used by several apps"
        case .remnants:return "Check ownership before removal"
        case .localFiles:return "Resident file data only"
        case .online:return "Placeholders stay online"
        case .sync:return "Mac data history"
        default:return f.page.hint
        }
    }
    func card(_ data:[Fact],_ i:Int)->some View {
        let f=data[i]
        return ResultCard(fact:f,note:note(f),index:i){m.review(f)}
    }
    var scope:some View {
        HStack(spacing:10) {
            Button{showDetails.active.toggle()}label:{
                HStack(spacing:6){
                    Image(systemName:"info.circle")
                    Text(shortPath(s.root)).lineLimit(1).truncationMode(.middle).frame(maxWidth:235)
                    Text((s.restored ? "· Saved · ":"· ")+((m.lastScan ?? s.date).formatted(date:.abbreviated,time:.shortened)))
                        .lineLimit(1).fixedSize()
                }
            }.buttonStyle(.plain).help(s.root).popover(isPresented:$showDetails.active){
                VStack(alignment:.leading,spacing:9){
                    Text(s.root).font(.headline).textSelection(.enabled)
                    Text(m.scanNote)
                    if let report=m.refreshSummary {
                        Text(report.label)
                        if let reason=report.reason {Text(reason)}
                    }
                    Text("\(s.links) links · \(s.mounts) mounts · \(s.clouds) online-only entries")
                    Text("On-disk totals can include shared blocks. Review items individually before moving them to Trash.")
                }.padding(18).frame(width:365)
            }
            if m.stale {Text("Refresh after Trash").foregroundStyle(amber)}
            else if m.savingIndex {Text("Saving…")}
            else if m.enriching {Text("Analysing…")}
            Button{m.go(.gaps)}label:{
                Label(s.coverage.compact,systemImage:s.coverage.attention>0 ? "exclamationmark.triangle.fill":"list.bullet")
            }.foregroundStyle(s.coverage.attention>0 ? amber:.white).buttonStyle(.plain)
        }.font(.system(size:13,weight:.medium)).foregroundStyle(muted).lineLimit(1)
    }
    var primary:some View {
        Button{m.performPrimary()}label:{
            Text(mainAction).font(.system(size:14,weight:.semibold)).fixedSize().padding(.horizontal,18)
                .frame(height:36).foregroundStyle(Color(rgb:0x211735))
                .background(.white.opacity(0.96),in:RoundedRectangle(cornerRadius:12))
        }.buttonStyle(Press()).disabled(m.running)
    }
    var title:some View {
        Text(heading).font(.system(size:24,weight:.medium)).lineLimit(1).minimumScaleFactor(0.75)
    }
    var subheading:String {
        switch hub {
        case .protect:
            let state=m.facts(.protect)[1].value
            return "Workspace monitoring · "+state+"   •   File access and protection rules only"
        case .growth:
            let samples=m.comparison.samples
            guard let first=samples.first,let last=samples.last else{return "Scan Mac data twice to compare project, app and temporary storage."}
            let range=first.date.formatted(date:.abbreviated,time:.shortened)+" – "+last.date.formatted(date:.abbreviated,time:.shortened)
            return "\(samples.count) readings · "+range+" · "+size(last.total)+" now"+(samples.contains{$0.errors>0} ? " · Partial coverage":"")
        case .files:return "Preview with Space. Review any duplicate before moving it to Trash."
        case .clean:return "Category totals include active files and personal data. Only reviewed items can be moved."
        case .apps:return "Shared files can belong to several applications."
        case .cloud:return "Local metadata only. No downloads or remote changes."
        default:return ""
        }
    }
    @ViewBuilder var links:some View {
        HStack(spacing:18){
            primary
            if hub == .protect {Button("Active workspaces"){m.go(.processes)}}
            if hub == .growth {
                Button("Projects"){m.growth("Projects")}
                Button("Apps"){m.growth("Apps")}
                Button("Temp patterns"){m.growth("Temp patterns")}
                if s.root != dataRoot {Button("Scan Mac data"){m.start(dataRoot)}.disabled(m.running)}
            }

        }.controlSize(.large)
    }
    var body:some View {
        GeometryReader { geo in
            let data=cards
            let h=geo.size.height-30,w=geo.size.width-64
            let gap:CGFloat=16
            let third=(w-gap*2)/3
            VStack(spacing:0){
                scope.frame(height:27)
                if hub == .home {
                    ZStack {title.padding(.horizontal,165);HStack{Spacer();primary}}.frame(height:63)
                    Spacer().frame(height:12)
                    VStack(spacing:gap) {
                        HStack(spacing:gap){card(data,0);card(data,1);card(data,2)}
                        HStack(spacing:gap){card(data,3);card(data,4)}
                    }
                }else if hub == .clean || hub == .apps || hub == .files {
                    VStack(spacing:12){title;Text(subheading).foregroundStyle(muted);primary}
                        .frame(height:min(185,h*0.3))
                    HStack(spacing:gap){
                        card(data,0).frame(width:third)
                        VStack(spacing:gap){
                            card(data,1)
                            if hub == .files {card(data,2)}
                            else {HStack(spacing:gap){card(data,2);card(data,3)}}
                        }
                    }
                }else if hub == .map {
                    MapSummary(m:m,s:s,heading:heading,open:{m.go(.map)})
                }else if hub == .cloud {
                    HStack(spacing:32) {
                        VStack(spacing:14) {
                            StudioArt(hub:hub,edge:min(248,h*0.43))
                            title
                            Text(subheading).foregroundStyle(muted)
                            primary
                        }.frame(width:w*0.46)
                        VStack(spacing:12) {
                            ForEach(data){f in
                                Button{m.review(f)}label:{
                                    HStack(spacing:15){
                                        TaskBadge(page:f.page,theme:hub,edge:34,group:nil)
                                        VStack(alignment:.leading,spacing:4){
                                            Text(f.title).font(.system(size:17,weight:.semibold))
                                            Text(note(f)).font(.callout).foregroundStyle(muted)
                                        }
                                        Spacer()
                                        Text(f.value).monospacedDigit().font(.headline)
                                        Image(systemName:"chevron.right").font(.caption)
                                    }.panel(18).contentShape(Rectangle())
                                }.buttonStyle(.plain)
                            }
                            if let root=s.cloudRoots.first ?? s.cloudSpans.first?.lowerBound {
                                Text(shortPath(s.path(root))).lineLimit(1).truncationMode(.middle).help(s.path(root)).textSelection(.enabled)
                            }else{Text("No provider folders found in this scope.").foregroundStyle(muted)}
                        }
                    }.frame(maxHeight:.infinity)
                }else{
                    VStack(spacing:14){
                        StudioArt(hub:hub,edge:min(185,h*0.28))
                        title
                        Text(subheading).foregroundStyle(muted).lineLimit(2)
                        links
                    }.frame(maxHeight:.infinity)
                    HStack(spacing:gap){
                        card(data,0).frame(width:third*2+gap)
                        card(data,1)
                    }.frame(height:min(240,h*0.33))
                }
            }.frame(width:w,height:h).padding(.horizontal,32)
        }
    }
}

private struct MapSummary:View {
    @ObservedObject var m:StateModel
    let s:Storage
    let heading:String
    let open:()->Void
    final class Hover:ObservableObject {@Published var id:Int?}
    @StateObject private var highlight=Hover()
    var body:some View {
        let tiles=StorageMap(m:m,s:s).items
        let shown=Array(tiles.prefix(6))
        VStack(spacing:15){
            Text(heading).font(.system(size:24,weight:.medium))
            HStack(spacing:18) {
                Button("Tiles"){m.mapMode="Tiles";open()}
                Button("Radial"){m.mapMode="Radial";open()}
                ForEach(m.facts(.map)){fact in Button(fact.title){m.review(fact)}}
            }.controlSize(.large)
            if tiles.isEmpty {
                StudioArt(hub:.map,edge:160)
                Text("No allocated data visible. Check the scan coverage or choose another location.")
            }else{
                HStack(spacing:26){
                    GeometryReader {geo in
                        let frames=Tile.layout(tiles,in:geo.frame(in:.local))
                        ZStack(alignment:.topLeading){
                            ForEach(frames.indices,id:\.self){k in
                                tile(frames[k],k)
                            }
                        }
                    }
                    VStack(spacing:8){
                        ForEach(Array(shown.enumerated()),id:\.element.id){k,t in
                            Button{select(t.id)}label:{
                                HStack {
                                    Circle().fill(palette[k%palette.count]).frame(width:10,height:10)
                                    Text(name(t.id)).lineLimit(1).truncationMode(.middle)
                                    Spacer()
                                    Text(size(t.bytes)).monospacedDigit()
                                }.padding(10).background(.white.opacity(highlight.id==t.id ? 0.22:0.08),in:RoundedRectangle(cornerRadius:9))
                            }.buttonStyle(.plain).onHover{highlight.id=$0 ? t.id:nil}
                        }
                        Button("All items in Explorer"){m.open(0)}
                    }.frame(maxWidth:335)
                }.panel(16)
            }
            Text("Area shows local allocation. Shared blocks, cloud placeholders and unreadable folders can affect totals.").font(.callout).foregroundStyle(muted)
        }.frame(maxHeight:.infinity)
    }
    func tile(_ t:Tile,_ k:Int)->some View {
        let color=palette[k%palette.count]
        let width=max(0,t.rect.width-3),height=max(0,t.rect.height-3)
        return Button{select(t.id)}label:{
            ZStack {
                RoundedRectangle(cornerRadius:10).fill(color.opacity(highlight.id==t.id ? 1:0.59))
                if width>68 && height>35 {
                    Text(name(t.id)).font(.headline).lineLimit(1).truncationMode(.middle).padding(9).shadow(radius:2)
                }
            }.frame(width:width,height:height)
        }.buttonStyle(.plain).onHover{highlight.id=$0 ? t.id:nil}
            .help(name(t.id)+" · "+size(t.bytes)).accessibilityLabel(name(t.id)+" "+size(t.bytes))
            .position(x:t.rect.midX,y:t.rect.midY)
    }
    func name(_ id:Int)->String {id<0 ? "Other items":s.name(id)}
    func select(_ id:Int){StorageMap(m:m,s:s).select(id)}
}
