import SwiftUI
import UIKit
import Photos
import UniformTypeIdentifiers

extension Color {
    init(hex: Int) { self.init(red: Double(hex>>16)/255, green: Double(hex>>8&255)/255, blue: Double(hex&255)/255) }
}
enum Page: String, CaseIterable, Identifiable {
    case home = "Overview", files = "Files", media = "Photos", history = "Growth"
    var id: Self { self }
    var art: String {
        switch self { case .home: return "home"; case .files: return "files"; case .media: return "clean"; case .history: return "growth" }
    }
    var symbol: String {
        switch self { case .home: return "square.grid.2x2.fill"; case .files: return "folder.fill"; case .media: return "photo.on.rectangle.angled"; case .history: return "chart.xyaxis.line" }
    }
    var tint: Color {
        switch self { case .home: return Color(hex:0xff8be3); case .files: return Color(hex:0x70fff4); case .media: return Color(hex:0xafff91); case .history: return Color(hex:0xffcc83) }
    }
    var shades: [Int] {
        switch self {
        case .home: return [0x511580,0x190d46,0xaa217e]
        case .files: return [0x075269,0x061f34,0x129686]
        case .media: return [0x154a34,0x071f28,0x428c39]
        case .history: return [0x843217,0x300e32,0xca5622]
        }
    }
}

struct Sky: View {
    let page: Page
    var body: some View {
        let c = page.shades.map { Color(hex:$0) }
        ZStack {
            LinearGradient(colors:[c[0],c[1]],startPoint:.topLeading,endPoint:.bottomTrailing)
            RadialGradient(colors:[c[2].opacity(0.87),.clear],center:UnitPoint(x:0.28,y:0.2),startRadius:10,endRadius:415)
            LinearGradient(colors:[.clear,.black.opacity(0.34)],startPoint:.center,endPoint:.bottom)
        }.ignoresSafeArea()
    }
}
struct Glass: ViewModifier {
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius:23,style:.continuous)
        content.padding(18).frame(maxWidth:.infinity,alignment:.leading)
            .background(.white.opacity(0.085),in:shape)
            .overlay(shape.stroke(LinearGradient(colors:[.white.opacity(0.28),.white.opacity(0.05)],startPoint:.topLeading,endPoint:.bottomTrailing),lineWidth:1))
    }
}
extension View { func glass() -> some View { modifier(Glass()) } }

enum Artwork {
    static func load(_ name: String) -> UIImage? {
        guard let path = Bundle.main.path(forResource:name,ofType:"webp") else { return nil }
        return UIImage(contentsOfFile:path)
    }
}
struct Hero: View {
    let page: Page
    @Environment(\.accessibilityReduceMotion) private var reduced
    @State private var step = 4
    @State private var art: UIImage?
    @State private var cache = [Int: UIImage]()
    var body: some View {
        ZStack {
            Rectangle().fill(RadialGradient(colors:[page.tint.opacity(0.24),.clear],center:.center,startRadius:0,endRadius:115))
            if let art { Image(uiImage:art).resizable().scaledToFit().shadow(color:.black.opacity(0.25),radius:16,y:16) }
        }
        .frame(maxWidth:.infinity,alignment:.center)
        .onAppear { load(4) }
        .onChange(of:page) { _,_ in cache.removeAll(); load(4) }
        .simultaneousGesture(DragGesture(minimumDistance:8).onChanged { event in
            if !reduced && abs(event.translation.width)>abs(event.translation.height) {
                let next = max(0,min(8,4+Int(event.translation.width/22)))
                if next != step { load(next) }
            }
        }.onEnded { _ in load(4) })
        .accessibilityHidden(true)
    }
    private func load(_ n: Int) {
        let name = page.art + (n == 4 ? "" : "-\(n)")
        if cache[n] == nil { cache[n] = Artwork.load(name) }
        step = n
        withAnimation(reduced ? nil : .easeOut(duration:0.12)) { art = cache[n] }
    }
}

