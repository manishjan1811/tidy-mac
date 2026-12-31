import Foundation
import Darwin

struct RecentIndex:Codable,Identifiable {
    let root:String
    let time:Date
    let total:Int64
    let count:Int
    let gaps:Int
    var patch:Bool?=nil
    var tracking:Bool?=nil
    var report:RefreshSummary?=nil
    static func delta(_ mac:Bool)->URL { folder.appendingPathComponent(mac ? "Mac.delta.gz":"Folder.delta.gz") }
    var id:String {root}
    var label:String {root==dataRoot ? "Mac data":leaf(root)}
    static var folder:URL {storageBase.appendingPathComponent("Last scans",isDirectory:true)}
    static func file(_ mac:Bool)->URL{folder.appendingPathComponent(mac ? "Mac.gz":"Folder.gz")}
    static func manifest(_ mac:Bool)->URL{folder.appendingPathComponent(mac ? "Mac.json":"Folder.json")}
    var url:URL{Self.file(root==dataRoot)}
    var diskBytes:Int64 {
        let files = patch==true ? [url,Self.delta(root==dataRoot)]:[url]
        return files.reduce(Int64(0)){sum,item in
            sum+(((try? FileManager.default.attributesOfItem(atPath:item.path)[.size]) as? NSNumber)?.int64Value ?? 0)
        }
    }
    static func list()->[RecentIndex] {
        [true,false].compactMap{mac->RecentIndex? in
            guard let data=try? Data(contentsOf:manifest(mac)),let s=try? JSONDecoder().decode(Self.self,from:data),
                  mac==(s.root==dataRoot),s.root.hasPrefix("/"),s.diskBytes>0 else{return nil}
            return s
        }.sorted{$0.time>$1.time}
    }
    static func save(_ storage:Storage,at date:Date,report:RefreshSummary?=nil)throws{
        guard storage.nodes[0].issue==0,storage.nodes[0].dir,!storage.nodes[0].cloud else{throw CocoaError(.fileReadNoPermission)}
        let fm=FileManager.default
        try fm.createDirectory(at:folder,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        var st=stat()
        guard lstat(folder.path,&st)==0,(st.st_mode&S_IFMT)==S_IFDIR,st.st_uid==getuid(),st.st_mode&0o077==0 else{throw CocoaError(.fileWriteNoPermission)}
        let free=Drive(folder.path,"cache").free
        guard free>max(600_000_000,Int64(storage.count)*100+300_000_000) else{throw CocoaError(.fileWriteOutOfSpace)}
        let patchURL=delta(storage.root==dataRoot)
        var record=Self(root:storage.root,time:date,total:storage.nodes[0].bytes,count:storage.count,gaps:storage.issues,tracking:storage.tracked,report:report)
        let usePatch=st_save_patch(storage.raw,record.url.path,patchURL.path,storage.root,Int64(date.timeIntervalSince1970))
        record.patch=usePatch
        if !usePatch {
            guard storage.writeSnapshot(record.url,at:date) else{throw CocoaError(.fileWriteUnknown)}
        }
        try JSONEncoder().encode(record).write(to:manifest(storage.root==dataRoot),options:.atomic)
        if !usePatch && fm.fileExists(atPath:patchURL.path) {try? fm.removeItem(at:patchURL)}
        var dir=folder,values=URLResourceValues()
        values.isExcludedFromBackup=true
        try? dir.setResourceValues(values)
    }
    // A scheduled refresh needs the old tree for reconciliation only.
    // Do not build Swift category tables for a tree about to be replaced.
    func readExclusive(_ control:ScanControl)->OpaquePointer? {
        guard !control.cancelled else{return nil}
        var saved:Int64=0
        let raw = patch == true
            ? st_load_patch(url.path,Self.delta(root==dataRoot).path,root,&saved)
            : st_load(url.path,root,&saved)
        guard let raw else{return nil}
        guard !control.cancelled,Int(st_count(raw))==count,
              st_nodes(raw)[0].bytes==total,st_nodes(raw)[0].issue==0,
              Int64(time.timeIntervalSince1970)==saved else {st_free(raw);return nil}
        return raw
    }
    func read(_ control:ScanControl)->Storage? {
        guard let s=Storage(root,control,cache:url,patch:patch==true ? Self.delta(root==dataRoot):nil),s.count==count,s.nodes[0].bytes==total,
              Int64(time.timeIntervalSince1970)==Int64(s.date.timeIntervalSince1970) else{return nil}
        return s
    }
}
