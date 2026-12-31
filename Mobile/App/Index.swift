import Foundation
import CryptoKit
import UniformTypeIdentifiers

enum Kind: String, CaseIterable, Codable {
    case video = "Videos", photo = "Photos", sound = "Audio", document = "Documents", archive = "Archives", other = "Other"
    var symbol: String {
        switch self {
        case .video: return "play.rectangle.fill"
        case .photo: return "photo.fill"
        case .sound: return "waveform"
        case .document: return "doc.text.fill"
        case .archive: return "archivebox.fill"
        case .other: return "doc.fill"
        }
    }
    static func identify(_ url: URL) -> Self {
        guard let t = UTType(filenameExtension: url.pathExtension) else { return .other }
        if t.conforms(to: .movie) { return .video }
        if t.conforms(to: .image) { return .photo }
        if t.conforms(to: .audio) { return .sound }
        if t.conforms(to: .archive) { return .archive }
        if t.conforms(to: .text) || t.conforms(to: .pdf) || ["pages","numbers","xlsx","docx","pptx"].contains(url.pathExtension.lowercased()) { return .document }
        return .other
    }
}

func pretty(_ n: Int64?) -> String {
    guard let n else { return "Unknown" }
    return ByteCountFormatter.string(fromByteCount: n, countStyle: .file)
}

struct Entry: Identifiable, Hashable {
    let id: String
    let name: String
    let detail: String
    let kind: Kind
    var bytes: Int64?
    let date: Date?
    var url: URL?
    var digest: String?
    var online = false
    var favorite = false
    var shot = false
    var seconds: Double = 0
    var simplePhoto = false
    var directory: String { (detail as NSString).deletingLastPathComponent }
}

struct Bucket: Identifiable {
    var id: String
    var count: Int = 0
    var size: Int64 = 0
    var unknown: Int = 0
}
struct Report {
    var rows = [Entry]()
    var issues = [String]()
    var skipped = 0
    var issueCount = 0
    var visited = 0
    mutating func issue(_ text: String) {
        issueCount += 1
        if issues.count < 30 { issues.append(text) }
    }
    var size: Int64 { rows.reduce(0) { $0 + ($1.bytes ?? 0) } }
    var groups: [[Entry]] {
        var dict = [String: [Entry]]()
        for row in rows {
            if let bytes = row.bytes, bytes > 0, let digest = row.digest {
                dict["\(bytes):\(digest)", default: []].append(row)
            }
        }
        return dict.values.filter { $0.count > 1 }.sorted { ($0.first?.bytes ?? 0) > ($1.first?.bytes ?? 0) }
    }
    func buckets(parent: String? = nil) -> [Bucket] {
        var map = [String: Bucket]()
        for row in rows {
            let key: String
            if let parent {
                let dir = row.directory
                if dir == parent { continue }
                let prefix = parent.isEmpty ? "" : parent + "/"
                if !dir.hasPrefix(prefix) { continue }
                guard let next = dir.dropFirst(prefix.count).split(separator: "/").first else { continue }
                key = prefix + String(next)
            } else { key = row.kind.rawValue }
            map[key, default: Bucket(id: key)].count += 1
            map[key]?.size += row.bytes ?? 0
            if row.bytes == nil { map[key]?.unknown += 1 }
        }
        return map.values.sorted { $0.size > $1.size }
    }
}
struct Snapshot: Codable, Identifiable {
    let id: UUID
    let scope: String
    let name: String
    let date: Date
    let size: Int64
    let count: Int
    let partial: Bool
    func delta(in history: [Self]) -> Int64? {
        guard !partial, let last = history.first(where: { $0.scope == scope && $0.date < date && !$0.partial }) else { return nil }
        return size - last.size
    }
}

enum DiskIndex {
    static func inspect(_ root: URL, progress: (Int) -> Void) throws -> Report {
        let keys: Set<URLResourceKey> = [.isDirectoryKey,.isSymbolicLinkKey,.isRegularFileKey,.isPackageKey,.fileSizeKey,.contentModificationDateKey,.ubiquitousItemDownloadingStatusKey]
        var result = Report()
        var pending = [root]
        let components = root.standardizedFileURL.pathComponents.count
        while let folder = pending.popLast() {
            try Task.checkCancellation()
            do {
                let items = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: Array(keys), options: [.skipsHiddenFiles])
                for url in items {
                    try Task.checkCancellation()
                    result.visited += 1
                    if result.visited % 200 == 0 { progress(result.visited) }
                    do {
                        let v = try url.resourceValues(forKeys: keys)
                        if v.isSymbolicLink == true || v.isPackage == true { result.skipped += 1; continue }
                        if v.isDirectory == true { pending.append(url); continue }
                        guard v.isRegularFile == true else { result.skipped += 1; continue }
                        let path = url.standardizedFileURL.pathComponents.dropFirst(components).joined(separator: "/")
                        let cloud = v.ubiquitousItemDownloadingStatus == .notDownloaded
                        result.rows.append(Entry(id: url.path, name: url.lastPathComponent, detail: path, kind: .identify(url), bytes: v.fileSize.map { Int64($0) }, date: v.contentModificationDate, url: url, online: cloud))
                    } catch { result.issue("\(url.lastPathComponent) · \(error.localizedDescription)") }
                }
            } catch is CancellationError { throw CancellationError() }
            catch {
                if folder == root { throw error }
                result.issue("\(folder.lastPathComponent) · \(error.localizedDescription)")
            }
        }
        result.rows.sort { ($0.bytes ?? -1) > ($1.bytes ?? -1) }
        return result
    }

    static func sameVersion(_ row: Entry) -> Bool {
        guard let url = row.url, let values = try? url.resourceValues(forKeys: [.isSymbolicLinkKey,.isRegularFileKey,.fileSizeKey,.contentModificationDateKey,.ubiquitousItemDownloadingStatusKey]) else { return false }
        return values.isRegularFile == true && values.isSymbolicLink != true &&
            values.fileSize.map({ Int64($0) }) == row.bytes && row.date == values.contentModificationDate &&
            values.ubiquitousItemDownloadingStatus != .notDownloaded
    }

    static func compare(_ input: Report, progress: (Int) -> Void) throws -> Report {
        var result = input
        var counts = [Int64: Int]()
        for item in input.rows {
            if let bytes = item.bytes, bytes > 0 { counts[bytes, default: 0] += 1 }
        }
        for (i, row) in input.rows.enumerated() {
            try Task.checkCancellation()
            result.rows[i].digest = nil
            guard let url = row.url, !row.online, let n = row.bytes, (counts[n] ?? 0) > 1 else { continue }
            progress(i + 1)
            do {
                guard sameVersion(row) else { throw CocoaError(.fileReadUnknown) }
                let handle = try FileHandle(forReadingFrom: url)
                defer { try? handle.close() }
                var hash = SHA256()
                var read: Int64 = 0
                while let data = try handle.read(upToCount: 1024 * 1024), !data.isEmpty {
                    try Task.checkCancellation()
                    hash.update(data: data)
                    read += Int64(data.count)
                }
                guard read == n, sameVersion(row) else { throw CocoaError(.fileReadUnknown) }
                result.rows[i].digest = Data(hash.finalize()).base64EncodedString()
            } catch is CancellationError { throw CancellationError() }
            catch { result.issue("\(row.name) · Changed or unreadable") }
        }
        return result
    }
}