@main struct TidyMobile: App {
    var body: some Scene {
        WindowGroup {
            Shell().preferredColorScheme(.dark)
                .tint(.white)
        }
    }
}
struct Shell: View {
    init() {}
    #if targetEnvironment(simulator)
    init(testPage: Page, folders: Library, photos: Library) {
        _page = State(initialValue:testPage)
        _files = StateObject(wrappedValue:folders)
        _media = StateObject(wrappedValue:photos)
    }
    #endif
    @StateObject private var files = Library(photos:false)
    @StateObject private var media = Library(photos:true)
    @State private var page = Page.home
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        Group {
            if UIDevice.current.userInterfaceIdiom == .pad {
                GeometryReader { geo in
                    let rail = RailStyle(width: geo.size.width, height: geo.size.height, large: type.isAccessibilitySize)
                    VStack(spacing:0) {
                        HStack(spacing:0) {
                            if rail != .bottom {
                                TabletRail(style:rail, page:$page)
                            }
                            content(page).id(page).frame(maxWidth:.infinity,maxHeight:.infinity)
                        }
                        if rail == .bottom { TabletRail(style:rail,page:$page).fixedSize(horizontal:false,vertical:true) }
                    }
                    .background(Sky(page:page))
                }
            } else {
                TabView(selection:$page) {
                    ForEach(Page.allCases) { p in
                        content(p).tabItem { Label(p.rawValue,systemImage:p.symbol) }.tag(p)
                    }
                }
            }
        }.task {
            #if targetEnvironment(simulator)
            if CommandLine.arguments.contains("--layout-audit") {
                await TabletAudit.run(files:files, media:media, page:$page)
            }

            if CommandLine.arguments.contains("--tidy-smoke") {
                let passed = Page.allCases.allSatisfy { Artwork.load($0.art) != nil }
                if passed {
                    let marker = FileManager.default.urls(for:.documentDirectory,in:.userDomainMask)[0].appendingPathComponent("ready")
                    try? Data("Tidy".utf8).write(to:marker)
                }
            }
            #endif
        }
    }
    func content(_ p: Page) -> some View {
        NavigationStack {
            ZStack {
                Sky(page:p)
                switch p {
                case .home: Overview(page:$page,files:files,media:media)
                case .files: Browser(model:files, page:p)
                case .media: Browser(model:media, page:p)
                case .history: Growth(files:files,media:media,page:$page)
                }
            }
            .toolbarBackground(.hidden,for:.navigationBar)
            .toolbarBackground(.ultraThinMaterial,for:.tabBar)
            .toolbarBackground(.visible,for:.tabBar)
        }
    }
}

