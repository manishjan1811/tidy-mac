import SwiftUI
import Photos
import QuickLook
import AVKit

struct ReviewAction: Identifiable {
    let id = UUID()
    let urls: [URL]
}
struct Share: UIViewControllerRepresentable {
    let urls: [URL]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems:urls,applicationActivities:nil)
    }
    func updateUIViewController(_ controller:UIActivityViewController,context:Context) {}
}
struct QuickLook: UIViewControllerRepresentable {
    let url: URL
    final class Source: NSObject, QLPreviewControllerDataSource {
        let url: URL
        init(_ url:URL) { self.url = url }
        func numberOfPreviewItems(in controller:QLPreviewController) -> Int { 1 }
        func previewController(_ controller:QLPreviewController,previewItemAt index:Int) -> QLPreviewItem { url as NSURL }
    }
    func makeCoordinator() -> Source { Source(url) }
    func makeUIViewController(context:Context) -> QLPreviewController {
        let controller = QLPreviewController()
        controller.dataSource = context.coordinator
        return controller
    }
    func updateUIViewController(_ controller:QLPreviewController,context:Context) {}
}
struct Thumb: View {
    let row: Entry
    @State private var picture: UIImage?
    @State private var request: PHImageRequestID?
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius:12).fill(row.kind.ink.opacity(0.15))
            if let picture { Image(uiImage:picture).resizable().scaledToFill() }
            else { Image(systemName:row.kind.symbol).foregroundStyle(row.kind.ink) }
        }.frame(width:52,height:52).clipShape(RoundedRectangle(cornerRadius:12))
        .onAppear {
            guard row.url == nil, let asset = PhotoIndex.asset(row.id) else { return }
            let options = PHImageRequestOptions()
            options.deliveryMode = .fastFormat
            options.isNetworkAccessAllowed = false
            request = PHImageManager.default().requestImage(for:asset,targetSize:CGSize(width:156,height:156),contentMode:.aspectFill,options:options) { image,_ in
                DispatchQueue.main.async { picture = image }
            }
        }.onDisappear {
            if let request { PHImageManager.default().cancelImageRequest(request) }
            picture = nil
        }
    }
}
struct Detail: View {
    let row: Entry
    @ObservedObject var model: Library
    @Environment(\.dismiss) private var dismiss
    @State private var image: UIImage?
    @State private var player: AVPlayer?
    @State private var unavailable = false
    @State private var request: PHImageRequestID?
    var body: some View {
        NavigationStack {
            VStack(spacing:14) {
                Group {
                    if let url = row.url {
                        if QLPreviewController.canPreview(url as NSURL) { QuickLook(url:url) }
                        else { ContentUnavailableView("No preview",systemImage:"doc") }
                    } else if let player { VideoPlayer(player:player) }
                    else if let image { Image(uiImage:image).resizable().scaledToFit() }
                    else if unavailable { ContentUnavailableView("Open the original in Photos",systemImage:"icloud.slash") }
                    else { ProgressView() }
                }.frame(maxWidth:.infinity,maxHeight:.infinity)
                ScrollView {
                    VStack(alignment:.leading,spacing:8) {
                        Text(row.name).font(.headline).textSelection(.enabled)
                        Text(row.detail).textSelection(.enabled).font(.subheadline)
                        if row.bytes != nil { Text(pretty(row.bytes)).bold() }
                        if let date = row.date { Text("Modified \(date.formatted())").font(.caption) }
                        if row.favorite { Label("Favorite · Kept",systemImage:"heart.fill") }
                        if row.url != nil { Text("Manage or remove the original in Files.").font(.caption) }
                    }.frame(maxWidth:.infinity,alignment:.leading).padding(.horizontal)
                }.frame(maxHeight:155)
            }.navigationTitle("Preview").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement:.cancellationAction) { Button("Done") { dismiss() } }
                ToolbarItem(placement:.primaryAction) { Button(model.isLocked(row) ? "Unprotect" : "Protect") { model.toggleLock(row) } }
            }
        }.onAppear { load() }
        .onDisappear {
            player?.pause()
            if let request { PHImageManager.default().cancelImageRequest(request) }
        }
    }
    func load() {
        guard row.url == nil else { return }
        guard let asset = PhotoIndex.asset(row.id) else { unavailable = true; return }
        if row.kind == .video {
            let options = PHVideoRequestOptions()
            options.isNetworkAccessAllowed = false
            request = PHImageManager.default().requestPlayerItem(forVideo:asset,options:options) { item,_ in
                DispatchQueue.main.async {
                    if let item { player = AVPlayer(playerItem:item) } else { unavailable = true }
                }
            }
        } else {
            let options = PHImageRequestOptions()
            options.isNetworkAccessAllowed = false
            options.deliveryMode = .highQualityFormat
            request = PHImageManager.default().requestImage(for:asset,targetSize:CGSize(width:2200,height:2200),contentMode:.aspectFit,options:options) { result,_ in
                DispatchQueue.main.async { image = result; unavailable = result == nil }
            }
        }
    }
}
