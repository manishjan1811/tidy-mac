import Foundation
import Darwin

// One bounded, on-demand check for both files and directories. Only the matching process name is returned.
// Never run per list row or store a list of unrelated open paths.
enum FolderUse {
    static let unknown="Couldn’t verify open files. Close the owner and retry before moving this item."
    static func issues(_ roots:[String])->[String:String] {
        guard !roots.isEmpty else{return [:]}
        let p=Process(),pipe=Pipe()
        p.executableURL=URL(fileURLWithPath:"/usr/sbin/lsof")
        p.arguments=["-nP","-w","-u",String(getuid()),"-F0pcn"]
        p.standardOutput=pipe;p.standardError=FileHandle.nullDevice
        let timeout=DispatchWorkItem { [weak p] in if let p,p.isRunning {p.terminate()} }
        defer {timeout.cancel()}
        do{
            try p.run()
            DispatchQueue.global().asyncAfter(deadline:.now()+12,execute:timeout)
            let data=pipe.fileHandleForReading.readDataToEndOfFile()
            p.waitUntilExit()
            if p.terminationStatus==0,let result=decode(data,roots){return result}
        }catch{}
        return Dictionary(uniqueKeysWithValues:Set(roots).map{($0,unknown)})
    }
    static func decode(_ data:Data,_ roots:[String])->[String:String]? {
        var owner="",process=false,found=false,result=[String:String]()
        func normalized(_ name:String)->String {
            var path=normalPath(name)
            if path.hasPrefix("/tmp/") || path.hasPrefix("/var/") {path="/private"+path}
            return path.precomposedStringWithCanonicalMapping.lowercased()
        }
        var lookup=[String:[String]]()
        for root in roots {lookup[normalized(root),default:[]].append(root)}
        data.withUnsafeBytes { raw in
            let bytes=raw.bindMemory(to:UInt8.self)
            var pos=0
            while pos<bytes.count {
                let start=pos
                while pos<bytes.count && bytes[pos] != 0 {pos+=1}
                var field=bytes[start..<pos];pos+=1
                if field.first==10 {field=field.dropFirst()}
                guard let code=field.first else{continue}
                let value=field.dropFirst()
                if code==112 {process=true;owner="another process"}
                if code==99 {owner=String(decoding:value,as:UTF8.self)}
                if code != 110 || !process || value.first != 47 {continue}
                found=true
                let path=normalized(String(decoding:value,as:UTF8.self))
                if lookup.count<=8 {
                    for (root,matches) in lookup where path==root || path.hasPrefix(root+"/") {
                        for match in matches {result[match]="In use by "+owner+". Close it, refresh and retry."}
                    }
                    continue
                }
                var prefix=path[...]
                while !prefix.isEmpty {
                    if let matches=lookup[String(prefix)] {
                        for root in matches {result[root]="In use by "+owner+". Close it, refresh and retry."}
                    }
                    guard let slash=prefix.lastIndex(of:"/") else{break}
                    prefix=prefix[..<slash]
                }
            }
        }
        return found ? result:nil
    }
}

// A batch is serialized. Reuse a recent check across small files only.
// Folders always receive a fresh, post-validation snapshot.
final class MoveActivity {
    private var checked:TimeInterval = -10
    private var busy=[String:String]()
    func check(_ path:String,all:@autoclosure ()->[String],force:Bool)->String? {
        if force || ProcessInfo.processInfo.systemUptime-checked>0.75 {
            busy=FolderUse.issues(all())
            checked=ProcessInfo.processInfo.systemUptime
        }
        return busy[path]
    }
}