struct Overview: View {
    @Binding var page: Page
    @ObservedObject var files: Library
    @ObservedObject var media: Library
    @Environment(\.scenePhase) private var scene
    @State private var total:Int64 = 0
    @State private var free:Int64 = 0
    @State private var info = false
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        GeometryReader { geo in
            ScrollView {
                let width = min(geo.size.width,1180)
                let wide = width >= 790 && geo.size.width > geo.size.height && !type.isAccessibilitySize
                let roomy = width >= 540 && !type.isAccessibilitySize
                VStack(alignment:.leading, spacing:roomy ? 22 : 16) {
                    HStack {
                        Text(roomy ? "Storage overview" : "Tidy").font(.largeTitle.bold())
                        Spacer()
                        Button { info = true } label: { Image(systemName:"info.circle").font(.title2).frame(width:44,height:44) }
                            .accessibilityLabel("About storage and privacy")
                    }
                    if wide {
                        HStack(alignment:.center,spacing:28) {
                            VStack(spacing:24) {
                                Hero(page:.home).frame(height:min(380,max(220,geo.size.height*0.41)))
                                capacity
                            }.frame(width:width*0.41)
                            VStack(alignment:.leading,spacing:16) {
                                Text("Explore storage").font(.title2.bold())
                                shortcut(.files)
                                shortcut(.media)
                                recent
                                growth
                            }
                        }.frame(minHeight:max(0,geo.size.height-150))
                    } else {
                        if roomy {
                            HStack(spacing:20) {
                                Hero(page:.home).frame(width:width*0.45,height:min(345,geo.size.height*0.32))
                                capacity
                            }
                        } else {
                            Hero(page:.home).frame(height:min(300,max(155,geo.size.height*0.31)))
                            capacity
                        }
                        Text("Explore storage").font(.title3.weight(.semibold)).padding(.top,4)
                        LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:14),count:type.isAccessibilitySize || width < 345 ? 1:2),spacing:14) {
                            card(.files,"Scan a folder",wide:roomy)
                            card(.media,"Photos & videos",wide:roomy)
                        }
                        if roomy { recent }
                        growth
                    }
                }.padding(.horizontal,roomy ? 28:20).padding(.top,roomy ? 20:0).padding(.bottom,24)
                    .frame(maxWidth:1180).frame(maxWidth:.infinity)
            }
        }
        .toolbar(.hidden,for:.navigationBar)
        .onAppear { update() }.onChange(of:scene) { _,v in if v == .active { update() } }
        .alert("Your storage",isPresented:$info) {
            Button("OK") {}
        } message: {
            Text("Device capacity comes from iOS and can differ from Settings. Tidy can inspect folders you choose and photos you allow. It cannot clear other apps’ private caches. Scan history stores names and totals on this device.")
        }
    }
    private func shortcut(_ target:Page) -> some View {
        Button { page = target } label: {
            HStack(spacing:16) {
                if let art = Artwork.load(target.art) {
                    Image(uiImage:art).resizable().scaledToFit().frame(width:72,height:78)
                }
                VStack(alignment:.leading,spacing:6) {
                    Text(target == .files ? "Scan a folder" : "Photos & videos").font(.title3.bold())
                    Text(target == .files ? "Explore files and find duplicates." : "Review local originals and screenshots.")
                        .foregroundStyle(.secondary).font(.subheadline).fixedSize(horizontal:false,vertical:true)
                }
                Spacer(minLength:0)
                Image(systemName:"arrow.up.right").foregroundStyle(target.tint)
            }.glass().background(target.tint.opacity(0.06),in:RoundedRectangle(cornerRadius:23))
        }.buttonStyle(.plain)
    }
    private var growth: some View {
        Button { page = .history } label: {
            HStack(spacing:14) {
                Image(systemName:Page.history.symbol).font(.title2).foregroundStyle(Page.history.tint)
                VStack(alignment:.leading,spacing:5) {
                    Text("Storage growth").font(.headline)
                    Text("Compare past scans").font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName:"chevron.right").foregroundStyle(.secondary)
            }.glass()
        }.buttonStyle(.plain)
    }
    @ViewBuilder private var recent: some View {
        if let last = (files.history + media.history).max(by: { $0.date < $1.date }) {
            Button { page = .history } label: {
                HStack(spacing:12) {
                    Image(systemName:"clock.fill").foregroundStyle(Page.home.tint)
                    VStack(alignment:.leading,spacing:5) {
                        Text(last.name).font(.headline).lineLimit(2).truncationMode(.middle)
                        Text(last.date.formatted()).font(.footnote).foregroundStyle(.secondary)
                    }
                    Spacer()
                    VStack(alignment:.trailing) {
                        Text(pretty(last.size)).font(.headline.monospacedDigit())
                        Text(last.partial ? "Partial scan" : "Last scan").font(.caption).foregroundStyle(.secondary)
                    }.fixedSize()
                }.glass()
            }.buttonStyle(.plain)
        } else {
            HStack(spacing:14) {
                Image(systemName:"lock.shield.fill").font(.title).foregroundStyle(.mint)
                VStack(alignment:.leading,spacing:5) {
                    Text("Only what you choose").font(.headline)
                    Text("Scan a folder or measure photos to start your on-device history.").font(.subheadline).foregroundStyle(.secondary)
                }
            }.glass()
        }
    }
    var capacity: some View {
        VStack(alignment:.leading,spacing:10) {
            Text(UIDevice.current.userInterfaceIdiom == .pad ? "iPad storage" : "iPhone storage").font(.headline).foregroundStyle(.secondary)
            Text(total > 0 ? "\(pretty(free)) free" : "Storage unavailable").font(.system(size:37,weight:.medium,design:.rounded)).minimumScaleFactor(0.65).lineLimit(1)
            if total > 0 {
                ProgressView(value:min(1,max(0,Double(total-free)/Double(total)))).tint(Page.home.tint)
                Text("\(pretty(max(0,total-free))) used of \(pretty(total))").foregroundStyle(.secondary).font(.subheadline)
            }
        }.glass()
    }
    func card(_ target: Page,_ title: String,wide: Bool) -> some View {
        Button { page = target } label: {
            VStack(alignment:.leading,spacing:14) {
                HStack(alignment:.top) {
                    if wide, let art = Artwork.load(target.art) {
                        Image(uiImage:art).resizable().scaledToFit().frame(height:94)
                    } else {
                        Image(systemName:target.symbol).font(.title2).foregroundStyle(target.tint)
                    }
                    Spacer()
                    Image(systemName:"arrow.up.right").foregroundStyle(.secondary)
                }
                Text(title).font(wide ? .title2.bold() : .headline).minimumScaleFactor(0.85).lineLimit(2)
                if wide {
                    Text(target == .files ? "Find large files and matching copies in Files or an external drive." : "Preview videos, review screenshots and measure local originals.").font(.subheadline).foregroundStyle(.secondary).lineLimit(3,reservesSpace:true)
                }
            }.glass()
            .background(target.tint.opacity(0.055),in:RoundedRectangle(cornerRadius:23))
        }.buttonStyle(.plain)
    }
    func update() {
        let stats = try? FileManager.default.attributesOfFileSystem(forPath:NSHomeDirectory())
        total = (stats?[.systemSize] as? NSNumber)?.int64Value ?? 0
        free = (stats?[.systemFreeSize] as? NSNumber)?.int64Value ?? 0
    }
}

