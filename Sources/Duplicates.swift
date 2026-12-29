import Foundation
import Darwin
import CryptoKit

// A match belongs to these file versions only. The index stores whole seconds,
// so also retain the live change and modification timestamps at full precision.
struct CopyStamp:Equatable {
    let modified,modifiedNS,changed,changedNS:Int
    init(_ file:FileHandle)throws {
        var st=stat()
        guard fstat(file.fileDescriptor,&st)==0,st.st_nlink==1 else{throw CocoaError(.fileReadUnknown)}
        modified=st.st_mtimespec.tv_sec
        modifiedNS=st.st_mtimespec.tv_nsec
        changed=st.st_ctimespec.tv_sec
        changedNS=st.st_ctimespec.tv_nsec
    }
}

struct Copies:Identifiable {
    let ids:[Int]
    let length:Int64
    var id:Int {ids[0]}
}
struct DuplicateCheck {
    var results=[Copies]()
    var stamps=[Int:CopyStamp]()
    var skipped=0,checked=0
    static func allowed(_ s:Storage,_ i:Int)->Bool {
        let n=s.nodes[i]
        guard n.file,n.flags==2,n.uid==getuid(),n.issue==0,n.bytes>0,n.logical>0 else{return false}
        guard !s.cloudSpans.contains(where:{$0.contains(i)}) else{return false}
        let p=s.path(i)
        if s.root==dataRoot || s.root==home {
            guard ["Movies","Downloads","Pictures","Documents","Desktop","Music"].contains(where:{p.hasPrefix(home+"/"+$0+"/")}) else{return false}
        }
        let parts=p.lowercased().split(separator:"/")
        let restricted:Set<Substring>=["library","node_modules","contents","backups.backupdb","system","cloudstorage","sessions","archived_sessions","keychains","attachments","mobile documents"]
        guard !parts.contains(where:{item in
            item.hasPrefix(".") || restricted.contains(item) || [".photoslibrary",".app",".fcpbundle",".bundle",".imovielibrary",".framework",".logicx",".sparsebundle",".plugin",".package"].contains{item.hasSuffix($0)}
        }) else{return false}
        return true
    }
    static func handle(_ s:Storage,_ i:Int)throws->FileHandle {
        guard allowed(s,i) else{throw CocoaError(.fileReadNoPermission)}
        let n=s.nodes[i],path=s.path(i)
        var st=stat()
        func valid()->Bool {
            st.st_dev==s.device && st.st_ino==n.ino && st.st_uid==getuid() && (st.st_mode & S_IFMT)==S_IFREG &&
            st.st_nlink==1 && st.st_size==n.logical && st.st_flags & UInt32(SF_DATALESS)==0 && st.st_mtimespec.tv_sec==n.modified
        }
        guard lstat(path,&st)==0,valid(),!FileManager.default.isUbiquitousItem(at:URL(fileURLWithPath:path)) else{throw CocoaError(.fileReadUnknown)}
        // Darwin's /var and /tmp are aliases. Resolve just these system prefixes,
        // retaining O_NOFOLLOW_ANY on the entire physical path.
        let physical=(path.hasPrefix("/var/") || path.hasPrefix("/tmp/")) ? "/private"+path:path
        let fd=Darwin.open(physical,O_RDONLY|O_NOFOLLOW_ANY|O_NONBLOCK|O_CLOEXEC)
        guard fd>=0 else{throw CocoaError(.fileReadNoPermission)}
        guard fstat(fd,&st)==0,valid() else{Darwin.close(fd);throw CocoaError(.fileReadUnknown)}
        return FileHandle(fileDescriptor:fd,closeOnDealloc:true)
    }
    static func stamp(_ s:Storage,_ i:Int)throws->CopyStamp {
        let file=try handle(s,i)
        defer{try? file.close()}
        return try CopyStamp(file)
    }
    static func equal(_ s:Storage,_ x:Int,_ y:Int,_ control:ScanControl,expected:[Int:CopyStamp]?=nil)throws->Bool {
        guard x != y,s.nodes[x].ino != s.nodes[y].ino else{return false}
        let a=try handle(s,x),b=try handle(s,y)
        defer{try? a.close();try? b.close()}
        let first=try CopyStamp(a),second=try CopyStamp(b)
        if let expected,expected[x] != first || expected[y] != second{return false}
        var count:Int64=0
        while !control.cancelled {
            let u=try a.read(upToCount:1<<20) ?? Data(),v=try b.read(upToCount:1<<20) ?? Data()
            if u != v {return false}
            if u.isEmpty {
                guard count==s.nodes[x].logical,count==s.nodes[y].logical,
                      try CopyStamp(a)==first,try CopyStamp(b)==second,
                      try stamp(s,x)==first,try stamp(s,y)==second else{return false}
                return true
            }
            count+=Int64(u.count)
        }
        return false
    }
    init(){}
    init(_ s:Storage,minimum:Int64,filter:String,control:ScanControl){
        var buckets=[Int64:[Int]]()
        for i in s.nodes.indices {
            if i%32768==0 && control.cancelled{return}
            let n=s.nodes[i]
            guard n.file,n.logical>=minimum,Self.allowed(s,i) else{continue}
            let ext=String(s.name(i).lowercased().split(separator:".").last ?? "")
            if filter=="Videos" && !videoTypes.contains(ext) {continue}
            if filter=="Photos" && !photoTypes.contains(ext) {continue}
            buckets[n.logical,default:[]].append(i)
        }
        let candidates=buckets.filter{$0.value.count>1}
        let count=candidates.values.reduce(0){$0+$1.count}
        for (length,ids) in candidates.sorted(by:{$0.key>$1.key}) {
            var hashes=[Data:[Int]](),versions=[Int:CopyStamp]()
            for i in ids {
                if control.cancelled{return}
                checked+=1
                if checked%10==1 {control.report?(checked,"\(count) candidates • "+s.name(i))}
                do{
                    let f=try Self.handle(s,i)
                    defer{try? f.close()}
                    let before=try CopyStamp(f)
                    var digest=SHA256(),read:Int64=0
                    while let data=try f.read(upToCount:1<<20),!data.isEmpty {
                        if control.cancelled{return}
                        digest.update(data:data);read+=Int64(data.count)
                    }
                    if read==length,try CopyStamp(f)==before {versions[i]=before;hashes[Data(digest.finalize()),default:[]].append(i)} else{skipped+=1}
                }catch{skipped+=1}
            }
            for ids in hashes.values where ids.count>1 {
                let ordered=ids.sorted{
                    let a=s.nodes[$0].modified,b=s.nodes[$1].modified
                    return a==b ? s.path($0)<s.path($1):a<b
                }
                var confirmed=[ordered[0]]
                for id in ordered.dropFirst(){
                    if control.cancelled{return}
                    if (try? Self.equal(s,ordered[0],id,control,expected:versions))==true {confirmed.append(id)}
                    else{skipped+=1}
                }
                if confirmed.count>1 {
                    for id in confirmed {stamps[id]=versions[id]}
                    results.append(Copies(ids:confirmed,length:length))
                }
            }
        }
    }
}
