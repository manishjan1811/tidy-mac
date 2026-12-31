import SwiftUI
import AppKit
import ImageIO
import QuartzCore

enum Atelier {
    static let dir=Bundle.main.resourceURL?.appendingPathComponent("Motion")
    // Create only the active artwork. Small card images never retain a full
    // poster, and the system may evict cached images under memory pressure.
    private static let images:NSCache<NSString,CGImage> = {
        let c=NSCache<NSString,CGImage>()
        c.totalCostLimit=44*1024*1024
        c.countLimit=22
        return c
    }()
    static func releaseImages(){images.removeAllObjects()}
    static func still(_ hub:Hub,thumbnail:Bool=false)->CGImage? {
        let key=(hub.rawValue+(thumbnail ? "-thumb":"")) as NSString
        if let image=images.object(forKey:key){return image}
        guard let file=dir?.appendingPathComponent(hub.rawValue+".webp"),
              let src=CGImageSourceCreateWithURL(file as CFURL,nil) else{return nil}
        let image:CGImage?
        if thumbnail {
            image=CGImageSourceCreateThumbnailAtIndex(src,0,[
                kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceThumbnailMaxPixelSize:184,
                kCGImageSourceShouldCacheImmediately:true] as CFDictionary)
        }else{
            image=CGImageSourceCreateImageAtIndex(src,0,nil)
        }
        if let image {images.setObject(image,forKey:key,cost:image.height*image.bytesPerRow)}
        return image
    }
}

struct Sculpture:NSViewRepresentable {
    let hub:Hub
    var suspended=false
    var travel:CGFloat=0
    var rapid=false
    @AppStorage("motionAllowed") var motionAllowed=true
    @Environment(\.accessibilityReduceMotion) private var reduced
    func makeNSView(context:Context)->RenderSurface {
        let v=RenderSurface()
        v.wantsLayer=true
        return v
    }
    func updateNSView(_ view:RenderSurface,context:Context){
        view.configure(hub:hub,enabled:motionAllowed && !reduced && !suspended,travel:travel,rapid:rapid)
    }
    static func dismantleNSView(_ view:RenderSurface,coordinator:()){
        view.stop()
    }
}
struct Jewel:View{
    let hub:Hub
    var edge:CGFloat=36
    var body:some View {
        Group {
            if let image=Atelier.still(hub,thumbnail:true){
                Image(decorative:image,scale:2).resizable().interpolation(.high).scaledToFit()
            }else{Image(systemName:hub.page.icon)}
        }.frame(width:edge,height:edge).accessibilityHidden(true)
    }
}
// Measurements cover the main window only. The action may overlap its bottom edge.
struct SceneLayout {
    let size:CGSize
    var collapsed=false
    var sidebar:CGFloat { collapsed ? 84 : min(260,max(221,(size.width * 5 / 24).rounded())) }
    var column:CGFloat { (size.width-sidebar)/2 }
    var compact:Bool { size.width < 1050 || column < 415 || size.height < 675 }
    var diameter:CGFloat { compact ? 86:96 }
    var overhang:CGFloat { compact ? 0:32 }
    var center:CGPoint { CGPoint(x:sidebar+column,y:size.height-(compact ? 14:0)+overhang-diameter/2) }
    var artCenter:CGPoint { CGPoint(x:sidebar+column/2,y:size.height/2) }
}

struct LightField:View {
    let hub:Hub
    let detailed:Bool
    let layout:SceneLayout
    @Environment(\.accessibilityReduceTransparency) var solid
    var body:some View{
        let c=hub.colors
        let w=layout.size.width,h=layout.size.height
        let focus=UnitPoint(x:(layout.collapsed ? layout.center.x:layout.artCenter.x)/max(1,w),y:0.5)
        let cornerOpacity:Double = [.home,.protect,.growth,.apps].contains(hub) ? 0.77:0.42
        ZStack{
            LinearGradient(colors:[c[0],c[2]],startPoint:.topLeading,endPoint:.bottomTrailing)
            RadialGradient(colors:[c[1],.clear],center:UnitPoint(x:0.27,y:0.06),startRadius:0,endRadius:w*0.57)
            RadialGradient(colors:[c[1].opacity(0.77),.clear],center:UnitPoint(x:0.02,y:0.78),startRadius:0,endRadius:h*0.85)
            RadialGradient(colors:[c[1].opacity(cornerOpacity),.clear],center:UnitPoint(x:0.88,y:1.08),startRadius:0,endRadius:h*0.94)
            RadialGradient(colors:[c[5].opacity(detailed ? 0.08:0.36),.clear],center:UnitPoint(x:1,y:0),startRadius:0,endRadius:w*0.46)
            RadialGradient(colors:[c[3],c[3].opacity(0.55),.clear],center:focus,startRadius:0,endRadius:min(w*0.35,h*0.63))
            LinearGradient(colors:[.black.opacity(0.08),.clear,.black.opacity(0.15)],startPoint:.leading,endPoint:.trailing)
            if detailed {Color(rgb:0x0B0824).opacity(solid ? 0.93:0.57)}
        }.allowsHitTesting(false)
    }
}

