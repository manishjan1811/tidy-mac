import Foundation
import Photos
import CryptoKit
import SwiftUI
import UIKit

enum MediaProblem: LocalizedError {
    case denied, changed, unavailable
    var errorDescription: String? {
        switch self {
        case .denied: return "Photo access is off. In Settings, allow Selected Photos or Full Access for Tidy."
        case .changed: return "This item changed or is no longer available. Refresh before reviewing it again."
        case .unavailable: return "The original is unavailable locally."
        }
    }
}

final class Stream: @unchecked Sendable {
    private var hash = SHA256()
    private var size: Int64 = 0
    private let lock = NSLock()
    private var cancelled = false
    private var request: PHAssetResourceDataRequestID?
    func cancel() {
        lock.lock()
        cancelled = true
        let active = request
        lock.unlock()
        if let active { PHAssetResourceManager.default().cancelDataRequest(active) }
    }
    func append(_ data: Data) {
        lock.lock()
        defer { lock.unlock() }
        hash.update(data: data)
        size += Int64(data.count)
    }
    func finish() -> (Int64,String) {
        lock.lock()
        defer { lock.unlock() }
        request = nil
        return (size, Data(hash.finalize()).base64EncodedString())
    }
    func start(_ id: PHAssetResourceDataRequestID) {
        lock.lock()
        request = id
        let stop = cancelled
        lock.unlock()
        if stop { PHAssetResourceManager.default().cancelDataRequest(id) }
    }
    func read(_ resource: PHAssetResource) async throws -> (Int64,String) {
        try await withTaskCancellationHandler(operation: {
            try Task.checkCancellation()
            return try await withCheckedThrowingContinuation { continuation in
                let options = PHAssetResourceRequestOptions()
                options.isNetworkAccessAllowed = false
                let id = PHAssetResourceManager.default().requestData(for: resource, options: options, dataReceivedHandler: { [self] data in
                    append(data)
                }, completionHandler: { [self] error in
                    if let error { continuation.resume(throwing: error) }
                    else { continuation.resume(returning: finish()) }
                })
                start(id)
            }
        }, onCancel: { self.cancel() })
    }
}

enum PhotoIndex {
    static func asset(_ id: String) -> PHAsset? {
        PHAsset.fetchAssets(withLocalIdentifiers: [id], options: nil).firstObject
    }
    static func scan(deep: Bool, progress: (Int) -> Void) async throws -> Report {
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        let assets = PHAsset.fetchAssets(with: options)
        var result = Report()
        for i in 0..<assets.count {
            try Task.checkCancellation()
            let a = assets.object(at: i)
            guard a.mediaType == .image || a.mediaType == .video else { continue }
            let video = a.mediaType == .video
            let parts = PHAssetResource.assetResources(for: a)
            let primary = parts.first(where: { $0.type == (video ? .video : .photo) })
            let shot = a.mediaSubtypes.contains(.photoScreenshot)
            let label = video ? "Video" : shot ? "Screenshot" : a.mediaSubtypes.contains(.photoLive) ? "Live Photo" : "Photo"
            var row = Entry(id: a.localIdentifier, name: primary?.originalFilename ?? label,
                            detail: "\(label)  ·  \(a.pixelWidth) × \(a.pixelHeight)", kind: video ? .video : .photo,
                            bytes: nil, date: a.modificationDate, favorite: a.isFavorite, shot: shot,
                            seconds: a.duration, simplePhoto: parts.count == 1 && primary != nil)
            result.visited += 1
            if (deep && i % 5 == 0) || i % 100 == 0 { progress(i+1) }
            if deep {
                do {
                    guard let primary else { throw MediaProblem.unavailable }
                    let (bytes, digest) = try await Stream().read(primary)
                    row.bytes = bytes
                    if row.simplePhoto { row.digest = digest }
                } catch {
                    try Task.checkCancellation()
                    row.online = true
                    result.issue("\(row.name) · Local original unavailable")
                }
            }
            result.rows.append(row)
        }
        if deep { result.rows.sort { ($0.bytes ?? -1) > ($1.bytes ?? -1) } }
        return result
    }
}

