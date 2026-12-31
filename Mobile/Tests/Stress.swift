import Foundation
@main struct Stress {
    static func main() async throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at:root,withIntermediateDirectories:true)
        defer { try? fm.removeItem(at:root) }
        for i in 0..<50 {
            let set = root.appendingPathComponent("Set \(i) 🗃")
            try fm.createDirectory(at:set,withIntermediateDirectories:true)
            for file in 0..<50 {
                try Data("Data-\(file)".utf8).write(to:set.appendingPathComponent("File \(file).png"))
            }
        }
        let scan = try DiskIndex.inspect(root) { _ in }
        precondition(scan.buckets(parent:"").count==50 && scan.rows.count==2500)
        precondition(scan.buckets(parent:"").reduce(Int64(0)){$0+$1.size}==scan.size)
        let verified = try DiskIndex.compare(scan) { _ in }
        precondition(verified.groups.count==50 && verified.groups.allSatisfy{$0.count==50})
        let task = Task.detached { try DiskIndex.compare(scan) { _ in } }
        task.cancel()
        do { _ = try await task.value; fatalError() } catch is CancellationError {}
        let previous = Snapshot(id:UUID(),scope:"a",name:"Files",date:Date(timeIntervalSince1970:1),size:1,count:10,partial:false)
        let partial = Snapshot(id:UUID(),scope:"a",name:"Files",date:Date(timeIntervalSince1970:2),size:3,count:10,partial:true)
        let current = Snapshot(id:UUID(),scope:"a",name:"Files",date:Date(timeIntervalSince1970:3),size:4,count:10,partial:false)
        precondition(current.delta(in:[current,partial,previous])==3 && partial.delta(in:[previous])==nil)
        print("PASS · 2500 files, 50 groups, Unicode folder paths, totals, cancellation and incomplete baseline filtering")
    }
}