final class HoverState:ObservableObject { @Published var active=false }
struct RailItem:View {
    @ObservedObject var m:StateModel
    let hub:Hub
    let rowHeight:CGFloat
    @FocusState private var keyboardFocus:Bool
    @StateObject private var hover=HoverState()
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.accessibilityReduceTransparency) private var solid
    var body:some View {
        let selected=m.activeHub==hub
        let shape=RoundedRectangle(cornerRadius:16,style:.continuous)
        let tint=hub.colors[4]
        let neutral=Color(rgb:0xBEBAD5)
        Button{m.selectHub(hub)}label:{
            HStack(spacing:14) {
                CarvedMark(page:hub.page,edge:24,accent:selected ? tint:neutral,base:selected ? hub.colors[5]:Color(rgb:0x70618E))
                    .shadow(color:selected ? tint.opacity(0.44):.clear,radius:7)
                    .scaleEffect(!reduced && hover.active && !selected ? 1.07:1)
                    .frame(width:30)
                    .overlay(alignment:.topTrailing){
                        if m.scanning && selected {
                            WorkArc(m:m,edge:13).offset(x:6,y:-5)
                        }else if m.storage != nil && hub.page.isHero {
                            Circle().fill(m.stale ? amber:tint).frame(width:7,height:7).offset(x:3,y:-4)
                        }
                    }
                if !m.compactRail {
                Text(hub.label).font(.system(size:15,weight:selected ? .semibold:.medium))
                    .lineLimit(1).minimumScaleFactor(0.92)
                Spacer(minLength:0)
                }
            }.padding(.leading,m.compactRail ? 0:18).padding(.trailing,m.compactRail ? 0:8)
                .frame(maxWidth:.infinity).frame(height:rowHeight)
            .foregroundStyle(.white)
            .background {
                if selected {
                    shape.fill(LinearGradient(colors:[.white.opacity(0.19),.white.opacity(0.055),tint.opacity(0.12)],startPoint:.leading,endPoint:.trailing))
                        .background(solid ? Color(rgb:0x39354B):Color.clear,in:shape)
                        .overlay(shape.strokeBorder(LinearGradient(colors:[tint.opacity(0.82),.white.opacity(0.08),tint.opacity(0.22)],startPoint:.topLeading,endPoint:.bottomTrailing),lineWidth:1))
                } else {
                    shape.fill(.white.opacity(hover.active ? 0.105:0))
                }
            }.contentShape(shape)
        }.buttonStyle(Press()).disabled(m.scanning).help(hub.label)
            .focused($keyboardFocus).focusEffectDisabled()
            .overlay(shape.strokeBorder(.white.opacity(keyboardFocus ? 0.93:0),lineWidth:2).allowsHitTesting(false))
            .onHover{hover.active=$0}.animation(reduced ? nil:.easeOut(duration:0.11),value:hover.active)
            .accessibilityLabel(hub.label).accessibilityValue(m.scanning && selected ? "Scanning":m.storage != nil && hub.page.isHero ? "Results available":"")
            .accessibilityRemoveTraits(selected ? []:.isSelected)
            .accessibilityAddTraits(selected ? .isSelected:[])
    }
}
struct Sidebar:View {
    @ObservedObject var m:StateModel
    var body:some View{
        GeometryReader{g in
            let height=g.size.height
            let row=min(50,max(42,(height-138)/11))
            let gap=min(10,max(5,(height-595)/9))
            VStack(spacing:0){
                HStack(spacing:6){
                    if !m.compactRail {
                    Spacer()
                    Text("Tidy").font(.system(size:18,weight:.semibold,design:.rounded))
                    SweepLogo().frame(width:24,height:24).accessibilityHidden(true)
                    }
                }.padding(.trailing,16).frame(height:69)
                VStack(spacing:gap){
                    ForEach(Hub.allCases.prefix(8),id:\.self){item in RailItem(m:m,hub:item,rowHeight:row)}
                }
                Spacer(minLength:8)
                RailItem(m:m,hub:.tools,rowHeight:row)
                RailItem(m:m,hub:.activity,rowHeight:row).padding(.top,gap)
            }.padding(.horizontal,16).padding(.bottom,18).frame(width:g.size.width,height:height)
                .background(Color.black.opacity(0.045))
                .overlay(alignment:.trailing){
                    Rectangle().fill(LinearGradient(colors:[.clear,.white.opacity(0.14),.clear],startPoint:.top,endPoint:.bottom)).frame(width:1)
                }
        }
    }
}

