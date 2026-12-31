import Foundation
@main struct Checks {
    static func main() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? fm.removeItem(at: root) }
        let sub = root.appendingPathComponent("Projects/Film")
        try fm.createDirectory(at: sub,withIntermediateDirectories: true)
        for (path,data) in [("a.mov","one"),("b.mov","two"),("Projects/Film/c.mov","one"),("Projects/cover.png","abcd"),(".hidden","secret"),("empty",""),("empty2","")] {
            try Data(data.utf8).write(to: root.appendingPathComponent(path))
        }
        try fm.createSymbolicLink(at: sub.appendingPathComponent("loop"),withDestinationURL: root)
        let index = try DiskIndex.inspect(root) {_ in}
        precondition(index.rows.count == 6 && index.size == 13 && index.skipped == 1)
        precondition(index.buckets(parent: "").first?.size == 7)
        precondition(index.buckets(parent: "Projects").first?.id == "Projects/Film")
        precondition(index.buckets().first?.id == "Videos")
        let compared = try DiskIndex.compare(index) {_ in}
        precondition(compared.groups.count == 1 && compared.groups[0].count == 2)
        try Data("different".utf8).write(to: sub.appendingPathComponent("c.mov"))
        let updated = try DiskIndex.compare(compared) {_ in}
        precondition(updated.groups.isEmpty && updated.issueCount == 1)
        print("PASS · folder traversal, sizes, kinds, hidden files, symlinks, nested totals, content matches and changed files")
    }
}
