import Foundation
import Darwin

// Read the existing metadata index. Never log personal paths or mutate the index.
@main struct CoverageCheck {
    static func main() throws {
        let root=FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Tidy Native/Last scans")
        let base=root.appendingPathComponent("Mac.gz"),delta=root.appendingPathComponent("Mac.delta.gz")
        let manifest=try JSONSerialization.jsonObject(with:Data(contentsOf:root.appendingPathComponent("Mac.json"))) as! [String:Any]
        let start=ProcessInfo.processInfo.systemUptime
        guard let s=Storage(dataRoot,ScanControl(),cache:base,patch:manifest["patch"] as? Bool == true ? delta:nil) else{throw CocoaError(.fileReadCorruptFile)}
        let stats=s.coverage
        precondition(stats.total==s.count && s.count==manifest["count"] as? Int)
        print("Restored",s.count,"raw codes",s.issues,"in",ProcessInfo.processInfo.systemUptime-start)
        var partition=[Int](repeating:0,count:CoverageKind.allCases.count)
        for i in s.nodes.indices {partition[s.coverageKind(i).rawValue]+=1}
        for kind in CoverageKind.allCases {
            precondition(stats[kind]==partition[kind.rawValue])
            print(kind.title,stats[kind])
        }
        let direct=s.query(Request(page:.gaps),ScanControl())
        precondition(direct.count==stats.direct && Set(direct).count==direct.count)
        for i in direct {
            let n=s.nodes[i]
            if n.dir && n.end==i+1 {precondition(s.itemCount(i)=="Not counted")}
            if s.coverageKind(i) == .system {precondition(n.issue==EACCES)}
            if s.coverageKind(i) == .virtual {precondition(st_is_virtual(s.raw,s.path(i)))}
        }
        let volume=s.query(Request(page:.gaps,coverageFilter:.virtual),ScanControl())
        precondition(volume.count==stats[.virtual])
        print("Cloud-only partial parents",stats.cloudParents)
        print("PASS • saved index, category partition and read-only exception list")
    }
}