struct SweepLogo:View {
    var body:some View{
        Canvas{context,size in
            for piece in TidyMark.Piece.allCases {
                let path=TidyMark.path(piece,inside:CGRect(origin:.zero,size:size),flipped:true,small:true)
                context.fill(Path(path),with:.color(piece == .blade || piece == .bubble ? Color(rgb:0x83F5FF):.white))
            }
        }
    }
}

private struct HaloStyle:ButtonStyle {
    let hub:Hub
    let diameter:CGFloat
    let hover:Bool
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration:Configuration)->some View{
        let c=hub.colors
        let face=hub == .home ? [Color(rgb:0xFB18F9),Color(rgb:0xB506C7),Color(rgb:0x81009D)]:[c[3],c[5],c[5]]
        let lit=hover && enabled
        let pressed=configuration.isPressed
        configuration.label
            .font(.system(size:diameter<90 ? 16:17,weight:.medium))
            .foregroundStyle(.white).shadow(color:.black.opacity(0.26),radius:2,y:1)
            .frame(width:diameter,height:diameter)
            .background {
                Circle().fill(LinearGradient(colors:face,startPoint:.topLeading,endPoint:.bottomTrailing))
                    .overlay(Circle().fill(RadialGradient(colors:[c[4].opacity(lit ? 0.44:0.26),.clear],center:UnitPoint(x:0.63,y:-0.13),startRadius:0,endRadius:diameter*0.88)))
                    .overlay(Circle().fill(LinearGradient(colors:[.white.opacity(lit ? 0.20:0.10),.clear,c[2].opacity(0.30)],startPoint:.topLeading,endPoint:.bottomTrailing)))
                    .overlay(Circle().strokeBorder(LinearGradient(colors:[.white.opacity(0.96),.white.opacity(0.72),.white.opacity(0.91)],startPoint:.topLeading,endPoint:.bottomTrailing),lineWidth:1.8))
                    .shadow(color:.black.opacity(0.23),radius:2,y:1)
            }
            .contentShape(Circle())
            .scaleEffect(reduced ? 1:pressed ? 0.97:lit ? 1.025:1)
            .opacity(enabled ? 1:0.72)
            .animation(reduced ? nil:.easeOut(duration:0.12),value:lit)
            .animation(reduced ? nil:.easeOut(duration:0.09),value:pressed)
            .animation(reduced ? nil:.easeInOut(duration:0.3),value:hub)
    }
}

struct HaloAction:View {
    let hub:Hub
    let title:String
    let diameter:CGFloat
    let act:()->Void
    @StateObject private var hover=HoverState()
    @FocusState private var focused:Bool
    var body:some View{
        Button(action:act){Text(title)}
            .buttonStyle(HaloStyle(hub:hub,diameter:diameter,hover:hover.active))
            .help(title+" (⌘Return)")
            .focused($focused).focusEffectDisabled()
            .overlay {if focused {Circle().inset(by:-4).stroke(.white,lineWidth:2).allowsHitTesting(false)}}
            .onHover{hover.active=$0}
    }
}

