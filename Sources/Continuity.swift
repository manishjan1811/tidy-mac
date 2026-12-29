import Foundation
import AppKit
import Darwin

func legacyRunning()->Bool {
    NSRunningApplication.runningApplications(withBundleIdentifier:"local.spacetrail.MacStorage").contains{!$0.isTerminated}
}

enum AppMigration {
    static func run()->String? {
        if ProcessInfo.processInfo.environment["TIDY_FIXTURES"]=="1" {return nil}
        let prefs=UserDefaults.standard
        let fm=FileManager.default
        let old=storageBase.deletingLastPathComponent().appendingPathComponent("SpaceTrail")
        let preview=storageBase.deletingLastPathComponent().appendingPathComponent("Tidy")
        guard !prefs.bool(forKey:"imported.v5") else{return nil}
        do {
            try fm.createDirectory(at:storageBase,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
            let oldSettings=prefs.persistentDomain(forName:"local.spacetrail.MacStorage") ?? [:]
            let draft=prefs.persistentDomain(forName:"local.manish.TidyPreview") ?? [:]
            for k in ["hours","warningGB","tempPrefix","alerts","watchProcesses","lastDataTotal","lastWarning"] where prefs.object(forKey:k)==nil{
                if let value=oldSettings[k] ?? draft[k]{prefs.set(value,forKey:k)}
            }
            for k in ["tidy.review","tidy.keep","pins"]{
                var list=prefs.stringArray(forKey:k) ?? []
                for v in ((draft[k] as? [String]) ?? [])+((oldSettings[k] as? [String]) ?? []) where !list.contains(v){list.append(v)}
                prefs.set(list,forKey:k)
            }
            let journal=Journal()
            var byDate=[Date:Sample]()
            for folder in [preview,old,storageBase] {
                let source=Journal(folder:folder)
                for record in try source.load() {byDate[record.date]=record}
                if fm.fileExists(atPath:source.reports.path) && folder != storageBase {
                    try fm.createDirectory(at:journal.reports,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
                    for url in try fm.contentsOfDirectory(at:source.reports,includingPropertiesForKeys:nil) where url.pathExtension=="txt" {
                        let target=journal.reports.appendingPathComponent(url.lastPathComponent)
                        if !fm.fileExists(atPath:target.path){try fm.copyItem(at:url,to:target)}
                    }
                }
            }
            if !byDate.isEmpty {try journal.save(byDate.values.sorted{$0.date<$1.date})}
            for filename in ["links.json","audits.json","process-hits.json","trace-events.json"] {
                let target=storageBase.appendingPathComponent(filename)
                guard !fm.fileExists(atPath:target.path) else{continue}
                for base in [old,preview] {
                    let from=base.appendingPathComponent(filename)
                    if fm.fileExists(atPath:from.path) {
                        let vals=try from.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey])
                        guard vals.isRegularFile==true && vals.isSymbolicLink != true else{continue}
                        try fm.copyItem(at:from,to:target);break
                    }
                }
            }
            prefs.set(true,forKey:"imported.v5")
            return nil
        }catch{return "Import incomplete. Original files retained. "+error.localizedDescription}
    }
}

struct TrashReceipt:Codable,Identifiable {
    var original:String
    var destination:String?
    var bytes:Int64
    var time:Date
    var id:Date {time}
    static var url:URL {storageBase.appendingPathComponent("moves.json")}
    static func load()->[TrashReceipt] {
        guard let data=try? Data(contentsOf:url) else{return []}
        return (try? JSONDecoder().decode([TrashReceipt].self,from:data)) ?? []
    }
    static func save(_ rows:[TrashReceipt])throws{
        try FileManager.default.createDirectory(at:storageBase,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        try JSONEncoder().encode(rows).write(to:url,options:.atomic)
    }
}

extension StateModel {
    func inspectSaved(_ p:String){
        guard let s=storage else{message="Scan the containing folder to inspect this saved path.";return}
        var st=stat()
        guard lstat(p,&st)==0,st.st_dev==s.device else{message="This saved path is unavailable or outside this scan.";return}
        let inode=st.st_ino
        DispatchQueue.global(qos:.userInitiated).async{
            let i=s.nodes.indices.first{ s.nodes[$0].ino==inode && canonical(s.path($0))==canonical(p)}
            DispatchQueue.main.async{
                guard self.storage===s else{return}
                if let i {self.selected=i}else{self.message="Path missing from the current scan. Rescan its parent."}
            }
        }
    }
    func growth(_ filter:String){
        group=filter;growthSearch="";growthLimit=50;expandedPath=nil;growthSort="Net growth";go(.growth)
    }
    var scanNote:String {
        guard let s=storage else{return "Choose a drive or folder"}
        return disk.name+"   ·   "+countText(s.count)+" entries   ·   "+size(s.nodes[0].bytes)+" on disk   ·   "+countText(s.issues)+" read errors"
    }
}