@MainActor final class Library: ObservableObject {
    @Published var report: Report?
    @Published var working = false
    @Published var phase = ""
    @Published var count = 0
    @Published var message: String?
    @Published var measured = false
    @Published var scope = ""
    @Published var limited = false
    @Published var compared = false
    @Published var history = [Snapshot]()
    @Published var locked = Set<String>()
    @Published var selected = Set<String>()
    @Published var deleting = false
    private var root: URL?
    var currentFolder: URL? { root }
    private var job: Task<Void,Never>?
    let photos: Bool
    private var reportKey: String { photos ? "photoHistory" : "fileHistory" }
    private var locksKey: String { photos ? "photoKeep" : "fileKeep" }
    init(photos: Bool) {
        self.photos = photos
        history = (try? JSONDecoder().decode([Snapshot].self, from: UserDefaults.standard.data(forKey: reportKey) ?? Data())) ?? []
        locked = Set(UserDefaults.standard.stringArray(forKey: locksKey) ?? [])
    }
    deinit { root?.stopAccessingSecurityScopedResource() }
    func clearHistory() {
        history = []
        UserDefaults.standard.removeObject(forKey: reportKey)
    }
    func token(_ row: Entry) -> String { Data(SHA256.hash(data: Data(row.id.utf8))).base64EncodedString() }
    func isLocked(_ row: Entry) -> Bool { locked.contains(token(row)) }
    func toggleLock(_ row: Entry) {
        let id = token(row)
        if locked.contains(id) { locked.remove(id) }
        else { locked.insert(id); selected.remove(row.id) }
        UserDefaults.standard.set(Array(locked), forKey: locksKey)
    }
    func cancel() { job?.cancel() }
    func rescan() { start(folder: root) }

    func start(folder: URL? = nil, compare: Bool = false) {
        guard !working, !deleting else { return }
        if !photos && folder == nil { return }
        let old = report
        let newFolder = !photos && folder != root
        if newFolder && folder?.startAccessingSecurityScopedResource() != true {
            message = "This folder could not be opened. Choose it again in Files."
            return
        }
        working = true
        count = 0
        phase = compare ? (photos ? "Reading local originals" : "Comparing matching sizes") : (photos ? "Finding photos and videos" : "Measuring files")
        let media = photos
        let progress: @Sendable (Int) -> Void = { [weak self] n in
            Task { @MainActor in if self?.working == true { self?.count = n } }
        }
        job = Task {
            defer { working = false; job = nil }
            var retained = false
            defer { if newFolder && !retained { folder?.stopAccessingSecurityScopedResource() } }
            do {
                var partial = false
                if media {
                    let access = await PHPhotoLibrary.requestAuthorization(for: .readWrite)
                    guard access == .limited || access == .authorized else { throw MediaProblem.denied }
                    partial = access == .limited
                }
                try Task.checkCancellation()
                let worker = Task.detached(priority: .utility) { () throws -> Report in
                    if media { return try await PhotoIndex.scan(deep: compare, progress: progress) }
                    if compare, let old { return try DiskIndex.compare(old, progress: progress) }
                    guard let folder else { throw MediaProblem.unavailable }
                    return try DiskIndex.inspect(folder, progress: progress)
                }
                let fresh = try await withTaskCancellationHandler(operation: { try await worker.value }, onCancel: { worker.cancel() })
                try Task.checkCancellation()
                if newFolder { root?.stopAccessingSecurityScopedResource(); root = folder; retained = true }
                scope = media ? (partial ? "Selected photos" : "Photo library") : (folder?.lastPathComponent ?? "Files")
                report = fresh
                selected.removeAll()
                limited = partial
                measured = !media || compare
                compared = compare
                if measured && (media || !compare) {
                    let key = Data(SHA256.hash(data: Data((folder?.path ?? scope).utf8))).base64EncodedString()
                    let record = Snapshot(id: UUID(), scope: key, name: scope, date: Date(), size: fresh.size,
                                          count: fresh.rows.count, partial: partial || fresh.issueCount > 0 || fresh.rows.contains { $0.bytes == nil })
                    history = Array(([record] + history).prefix(60))
                    UserDefaults.standard.set(try? JSONEncoder().encode(history),forKey: reportKey)
                }
            } catch is CancellationError { }
            catch { if !Task.isCancelled { message = error.localizedDescription } }
        }
    }
    func removePhotos(_ items: [Entry]) {
        guard photos, !working, !deleting, !items.isEmpty else { return }
        deleting = true
        Task {
            defer { deleting = false }
            do {
                let deletingIDs = Set(items.map(\.id))
                for group in report?.groups ?? [] where group.contains(where: { deletingIDs.contains($0.id) }) {
                    let kept = group.contains { row in
                        guard !deletingIDs.contains(row.id), let asset = PhotoIndex.asset(row.id) else { return false }
                        return asset.modificationDate == row.date
                    }
                    guard kept else { throw MediaProblem.changed }
                }
                let assets = try items.map { item -> PHAsset in
                    guard !isLocked(item), let a = PhotoIndex.asset(item.id), a.modificationDate == item.date,
                          !a.isFavorite, a.canPerform(.delete) else { throw MediaProblem.changed }
                    return a
                }
                try await PHPhotoLibrary.shared().performChanges {
                    PHAssetChangeRequest.deleteAssets(assets as NSArray)
                }
                let ids = Set(items.map(\.id))
                report?.rows.removeAll { ids.contains($0.id) }
                selected.subtract(ids)
                message = "Removed from Photos. Check Recently Deleted in Photos to recover items while available."
            } catch { message = error.localizedDescription }
        }
    }
}
