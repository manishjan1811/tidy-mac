import Foundation
import Darwin

struct PIDHit:Codable,Hashable {
    var pid:Int
    var process:String
    var evidence:String
    var chain:String
    var executable:String
    var time:Date
}

struct LiveSample {
    var hits=[String:[PIDHit]]()
    var valid=false
    var note=""
    struct ProcessInfo {
        var parent=0,name="",exe=""
    }
    static func decode(_ data:Data,_ folders:[WorkspaceFolder],at:Date=Date())->Self {
        let byName=Dictionary(uniqueKeysWithValues:folders.map{($0.name,$0.id)})
        var procs=[Int:ProcessInfo](),matches=[String:[Int:Set<String>]]()
        var pid=0,cwd=false,txt=false,writable=false
        // lsof -F0 terminates each field with NUL and inserts a newline between sets.
        // Walk the NUL fields in place. A single lsof sample can contain
        // hundreds of thousands of fields, mostly unrelated file descriptors.
        data.withUnsafeBytes { raw in
            let bytes=raw.bindMemory(to:UInt8.self)
            var pos=0
            while pos<bytes.count {
                let start=pos
                while pos<bytes.count && bytes[pos] != 0 {pos+=1}
                var slice=bytes[start..<pos]
                pos+=1
                if slice.first==10 {slice=slice.dropFirst()}
                guard let code=slice.first else{continue}
                let payload=slice.dropFirst()
                switch code {
                case 112:pid=Int(String(decoding:payload,as:UTF8.self)) ?? 0
                    procs[pid]=ProcessInfo()
                case 82:procs[pid]?.parent=Int(String(decoding:payload,as:UTF8.self)) ?? 0
                case 99:procs[pid]?.name=String(decoding:payload,as:UTF8.self)
                case 102:cwd=payload.elementsEqual("cwd".utf8);txt=payload.elementsEqual("txt".utf8);writable=false
                case 97:writable=payload.count==1 && (payload.first==117 || payload.first==119)
                case 110:
                    if txt && procs[pid]?.exe.isEmpty==true {procs[pid]?.exe=String(decoding:payload,as:UTF8.self)}
                    if !payload.starts(with:"/private/tmp/".utf8) && !payload.starts(with:"/tmp/".utf8){continue}
                    let path=String(decoding:payload,as:UTF8.self)
                    guard let parts=WorkspaceFolder.parts(path),let key=byName[parts.name] else{continue}
                    let role=cwd ? "Working directory":txt ? "Mapped file":writable ? "Writable handle":"Open file"
                    matches[key,default:[:]][pid,default:[]].insert(role)
                default:break
                }
            }
        }
        var result=Self()
        result.valid=procs.count>0
        for (key,owners) in matches {
            for (id,roles) in owners {
                guard let first=procs[id],id>0,id != Int(getpid()) else{continue}
                var chain=[String](),p=id
                for _ in 0..<10 {
                    guard p>1,let proc=procs[p] else{break}
                    chain.append(proc.name+" (\(p))")
                    p=proc.parent
                }
                result.hits[key,default:[]].append(PIDHit(pid:id,process:first.name,evidence:roles.sorted().joined(separator:" + "),chain:chain.joined(separator:" ← "),executable:first.exe,time:at))
            }
            result.hits[key]?.sort{a,b in
                if a.chain.contains("codex") != b.chain.contains("codex"){return a.chain.contains("codex")}
                return a.pid<b.pid
            }
        }
        return result
    }
    static func capture(_ folders:[WorkspaceFolder])->Self {
        let p=Process(),out=Pipe()
        p.executableURL=URL(fileURLWithPath:"/usr/sbin/lsof")
        p.arguments=["-nP","-w","-u",String(getuid()),"-F0pcRfan"]
        p.standardOutput=out;p.standardError=FileHandle.nullDevice
        do {
            try p.run()
            DispatchQueue.global().asyncAfter(deadline:.now()+18){if p.isRunning {p.terminate()}}
            let raw=out.fileHandleForReading.readDataToEndOfFile()
            p.waitUntilExit()
            var sample=decode(raw,folders)
            if p.terminationStatus != 0 || !sample.valid {sample.valid=false;sample.note="Process listing incomplete. Keep folders until you can refresh."}
            return sample
        }catch{return Self(note:error.localizedDescription)}
    }
}

struct LinkEvidence:Codable,Hashable {
    let workspace:String
    let session:String
    let time:Date
    let strength:Int
    var title:String {strength==3 ? "Creation command near birth":strength==2 ? "Copy or setup near birth":"Command near birth"}
}