private final class ButtonPlacement:ObservableObject { @Published var inset=true }
struct MainScene:View{
    @ObservedObject var m:StateModel
    let hub:Hub
    let layout:SceneLayout
    @AppStorage("motionAllowed") var motionAllowed=true
    @Environment(\.accessibilityReduceMotion) private var reduced
    var animateDetails:Bool {
        motionAllowed && !reduced && !m.suspendArtwork && !m.rapidNavigation && !ProcessInfo.processInfo.isLowPowerModeEnabled &&
            ProcessInfo.processInfo.thermalState.rawValue < ProcessInfo.ThermalState.serious.rawValue
    }
    @StateObject private var placement=ButtonPlacement()
    var actionTitle:String {m.primaryTitle}
    func primary(){m.performPrimary()}
    var details:some View {
        let compact=layout.compact
        return VStack(alignment:.leading,spacing:0){
            Text(m.scanning ? m.stageLabel:hub.label)
                .font(.system(size:compact ? 38:44,weight:.regular))
                .lineLimit(2).minimumScaleFactor(0.86)
            Text(m.scanning ? m.disk.name:m.heroCopy(hub))
                .font(.system(size:compact ? 16:18)).foregroundStyle(.white.opacity(0.82))
                .lineSpacing(3).lineLimit(m.scanning ? 2:nil).truncationMode(.middle)
                .fixedSize(horizontal:false,vertical:true).padding(.top,compact ? 13:16)
            if m.scanning {
                if !m.refreshReason.isEmpty {Text(m.refreshReason).font(.caption).foregroundStyle(amber).padding(.top,12)}
                Text(countText(m.visited)+" entries checked").font(.title2.monospacedDigit()).padding(.top,32)
                ProgressView().progressViewStyle(.linear).padding(.vertical,14)
                Text(m.current).truncationMode(.middle).lineLimit(2).foregroundStyle(.white.opacity(0.82)).font(.callout).help(m.current)
            }else{
                let facts=m.facts(hub)
                VStack(alignment:.leading,spacing:compact ? 6:10){
                    ForEach(facts){fact in
                        Button {
                            if let group=fact.group {m.growth(group)}else{m.go(fact.page)}
                        }label:{
                            HStack(spacing:compact ? 10:16){
                                TaskBadge(page:fact.page,theme:hub,edge:compact ? 28:30,group:fact.group)
                                Text(fact.title).font(.system(size:compact ? 15:16.5,weight:.semibold))
                                    .lineLimit(2).fixedSize(horizontal:false,vertical:true)
                                Spacer(minLength:0)
                                Text(fact.value).font(.system(size:14,weight:.medium)).monospacedDigit()
                                    .foregroundStyle(.white.opacity(0.86)).lineLimit(2).layoutPriority(1)
                                    .frame(maxWidth:min(148,layout.column*0.30),alignment:.trailing).help(fact.value)
                                Image(systemName:"chevron.right").font(.system(size:12,weight:.bold)).opacity(0.65)
                            }.frame(minHeight:42).padding(.trailing,6).foregroundStyle(.white)
                                .padding(.horizontal,hub == .cloud ? 13:0)
                                .padding(.vertical,hub == .cloud ? 6:0)
                                .background {
                                    if hub == .cloud {
                                        RoundedRectangle(cornerRadius:16,style:.continuous).fill(.white.opacity(0.105))
                                            .overlay(RoundedRectangle(cornerRadius:16,style:.continuous).stroke(.white.opacity(0.18),lineWidth:1))
                                    }
                                }.contentShape(Rectangle())
                        }.buttonStyle(HighlightButton()).help(fact.page.hint)
                            .modifier(FactEntrance(enabled:animateDetails,order:facts.firstIndex{$0.id==fact.id} ?? 0))
                    }
                }.padding(.top,compact ? 25:34)
            }
        }.frame(maxWidth:490,alignment:.leading).padding(.trailing,compact ? 22:38)
    }
    var footer:some View {
        HStack(spacing:0){
            HStack(spacing:10){
                ScanMenu(m:m).disabled(m.running)
                if m.storage != nil {
                    Button{m.start(m.disk.path)}label:{Image(systemName:"arrow.clockwise")}
                        .disabled(m.running).help("Update changes (⌘R)").accessibilityLabel("Update changes")
                }
            }.frame(maxWidth:.infinity,alignment:.leading)
            Color.clear.frame(width:layout.diameter+30,height:1).allowsHitTesting(false)
            Group{
                if let time=m.lastScan,hub != .growth {
                    Button{m.go(.recent)}label:{
                        Label((m.storage?.restored == true ? "Saved  ":"Scanned  ")+time.formatted(date:.abbreviated,time:.shortened),systemImage:"clock.arrow.circlepath")
                    }.buttonStyle(.plain).help(m.scanNote)
                }else if hub == .growth,let last=m.history.last{
                    Text("Last reading "+last.date.formatted(date:.omitted,time:.shortened))
                }else{Label("Local only",systemImage:"lock.fill")}
            }.frame(maxWidth:.infinity,alignment:.trailing)
        }.font(.system(size:12.5,weight:.medium)).foregroundStyle(.white.opacity(0.84))
            .padding(.horizontal,layout.compact ? 22:30)
    }
    var body:some View{
        GeometryReader{geo in
            let height=geo.size.height
            let inside=layout.compact || placement.inset
            let bottom:CGFloat=inside ? 14:-32
            let column=layout.column
            let side=min(column*0.94,height*0.72,hub == .home ? 470:430)
            ZStack(alignment:.bottom){
                if m.scanning {
                    ScanStage(m:m,hub:hub)
                        .padding(.bottom,inside ? 115:77)
                }else{
                HStack(spacing:0){
                    Sculpture(hub:hub,suspended:m.suspendArtwork || m.selected != nil || m.message != nil || m.previewURL != nil || m.accessPresented,travel:m.travel,rapid:m.rapidNavigation)
                        .frame(width:side,height:side).shadow(color:.black.opacity(0.22),radius:14,y:12)
                        .frame(width:column).accessibilityHidden(true)
                    ZStack(alignment:.leading){
                        ViewThatFits(in:.vertical){
                            details.fixedSize(horizontal:false,vertical:true)
                            ScrollView{details}
                        }.frame(width:column,alignment:.leading)
                         .id(hub)
                         .transition(.asymmetric(
                            insertion:.opacity.combined(with:.offset(y:m.travel*(m.rapidNavigation ? 40:94))),
                            removal:.opacity.combined(with:.offset(y: -m.travel*65))))
                    }.animation(motionAllowed && !reduced && !m.suspendArtwork && !ProcessInfo.processInfo.isLowPowerModeEnabled ?
                                .timingCurve(0.18,0.82,0.26,1,duration:m.rapidNavigation ? 0.19:0.36):nil,value:hub)
                }.frame(width:geo.size.width,height:height-72)
                    .padding(.bottom,72)
                    footer.frame(height:38).padding(.bottom,inside ? 27:19)
                }
                let blocked=m.selected != nil || m.message != nil || m.accessPresented
                Color.clear.frame(width:layout.diameter,height:layout.diameter)
                    .background {
                        Ambience(kind:.halo(hub),paused:m.suspendArtwork || blocked)
                            .frame(width:layout.diameter*3.80,height:layout.diameter*2.65)
                            .offset(y:-layout.diameter*0.34)
                    }.allowsHitTesting(false).accessibilityHidden(true)
                    .padding(.bottom,bottom)
                if inside {
                    HaloAction(hub:hub,title:actionTitle,diameter:layout.diameter,act:primary)
                        .overlay {if m.scanning {WorkArc(m:m,edge:layout.diameter+8)}}
                        .disabled(blocked || (!m.scanning && m.running))
                        .padding(.bottom,bottom)
                }
                EdgeAnchor(model:m,inset:$placement.inset,paused:blocked)
                    .frame(width:1,height:1).allowsHitTesting(false)
            }.frame(width:geo.size.width,height:geo.size.height,alignment:.bottom)
        }
    }
}
private struct FactEntrance:ViewModifier {
    let enabled:Bool
    let order:Int
    @StateObject private var arrived=HoverState()
    func body(content:Content)->some View {
        let ready=arrived.active || !enabled
        return content.opacity(ready ? 1:0.15).offset(y:ready ? 0:4)
            .onAppear{
                guard !arrived.active else{return}
                withAnimation(enabled ? .easeOut(duration:0.17).delay(0.025*Double(order)):nil){
                    arrived.active=true
                }
            }
    }
}
struct HighlightButton:ButtonStyle{
    func makeBody(configuration:Configuration)->some View {
        configuration.label.background(.white.opacity(configuration.isPressed ? 0.14:0.0001),in:RoundedRectangle(cornerRadius:11))
    }
}