struct Growth: View {
    @ObservedObject var files: Library
    @ObservedObject var media: Library
    @Binding var page: Page
    @State private var clear = false
    var body: some View {
        let history = (files.history + media.history).sorted { $0.date > $1.date }
        ScrollView {
            VStack(alignment:.leading,spacing:18) {
                HStack {
                    Text("Growth").font(.largeTitle.bold())
                    Spacer()
                    if !history.isEmpty { Button("Clear history") { clear = true } }
                }
                if history.isEmpty {
                    VStack(spacing:18) {
                        Hero(page:.history).frame(height:240)
                        Text("Track what grows").font(.title.weight(.medium))
                        Text("Scan the same folder twice to see what changed, or measure local photos to start your history.")
                            .foregroundStyle(.secondary).multilineTextAlignment(.center)
                        Button { page = .files } label: {
                            Label("Scan a folder",systemImage:Page.files.symbol).font(.headline)
                                .padding(.horizontal,25).frame(minHeight:52)
                                .background(Page.history.tint.gradient,in:Capsule()).foregroundStyle(.black)
                        }
                        Button { page = .media } label: {
                            Label("Review Photos",systemImage:Page.media.symbol).frame(minHeight:44)
                        }
                    }.padding(.horizontal,14).frame(maxWidth:460).frame(maxWidth:.infinity)
                } else {
                    Text("Compare scans of the same location. Partial scans show totals only.").foregroundStyle(.secondary)
                }
                LazyVGrid(columns:[GridItem(.adaptive(minimum:296),spacing:16)],spacing:16) {
                ForEach(history) { item in
                    VStack(alignment:.leading,spacing:9) {
                        HStack {
                            Text(item.name).font(.headline).lineLimit(1).truncationMode(.middle)
                            Spacer()
                            Text(pretty(item.size)).font(.headline.monospacedDigit())
                        }
                        ProgressView(value:Double(item.size)/Double(max(1,history.filter{$0.scope == item.scope}.map(\.size).max() ?? 1))).tint(Page.history.tint)
                        Text(item.date.formatted(date:.abbreviated,time:.shortened)).font(.caption).foregroundStyle(.secondary)
                        HStack {
                            Text("\(item.count) items")
                            Spacer()
                            if let d = item.delta(in:history) {
                                Text(d == 0 ? "Unchanged" : (d > 0 ? "+" : "−") + pretty(abs(d))).foregroundStyle(Page.history.tint)
                            } else { Text(item.partial ? "Partial" : "Baseline").foregroundStyle(.secondary) }
                        }.font(.subheadline)
                    }.glass()
                }
                }
            }.padding(20).frame(maxWidth:1100).frame(maxWidth:.infinity)
        }.toolbar(.hidden,for:.navigationBar).alert("Clear scan history?",isPresented:$clear) {
            Button("Cancel",role:.cancel) {}
            Button("Clear",role:.destructive) { files.clearHistory(); media.clearHistory() }
        } message: { Text("Only saved scan names and totals will be removed.") }
    }
}