struct SessionLinks {
    var links=[String:LinkEvidence]()
    var failed=0,read=0
    static func extract(_ row:Data,folder:WorkspaceFolder,workspace:String,session:String)->LinkEvidence? {
        guard let object=try? JSONSerialization.jsonObject(with:row) as? [String:Any],
              object["type"] as? String=="response_item",let p=object["payload"] as? [String:Any],
              ["custom_tool_call","function_call"].contains(p["type"] as? String ?? ""),
              ["exec","exec_command","shell","shell_command"].contains(p["name"] as? String ?? ""),
              let text=(p["input"] ?? p["arguments"]) as? String,let stamp=object["timestamp"] as? String else{return nil}
        let fmt=ISO8601DateFormatter();fmt.formatOptions=[.withInternetDateTime,.withFractionalSeconds]
        guard let time=fmt.date(from:stamp) ?? ISO8601DateFormatter().date(from:stamp),
              abs(time.timeIntervalSince1970-folder.birth)<=180 else{return nil}
        let key=NSRegularExpression.escapedPattern(for:folder.name)
        let target="(?:(?:/private)?/tmp/|\\.\\./)"+key+"(?![a-zA-Z0-9._-])"
        guard text.range(of:target,options:.regularExpression) != nil else{return nil}
        let make=text.range(of:"\\bmkdir\\b[^;\\n|&]{0,220}"+target,options:.regularExpression) != nil
        let copy=text.range(of:"\\b(cp|rsync|ditto|mktemp)\\b[^;\\n|&]{0,280}"+target,options:.regularExpression) != nil
        return LinkEvidence(workspace:workspace,session:session,time:time,strength:make ? 3:copy ? 2:1)
    }
    mutating func search(_ folders:[WorkspaceFolder],prefix:String,base:URL,only:Set<String>?=nil,stop:()->Bool={false}) {
        guard safePrefix(prefix),let earliest=folders.map(\.birth).min(),
              let enumerator=FileManager.default.enumerator(at:base,includingPropertiesForKeys:[.contentModificationDateKey,.isRegularFileKey],options:[.skipsHiddenFiles]) else{return}
        var sources=[(String,Double)]()
        for case let url as URL in enumerator where url.pathExtension=="jsonl" && url.lastPathComponent.hasPrefix("rollout-") {
            if let only,!only.contains(where:{url.lastPathComponent.hasSuffix($0+".jsonl")}) {continue}
            var st=stat()
            guard lstat(url.path,&st)==0,st.st_uid==getuid(),(st.st_mode & S_IFMT)==S_IFREG,st.st_flags & UInt32(SF_DATALESS)==0 else{continue}
            if Double(st.st_mtimespec.tv_sec)>earliest-180 {sources.append((url.path,Double(st.st_mtimespec.tv_sec)))}
        }
        for (path,_) in sources.sorted(by:{$0.1>$1.1}) {
            if stop() || folders.allSatisfy({links[$0.id]?.strength==3}) {break}
            let fd=Darwin.open(path,O_RDONLY|O_CLOEXEC|O_NOFOLLOW_ANY|O_NONBLOCK)
            if fd<0 {failed+=1;continue}
            guard let handle=fdopen(fd,"r") else{Darwin.close(fd);failed+=1;continue}
            defer{fclose(handle)}
            var line:UnsafeMutablePointer<CChar>?,length=0
            defer{free(line)}
            let first=getline(&line,&length,handle)
            guard first>0,first<4_000_000,let bytes=line,
                  let meta=try? JSONSerialization.jsonObject(with:Data(bytes:bytes,count:first)) as? [String:Any],
                  meta["type"] as? String=="session_meta",let p=meta["payload"] as? [String:Any],
                  let project=p["cwd"] as? String,project.hasPrefix("/"),let id=p["id"] as? String else{failed+=1;continue}
            read+=1
            while !stop() {
                let n=getline(&line,&length,handle)
                if n<0 {break}
                guard n<2_000_000,let raw=line,strstr(raw,prefix) != nil,strstr(raw,"tool_call") != nil || strstr(raw,"function_call") != nil else{continue}
                for folder in folders where strstr(raw,folder.name) != nil {
                    if let link=Self.extract(Data(bytes:raw,count:n),folder:folder,workspace:project,session:id) {
                        if let old=links[folder.id] {
                            if link.strength<old.strength || (old.strength==link.strength && abs(old.time.timeIntervalSince1970-folder.birth)<=abs(link.time.timeIntervalSince1970-folder.birth)){continue}
                        }
                        links[folder.id]=link
                    }
                }
            }
            if ferror(handle) != 0 {failed+=1}
        }
    }
}

struct BuildAudit:Codable {
    var total:Int64=0,dependencies:Int64=0,next:Int64=0,cache:Int64=0,modified:Int64=0
    var manifest=false,lockfile=false,partial=false,hasData=false
    var recorded=Date()
    var rebuildable:Int64 {cache+(manifest && lockfile ? dependencies:0)}
    static func inspect(_ f:WorkspaceFolder,_ c:ScanControl)->Self? {
        guard WorkspaceFolder.read(f.name)==f,let s=Storage(f.path,c),s.nodes[0].ino==f.inode else{return nil}
        var result=Self()
        result.total=s.nodes[0].bytes;result.partial=s.nodes[0].partial
        for i in s.nodes.indices {
            let node=s.nodes[i]
            result.modified=max(result.modified,node.modified)
            if i==0 {continue}
            let parent=Int(node.parent)
            if parent==0 {
                let name=s.name(i)
                if node.dir && name=="node_modules" {result.dependencies=node.bytes}
                if node.dir && name==".next" {result.next=node.bytes}
                if node.file && node.flags==2 && node.bytes>0 {
                    if name=="package.json" {result.manifest=true}
                    if ["package-lock.json","yarn.lock","pnpm-lock.yaml","npm-shrinkwrap.json"].contains(name){result.lockfile=true}
                }
                if ["qa","src","out","output","worker","public","editorial","review"].contains(name){result.hasData=true}
            }else if node.dir && s.nodes[parent].parent==0 && s.name(parent)==".next" && s.name(i)=="cache" {result.cache=node.bytes}
        }
        return WorkspaceFolder.read(f.name)==f ? result:nil
    }
    func eligible(now:Date,active:Bool,recent:Bool,valid:Bool)->Bool {
        valid && !active && !recent && !partial && modified>0 && now.timeIntervalSince1970-Double(modified)>86400 && rebuildable>0
    }
}
