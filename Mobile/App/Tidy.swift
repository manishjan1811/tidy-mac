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
    @StateObject private var files = Library(photos:false)
    @StateObject private var media = Library(photos:true)
    @State private var page = Page.home
    @Environment(\.horizontalSizeClass) private var width
    var body: some View {
        Group {
            if width == .regular {
                HStack(spacing:0) {
                    VStack(alignment:.leading,spacing:10) {
                        Label("Tidy",systemImage:"square.stack.3d.up.fill").font(.title.bold()).padding(.bottom,34)
                        ForEach(Page.allCases) { p in
                            Button { page = p } label: {
                                Label(p.rawValue,systemImage:p.symbol).font(.headline)
                                    .padding(14).frame(maxWidth:.infinity,alignment:.leading)
                                    .foregroundStyle(p == page ? p.tint : .white)
                                    .background(.white.opacity(p == page ? 0.13:0),in:RoundedRectangle(cornerRadius:17))
                            }
                        }
                        Spacer()
                        Label("On device",systemImage:"lock.fill").font(.footnote).foregroundStyle(.secondary)
                    }.padding(20).padding(.vertical,25).frame(width:210).background(.black.opacity(0.2))
                    content(page).id(page)
                }.background(Sky(page:page))
            } else {
                TabView(selection:$page) {
                    ForEach(Page.allCases) { p in
                        content(p).tabItem { Label(p.rawValue,systemImage:p.symbol) }.tag(p)
                    }
                }
            }
        }.onAppear {
            #if targetEnvironment(simulator)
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
                case .history: Growth(files:files,media:media)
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
    var body: some View {
        GeometryReader { geo in
            ScrollView {
                VStack(alignment:.leading, spacing:18) {
                    HStack {
                        Text(geo.size.width > 530 ? "Storage overview" : "Tidy").font(.title.bold())
                        Spacer()
                        Button { info = true } label: { Image(systemName:"info.circle").font(.title2).frame(width:44,height:44) }
                            .accessibilityLabel("About storage and privacy")
                    }
                    if geo.size.width > 530 {
                        HStack { Hero(page:.home).frame(width:min(410,geo.size.width*0.44),height:min(370,geo.size.height*0.36)); capacity }
                    } else {
                        Hero(page:.home).frame(maxWidth:.infinity).frame(height:min(300,max(175,geo.size.height*0.31)))
                        capacity
                    }
                    Text("Explore storage").font(.title3.weight(.semibold)).padding(.top,4)
                    LazyVGrid(columns:[GridItem(.flexible(),spacing:12),GridItem(.flexible())],spacing:12) {
                        card(.files,"Scan a folder",wide:geo.size.width > 530)
                        card(.media,"Photos & videos",wide:geo.size.width > 530)
                    }
                    if geo.size.width > 530 {
                        Text("Recent scans").font(.title3.weight(.semibold)).padding(.top,8)
                        if let last = (files.history + media.history).max(by: { $0.date < $1.date }) {
                            HStack {
                                Image(systemName:"clock.fill").foregroundStyle(Page.home.tint)
                                VStack(alignment:.leading,spacing:5) {
                                    Text(last.name).font(.headline)
                                    Text(last.date.formatted()).font(.footnote).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(pretty(last.size)).font(.title2)
                            }.glass()
                        } else {
                            HStack(spacing:16) {
                                Image(systemName:"lock.shield.fill").font(.largeTitle).foregroundStyle(.mint)
                                VStack(alignment:.leading,spacing:5) {
                                    Text("Only what you choose").font(.headline)
                                    Text("Scan a folder or measure local photos to save your first total. History stays on this device.").foregroundStyle(.secondary)
                                }
                            }.glass()
                        }
                    }
                    Button { page = .history } label: {
                        HStack(spacing:14) {
                            Image(systemName:Page.history.symbol).font(.title2).foregroundStyle(Page.history.tint)
                            VStack(alignment:.leading) {
                                Text("Storage growth").font(.headline)
                                Text("Compare past scans").font(.subheadline).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName:"chevron.right").foregroundStyle(.secondary)
                        }.glass()
                    }
                }.padding(.horizontal,20).padding(.bottom,24).frame(maxWidth:950).frame(maxWidth:.infinity)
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
                Text(title).font(wide ? .title2.bold() : .headline).minimumScaleFactor(0.72).lineLimit(1)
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
                if history.isEmpty { Hero(page:.history).frame(height:210) }
                Text("Scan the same folder twice to see its change. Photos appear after measuring local originals. Partial scans show totals only.").foregroundStyle(.secondary)
                ForEach(history) { item in
                    VStack(alignment:.leading,spacing:9) {
                        HStack {
                            Text(item.name).font(.headline)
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
            }.padding(20).frame(maxWidth:800).frame(maxWidth:.infinity)
        }.toolbar(.hidden,for:.navigationBar).alert("Clear scan history?",isPresented:$clear) {
            Button("Cancel",role:.cancel) {}
            Button("Clear",role:.destructive) { files.clearHistory(); media.clearHistory() }
        } message: { Text("Only saved scan names and totals will be removed.") }
    }
}
