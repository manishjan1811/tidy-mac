import PhotosUI
import SwiftUI
import Photos
import UniformTypeIdentifiers

enum Filter: String, CaseIterable, Identifiable {
    case all = "All", folders = "Folders", large = "100 MB+", copies = "Duplicates", shots = "Screenshots", kept = "Protected", selected = "Selected"
    var id: Self { self }
}
struct Browser: View {
    @ObservedObject var model: Library
    @Environment(\.dynamicTypeSize) private var type
    let page: Page
    @State private var picker = false
    @State private var query = ""
    @State private var filter = Filter.all
    @State private var folder = ""
    @State private var category: Kind?
    @State private var preview: Entry?
    @State private var confirm = false
    @State private var issues = false
    @State private var compare = false
    @State private var selectionMode = false
    @State private var selectedItems = [Entry]()
    @State private var groups = [[Entry]]()
    @State private var categories = [Bucket]()
    @State private var children = [Bucket]()
    @State private var shown = [Entry]()
    @State private var amount: Int64 = 0
    @State private var action: ReviewAction?
    @Environment(\.openURL) private var openURL
    private var filters: [Filter] { model.photos ? [.all,.shots,.large,.copies,.kept,.selected] : [.all,.folders,.large,.copies,.kept,.selected] }
    private var hasReport: Bool { model.report != nil }
    var body: some View {
        VStack(spacing:0) {
            header
            if model.working { progress }
            else if let report = model.report { results(report) }
            else { intro }
        }
        .toolbar(.hidden,for:.navigationBar)
        .fileImporter(isPresented:$picker, allowedContentTypes:[.folder],allowsMultipleSelection:false) { result in
            switch result {
            case .success(let urls): if let url = urls.first { model.start(folder:url) }
            case .failure(let error): model.message = error.localizedDescription
            }
        }
        .modifier(PreviewSheet(row:$preview,model:model))
        .sheet(item:$action) { item in Share(urls:item.urls) }
        .sheet(isPresented:$issues) { details }
        .alert("Tidy",isPresented:Binding(get:{model.message != nil},set:{if !$0 {model.message=nil}})) {
            if model.photos { Button("Settings") { if let url = URL(string:UIApplication.openSettingsURLString) { openURL(url) } } }
            Button("OK",role:.cancel) {}
        } message: { Text(model.message ?? "") }
        .alert("Compare contents?",isPresented:$compare) {
            Button("Cancel",role:.cancel) {}
            Button("Continue") { if model.photos { model.start(compare:true) } else { startComparison() } }
        } message: {
            Text(model.photos ? "Tidy reads each available original on this device. Videos can take time. No iCloud downloads are requested. Sizes exclude edits and Live Photo motion. Only single-resource assets are compared." : "Tidy reads files of matching sizes. File providers may download content. Known iCloud placeholders are skipped. No files are changed.")
        }
        .alert("Remove \(selectedItems.count) from Photos?",isPresented:$confirm) {
            Button("Cancel",role:.cancel) {}
            Button("Remove",role:.destructive) { model.removePhotos(selectedItems) }
        } message: { Text("This affects iCloud Photos and other synced devices. Review all selected items first. Recovery may be available in Recently Deleted.") }
        .onAppear { rebuild() }
        .onChange(of:model.working) { _,working in if !working { reset() } }
        .onChange(of:model.deleting) { _,busy in if !busy { reset() } }
        .onChange(of:model.locked) { _,_ in updateRows() }
        .onChange(of:model.selected) { _,_ in if filter == .selected { updateRows() } }
        .onChange(of:filter) { _,v in if v != .folders { folder = "" }; category = nil; query = ""; updateRows() }
        .onChange(of:folder) { _,_ in updateRows() }
        .onChange(of:category) { _,_ in updateRows() }
        .onChange(of:query) { _,_ in updateRows() }
    }
    private func startComparison() { model.start(folder: model.currentFolder,compare:true) }
    private func reset() {
        category = nil; folder = ""; query = ""; selectionMode = false
        filter = .all; rebuild()
    }
    private func rebuild() {
        guard let report = model.report else { return }
        amount = report.size
        groups = report.groups
        categories = report.buckets()
        updateRows()
    }
    private func updateRows() {
        guard let report = model.report else { return }
        children = filter == .folders ? report.buckets(parent:folder) : []
        shown = report.rows.filter { item in
            if let category, item.kind != category { return false }
            if !query.isEmpty && !item.name.localizedCaseInsensitiveContains(query) && !item.detail.localizedCaseInsensitiveContains(query) { return false }
            switch filter {
            case .all: return true
            case .copies: return false
            case .large: return (item.bytes ?? 0) >= 100_000_000
            case .folders: return item.directory == folder
            case .kept: return model.isLocked(item)
            case .selected: return model.selected.contains(item.id)
            case .shots: return item.shot
            }
        }
    }
    var header: some View {
        HStack(spacing:14) {
            Text(page.rawValue).font(.largeTitle.bold())
            Spacer()
            if hasReport && !model.working {
                if !model.photos { Button { picker = true } label: { Image(systemName:"folder.badge.plus").frame(width:44,height:44) }.accessibilityLabel("Choose another folder") }
                Button { model.rescan() } label: { Image(systemName:"arrow.clockwise").frame(width:44,height:44) }.accessibilityLabel("Refresh")
                Button(selectionMode ? "Done" : "Select") { selectionMode.toggle() }
            }
        }.disabled(model.deleting).padding(.horizontal,20).frame(maxWidth:1180).padding(.vertical,8)
    }
    var intro: some View {
        GeometryReader { geo in
            let split = geo.size.width >= 760 && geo.size.width > geo.size.height && !type.isAccessibilitySize
            let layout = split ? AnyLayout(HStackLayout(spacing:36)) : AnyLayout(VStackLayout(spacing:24))
            ScrollView {
                layout {
                    Hero(page:page)
                        .frame(width:split ? min(390,geo.size.width*0.4) : nil,
                               height:split ? 330:min(330,max(160,geo.size.height*0.36)))
                    VStack(alignment:split ? .leading:.center,spacing:20) {
                        Text(model.photos ? "Your camera roll" : "Inside a folder").font(.largeTitle.weight(.medium))
                        Text(model.photos ? "Find videos and screenshots, preview your photos and compare local originals. You choose which items Tidy can see." : "Choose a folder in Files, iCloud Drive or an attached drive. Explore its largest files and nested folders.").foregroundStyle(.secondary)
                        Button { if model.photos { model.start() } else { picker = true } } label: {
                            Label(model.photos ? "Review Photos" : "Choose folder",systemImage:page.symbol)
                                .font(.headline).padding(.vertical,17).padding(.horizontal,25).foregroundStyle(.black)
                                .background(page.tint.gradient,in:Capsule()).shadow(color:page.tint.opacity(0.24),radius:18)
                        }.padding(.vertical,12)
                        Label("Scanning never deletes anything", systemImage:"lock.fill").font(.footnote).foregroundStyle(.secondary)
                    }.multilineTextAlignment(split ? .leading:.center).frame(maxWidth:440)
                }.padding(24).frame(maxWidth:960,minHeight:geo.size.height*0.92).frame(maxWidth:.infinity)
            }
        }
    }
    var progress: some View {
        VStack(spacing:22) {
            Spacer()
            ProgressView().controlSize(.large)
            Text(model.phase).font(.title2).multilineTextAlignment(.center)
            Text("\(model.count) entries checked").monospacedDigit().foregroundStyle(.secondary)
            Button("Stop scan") { model.cancel() }.buttonStyle(.bordered).controlSize(.large)
            Spacer()
        }.padding()
    }
    func results(_ report: Report) -> some View {
        VStack(spacing:0) {
        GeometryReader { geo in
            let split = geo.size.width >= 790 && geo.size.width > geo.size.height && !type.isAccessibilitySize
            HStack(alignment:.top,spacing:18) {
                if split {
                    ScrollView {
                        summary(report, split:true)
                    }.frame(width:min(336,geo.size.width*0.36))
                }
                ScrollView {
                    LazyVStack(alignment:.leading,spacing:12,pinnedViews:[.sectionHeaders]) {
                        if !split { summary(report, split:false) }
                        Section {
                            resultRows
                        } header: {
                            scrollFilters.padding(.vertical,5)
                                .background(.ultraThinMaterial,in:RoundedRectangle(cornerRadius:22))
                        }
                    }.padding(.bottom,26)
                }.scrollDismissesKeyboard(.immediately)
            }
            .padding(.horizontal,18).frame(maxWidth:1180).frame(maxWidth:.infinity)
        }
        if !model.selected.isEmpty { tray(report).fixedSize(horizontal:false,vertical:true) }
        }
        .disabled(model.deleting)
    }
    @ViewBuilder private var resultRows: some View {
                if filter == .copies {
                    if !model.compared { Text("Compare contents to find matching files.").foregroundStyle(.secondary) }
                    else if groups.isEmpty { Text("No matches among the items compared.").foregroundStyle(.secondary) }
                    else { Text("Matching size and SHA-256. Keep a reference copy. Check albums, edits and paths before removing anything.").font(.footnote).foregroundStyle(.secondary) }
                    ForEach(groups,id:\.first?.id) { group in
                        Section {
                            ForEach(group) { item in line(item) }
                        } header: {
                            Text("\(group.count) copies  ·  \(pretty(group.first?.bytes)) each").font(.headline).padding(.top)
                        }
                    }
                } else {
                    if filter == .folders { directories }
                    if filter == .large && !model.measured { Text("Measure local originals first to see large items.") }
                    HStack {
                        Image(systemName:"magnifyingglass")
                        TextField("Search \(shown.count) items",text:$query).autocorrectionDisabled()
                        if !query.isEmpty { Button { query="" } label: { Image(systemName:"xmark.circle.fill") }.accessibilityLabel("Clear search") }
                    }.padding(13).background(.white.opacity(0.09),in:RoundedRectangle(cornerRadius:15))
                    if shown.isEmpty && children.isEmpty { Text("No items in this view").foregroundStyle(.secondary).padding(.vertical,20) }
                    ForEach(shown) { item in line(item) }
                }
    }
    func summary(_ report: Report, split:Bool) -> some View {
        VStack(alignment:.leading,spacing:13) {
            Text(model.scope).font(.headline).lineLimit(2)
            Text(model.measured ? pretty(amount) : "\(report.rows.count) items").font(.largeTitle.weight(.medium)).monospacedDigit()
            Text(model.measured ? "\(report.rows.count) items  ·  \(model.photos ? "Local originals" : "Logical size")" : "Newest first  ·  Sizes not measured").font(.subheadline).foregroundStyle(.secondary)
            if amount > 0 {
                GeometryReader { area in
                    HStack(spacing:0) {
                        ForEach(categories) { b in
                            Rectangle().fill(Kind(rawValue:b.id)?.ink ?? .white).frame(width:area.size.width*CGFloat(b.size)/CGFloat(amount))
                        }
                    }.clipShape(Capsule())
                }.frame(height:8)
            }
            if split {
                VStack(spacing:2) {
                    ForEach(categories) { b in categoryButton(b,wide:true) }
                }
            } else {
                ScrollView(.horizontal,showsIndicators:false) {
                    HStack(spacing:14) { ForEach(categories) { b in categoryButton(b,wide:false) } }
                }
            }
            if !model.compared {
                Button { compare = true } label: {
                    Label(model.photos ? "Measure & compare" : "Compare duplicates",systemImage:"square.on.square")
                        .font(.subheadline.bold()).foregroundStyle(page.tint)
                }.disabled(report.rows.isEmpty)
            } else {
                Button("\(groups.count) matching groups ›") { filter = .copies }.foregroundStyle(page.tint)
            }
            Button { issues = true } label: {
                Label("\(report.issueCount) unavailable  ·  Scan details",systemImage:"info.circle").font(.footnote)
            }
            if model.limited { Button("Change selected photos") { managePhotos() }.font(.footnote.bold()) }
        }.glass()
    }
    func categoryButton(_ b:Bucket,wide:Bool) -> some View {
        let k = Kind(rawValue:b.id)
        return Button {
            let next = category == k ? nil : k
            filter = .all
            DispatchQueue.main.async { category = next }
        } label: {
            HStack(spacing:6) {
                Label(b.id,systemImage:k?.symbol ?? "doc")
                if wide { Spacer() }
                Text(model.measured ? pretty(b.size) : String(b.count)).monospacedDigit()
                if category == k { Image(systemName:"checkmark") }
            }.font(wide ? .subheadline.weight(.semibold):.caption.bold())
                .frame(minHeight:44).foregroundStyle(k?.ink ?? .white)
        }
    }
    func managePhotos() {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first { $0.activationState == .foregroundActive }
        if let host = scene?.windows.first(where:\.isKeyWindow)?.rootViewController {
            PHPhotoLibrary.shared().presentLimitedLibraryPicker(from:host) { _ in Task { @MainActor in model.rescan() } }
        }
    }
    var scrollFilters: some View {
        ScrollView(.horizontal,showsIndicators:false) {
            HStack(spacing:8) {
                ForEach(filters) { tab in
                    Button(tab.rawValue) { if tab == .all { category = nil }; filter = tab }
                        .font(.subheadline.weight(.medium)).padding(.horizontal,14).frame(minHeight:44)
                        .foregroundStyle(filter == tab ? Color.black : Color.white)
                        .background(filter == tab ? page.tint : Color.white.opacity(0.09),in:Capsule())
                }
            }
        }
    }
    @ViewBuilder var directories: some View {
        if !folder.isEmpty {
            Button { folder = (folder as NSString).deletingLastPathComponent; query = "" } label: {
                Label(folder,systemImage:"chevron.left").lineLimit(2).font(.headline)
            }
        }
        ForEach(children) { b in
            Button { folder = b.id; query = "" } label: {
                HStack {
                    Image(systemName:"folder.fill").foregroundStyle(page.tint)
                    Text((b.id as NSString).lastPathComponent).lineLimit(1)
                    Spacer()
                    Text(pretty(b.size)).font(.subheadline)
                    Image(systemName:"chevron.right")
                }.padding(.vertical,10)
            }
        }
    }
    func line(_ item: Entry) -> some View {
        HStack(spacing:10) {
            if selectionMode || filter == .selected {
                Button {
                    if model.selected.contains(item.id) { model.selected.remove(item.id) }
                    else { model.selected.insert(item.id) }
                } label: {
                    Image(systemName:model.selected.contains(item.id) ? "checkmark.circle.fill" : "circle")
                        .font(.title2).frame(width:44,height:44)
                }.accessibilityLabel(model.selected.contains(item.id) ? "Deselect \(item.name)" : "Select \(item.name)").disabled(model.isLocked(item) || item.favorite || item.online)
            }
            Button {
                if item.url != nil && !DiskIndex.sameVersion(item) { model.message = "Download the original in Files or refresh this folder before previewing it." }
                else { preview = item }
            } label: {
                HStack(spacing:12) {
                    Thumb(row:item).overlay(alignment:.bottomTrailing) {
                        if !selectionMode && filter != .selected && model.selected.contains(item.id) {
                            Image(systemName:"checkmark.circle.fill").symbolRenderingMode(.palette)
                                .foregroundStyle(.black,page.tint).background(.black,in:Circle()).accessibilityLabel("Selected")
                        }
                    }
                    VStack(alignment:.leading,spacing:4) {
                        Text(item.name).font(.subheadline.weight(.semibold)).lineLimit(1).truncationMode(.middle)
                        Text(item.detail).font(.caption).lineLimit(1).truncationMode(.middle).foregroundStyle(.secondary)
                        HStack(spacing:5) {
                            if item.bytes != nil { Text(pretty(item.bytes)) }
                            if item.seconds > 0 { Text(Duration.seconds(item.seconds).formatted(.time(pattern:.minuteSecond))) }
                            if item.online { Text("Unavailable") }
                            if item.favorite { Image(systemName:"heart.fill") }
                        }.font(.caption.bold()).foregroundStyle(page.tint)
                    }
                    Spacer(minLength:0)
                }.contentShape(Rectangle())
            }.buttonStyle(.plain)
            Button { model.toggleLock(item) } label: {
                Image(systemName:model.isLocked(item) ? "lock.fill" : "lock.open").foregroundStyle(model.isLocked(item) ? page.tint : .white.opacity(0.55)).frame(width:44,height:44)
            }.accessibilityLabel(model.isLocked(item) ? "Unprotect" : "Protect")
        }.padding(.vertical,5)
    }
    func tray(_ report: Report) -> some View {
        HStack {
            Button("Clear") { model.selected.removeAll() }.frame(minHeight:44)
            Spacer()
            Button("\(model.selected.count) selected") { filter = .selected }.frame(minHeight:44)
            Spacer()
            if model.photos {
                Button("Remove",role:.destructive) {
                    let items = report.rows.filter { model.selected.contains($0.id) }
                    if groups.contains(where:{ group in group.allSatisfy { model.selected.contains($0.id) } }) {
                        model.message = "Keep at least one photo in each matching group."
                    } else { selectedItems = items; confirm = true }
                }.foregroundStyle(.red).frame(minHeight:44)
            } else {
                Button("Share") {
                    let items = report.rows.filter { model.selected.contains($0.id) }
                    if items.allSatisfy(DiskIndex.sameVersion) { action = ReviewAction(urls:items.compactMap(\.url)) }
                    else { model.message = "Some entries changed. Please refresh." }
                }
            }
        }.buttonStyle(.plain).font(.subheadline.bold()).frame(minHeight:44).padding(.horizontal,20).padding(.vertical,7).background(.ultraThinMaterial)
    }
    var details: some View {
        NavigationStack {
            List {
                Text(model.photos ? "Measurement reads local original photos and videos. Cloud-only resources, edits and Live Photo motion may be excluded. Favorites cannot be removed here." : "Sizes include logical file bytes, which can include cloud content. Hidden entries, packages and links are skipped. Remove files in the Files app after reviewing them here.")
                Text("Protect excludes an item from selection on this device. Tap the lock again to unprotect.")
                if let report = model.report {
                    Text("\(report.skipped) links or packages skipped · \(report.issueCount) unavailable")
                    ForEach(Array(report.issues.enumerated()),id:\.offset) { issue in Text(issue.element) }
                }
            }.navigationTitle("Scan details").toolbar { Button("Done") { issues = false } }
        }
    }
}
extension Kind {
    var ink: Color {
        switch self { case .video: return .cyan; case .photo: return .mint; case .sound: return .orange; case .document: return .yellow; case .archive: return .pink; case .other: return .white }
    }
}
