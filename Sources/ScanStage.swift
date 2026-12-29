import SwiftUI

enum ScanStep {
    case reading, indexing, analysing
    var active:Hub {
        switch self {case .reading:return .files;case .indexing:return .clean;case .analysing:return .growth}
    }
}

extension Hub {
    var scanTitle:String {
        switch self {
        case .clean:return "Checking caches and temporary files"
        case .protect:return "Checking access and protected paths"
        case .growth:return "Measuring storage changes"
        case .apps:return "Finding apps and support files"
        case .files:return "Finding large files and media"
        case .map:return "Mapping your storage"
        case .cloud:return "Checking local cloud storage"
        default:return "Reading your files"
        }
    }
}

struct WorkArc:View {
    @ObservedObject var m:StateModel
    let edge:CGFloat
    @Environment(\.accessibilityReduceMotion) var reduced
    @Environment(\.scenePhase) var phase
    var body:some View {
        let spin=m.stepFraction==nil && !reduced && !m.paused && phase == .active
        TimelineView(.animation(minimumInterval:1/24,paused:!spin)){time in
            let angle=spin ? time.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy:1.3)*360/1.3:0
            ZStack {
                Circle().stroke(.white.opacity(0.26),lineWidth:edge<20 ? 2:4)
                Circle().trim(from:0,to:m.stepFraction ?? 0.29)
                    .stroke(.white.opacity(0.96),style:StrokeStyle(lineWidth:edge<20 ? 3:5,lineCap:.round))
                    .rotationEffect(.degrees(angle-90))
            }
        }.frame(width:edge,height:edge).allowsHitTesting(false).accessibilityHidden(true)
    }
}

struct PhaseHeader:View {
    @ObservedObject var m:StateModel
    var body:some View {
        ZStack {
            Text(m.activeHub.label).font(.system(size:14,weight:.medium))
            HStack(spacing:8){
                if m.scanning {
                    Button{m.setPaused(!m.paused)}label:{
                        Label(m.paused ? "Resume":"Pause",systemImage:m.paused ? "play.fill":"pause.fill")
                            .padding(.horizontal,14).frame(height:40)
                    }.buttonStyle(HighlightButton())
                    Text(shortPath(m.scanPath)).lineLimit(1).truncationMode(.middle)
                        .frame(maxWidth:210,alignment:.leading).foregroundStyle(muted).help(m.scanPath)
                }else{
                    if m.trail.last?.summary==true {
                        Button{m.back()}label:{Label("Back",systemImage:"chevron.left").padding(10)}.keyboardShortcut("[")
                    }else{
                        Button{m.go(m.activeHub.page)}label:{Label("Start over",systemImage:"chevron.left").padding(10)}.keyboardShortcut("[")
                    }
                    ScanMenu(m:m).disabled(m.running).frame(maxWidth:176)
                }
                Spacer()
                if m.scanning {
                    Text(m.paused ? "Paused":m.stageLabel).foregroundStyle(muted)
                    if m.storage != nil {Text("Previous scan kept").font(.caption).foregroundStyle(muted)}
                }else{
                    Button{m.start(m.disk.path)}label:{
                        Label(m.incremental ? "Update changes":"Refresh",systemImage:"arrow.clockwise")
                            .frame(height:40).padding(.horizontal,13)
                            .background(.white.opacity(0.13),in:RoundedRectangle(cornerRadius:14))
                    }.disabled(m.running)
                    Menu {
                        Button("Full scan"){m.start(m.disk.path,force:true)}.disabled(m.running)
                        Button("Saved scans"){m.go(.recent)}
                        Button("Review list (\(m.basket.count))"){m.go(.review)}
                        Button("Permissions & access"){m.permissions()}
                        Button("All tools"){m.go(.tools)}.keyboardShortcut("k")
                    }label:{Image(systemName:"ellipsis").frame(width:40,height:40)
                        .background(.white.opacity(0.13),in:RoundedRectangle(cornerRadius:14))}
                        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().accessibilityLabel("Scan options")
                }
            }.buttonStyle(.plain).font(.system(size:13,weight:.medium))
        }.padding(.horizontal,30).frame(height:58)
    }
}

struct StudioArt:View {
    let hub:Hub
    let edge:CGFloat
    var body:some View {
        Group {
            if let image=Atelier.still(hub,thumbnail:edge<94) {
                Image(decorative:image,scale:2).resizable().interpolation(.high).scaledToFit()
            }else{Jewel(hub:hub,edge:edge)}
        }.frame(width:edge,height:edge).accessibilityHidden(true).allowsHitTesting(false)
    }
}

struct ScanStage:View {
    @ObservedObject var m:StateModel
    let hub:Hub
    @Environment(\.accessibilityReduceMotion) var reduced
    var heading:String {
        if m.paused {return "Scan paused"}
        switch m.scanStep {
        case .reading:return hub.scanTitle
        case .indexing:return "Organising files by category"
        case .analysing:return "Checking projects and app data"
        }
    }
    var measure:String {
        if m.stepTotal>0 {return countText(m.stepCount)+" of "+countText(m.stepTotal)+" entries"}
        return countText(m.visited)+" entries checked"
    }
    var detail:String {
        switch m.scanStep {
        case .reading:return m.current.isEmpty ? m.scanPath:m.current
        case .indexing:return "Grouping apps, cloud files and access gaps"
        case .analysing:return "Finding build outputs, large media and support folders"
        }
    }
    var body:some View {
        GeometryReader { geo in
            let h=geo.size.height
            VStack(spacing:10) {
                if hub == .home {
                    VStack(spacing:16){
                        scanRow([.clean,.protect,.files],height:(h-58)/2)
                        scanRow([.apps,.growth],height:(h-58)/2)
                    }.animation(reduced ? nil:.easeInOut(duration:0.32),value:m.scanStep)
                    Text(detail).lineLimit(1).truncationMode(.middle).help(detail)
                        .font(.system(size:16)).foregroundStyle(muted)
                } else {
                    Spacer(minLength:0)
                    let side=min(420,h*0.68)
                    Sculpture(hub:hub,suspended:true).frame(width:side,height:side)
                        .shadow(color:.black.opacity(0.28),radius:18,y:14).accessibilityHidden(true)
                    Text(heading).font(.system(size:h<500 ? 36:42)).lineLimit(1).minimumScaleFactor(0.7)
                    Text(detail).lineLimit(1).truncationMode(.middle).help(detail)
                        .font(.system(size:17)).foregroundStyle(muted)
                    Text(measure).monospacedDigit().foregroundStyle(.white.opacity(0.9))
                    Spacer(minLength:0)
                }
                if !m.refreshReason.isEmpty {
                    Text(m.refreshReason).lineLimit(1).foregroundStyle(amber).help(m.refreshReason)
                }
            }.frame(maxWidth:.infinity,maxHeight:.infinity).padding(.horizontal,32)
        }
    }
    func scanRow(_ items:[Hub],height:CGFloat)->some View {
        GeometryReader { geo in
            let active=m.scanStep.active
            let width=geo.size.width-CGFloat(items.count-1)*16
            let wide=items.count==2 ? 0.62:0.56
            let rest=items.contains(active) ? (1-wide)/Double(items.count-1):1/Double(items.count)
            HStack(spacing:16) {
                ForEach(items,id:\.self){item in
                    let selected=active==item
                    let done=m.counted != nil && !selected
                    let w=width*(selected ? wide:rest)
                    let shape=RoundedRectangle(cornerRadius:17,style:.continuous)
                    VStack(alignment:.leading,spacing:4) {
                        Text(selected ? heading:item.label).font(.system(size:selected ? 22:17,weight:.semibold))
                            .lineLimit(1).minimumScaleFactor(0.7)
                        Spacer(minLength:0)
                        Text(selected ? measure:status(item)).font(.system(size:done ? 23:(selected ? 17:13),weight:.medium))
                            .monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                    }.padding(18).frame(width:w,height:height,alignment:.leading)
                        .background {
                            ZStack{
                                LinearGradient(colors:[.white.opacity(selected ? 0.23:0.10),item.colors[3].opacity(selected ? 0.6:0.1)],startPoint:.topLeading,endPoint:.bottomTrailing)
                                if done {
                                    StudioArt(hub:item,edge:height*0.48)
                                        .offset(x:w*0.34,y: -height*0.12)
                                }else{
                                    StudioArt(hub:item,edge:selected ? height*0.73:min(w*1.1,height*1.1))
                                        .offset(x:selected ? 0:w*0.19,y:selected ? 0:height*0.15)
                                        .opacity(selected ? 1:0.34)
                                }
                            }.frame(width:w,height:height).clipShape(shape)
                        }.overlay(shape.strokeBorder(.white.opacity(selected ? 0.38:0.16)))
                }
            }
        }.frame(height:height)
    }
    func status(_ item:Hub)->String {
        if let result=m.counted {
            switch item {
            case .files:return result.files==1 ? "1 file":countText(result.files)+" files"
            case .apps:return result.apps==1 ? "1 app":countText(result.apps)+" apps"
            case .clean:return size(result.caches)
            case .protect:return result.issues==1 ? "1 read error":countText(result.issues)+" read errors"
            default:break
            }
        }
        switch item {
        case .files:return "Paths read"
        case .growth:return "Waiting for index"
        default:return m.scanStep == .reading ? "Waiting for files":m.scanStep == .indexing ? "Indexing":"Indexed"
        }
    }
}
