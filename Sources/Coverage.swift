import Foundation
import Darwin

// A node has exactly one presentation category. Its raw errno and ST_PART
// remain untouched for diagnostics, index reconciliation and cleanup guards.
enum CoverageKind:Int,CaseIterable,Hashable,Identifiable {
    case scanned, system, restricted, access, cloud, virtual, volume, changed, failure, partial, link
    var id:Int {rawValue}
    var title:String {
        switch self {
        case .scanned:return "Scanned"
        case .system:return "System protected"
        case .restricted:return "Restricted"
        case .access:return "Check permissions"
        case .cloud:return "Online only"
        case .virtual:return "Virtual location"
        case .volume:return "Separate volume"
        case .changed:return "Changed during scan"
        case .failure:return "Scan issue"
        case .partial:return "Partial coverage"
        case .link:return "Symbolic link"
        }
    }
    var reason:String {
        switch self {
        case .scanned:return "Tidy read the available metadata for this entry."
        case .system:return "A system or service account owns this location. Its file permissions limit access. Leave it in place."
        case .restricted:return "macOS or the owner restricted access. Full Disk Access may still leave this location unreadable."
        case .access:return "Access was denied in a user location. Check the file’s Sharing & Permissions in Finder and Tidy’s access settings. A new full scan can reflect a grant."
        case .cloud:return "Content is online only. Local storage totals exclude unavailable content. Tidy did not request a download."
        case .virtual:return "macOS manages this virtual mount. Tidy skips it to avoid activating a service or counting another file system."
        case .volume:return "This path crosses a volume boundary. Select that volume separately to inspect its contents."
        case .changed:return "The path disappeared or its identity changed during enumeration. Refresh when the owning app is idle."
        case .failure:return "The scanner could not finish reading this entry. Check the technical details and retry the scan."
        case .partial:return "Some descendants were skipped. The displayed size is a measured subtotal."
        case .link:return "Tidy recorded the link without following its destination or counting the target twice."
        }
    }
    static func classify(code:Int32,virtual:Bool,mount:Bool,cloud:Bool,link:Bool,partial:Bool,
                         systemEvidence:Bool,userScope:Bool)->Self {
        if virtual {return .virtual}
        if code != 0 {
            switch code {
            case EACCES:
                if systemEvidence {return .system}
                return userScope ? .access:.restricted
            case EPERM:return userScope ? .access:.restricted
            case ESTALE,ENOENT,ENOTDIR:return .changed
            default:return .failure
            }
        }
        if mount {return .volume}
        if cloud {return .cloud}
        if link {return .link}
        return partial ? .partial:.scanned
    }
}

struct CoverageCounts {
    private var values=Array(repeating:0,count:CoverageKind.allCases.count)
    subscript(_ kind:CoverageKind)->Int {values[kind.rawValue]}
    private(set) var cloudParents=0
    mutating func add(_ kind:CoverageKind,cloudOnly:Bool=false){
        values[kind.rawValue]+=1
        if kind == .partial && cloudOnly {cloudParents+=1}
    }
    var total:Int {values.reduce(0,+)}
    var attention:Int {self[.changed]+self[.failure]+self[.access]}
    var direct:Int {attention+self[.system]+self[.restricted]+self[.virtual]+self[.volume]}
    var skipped:Int {direct+self[.cloud]+self[.link]}
    var compact:String {
        if attention>0 {return "\(attention.formatted()) to review"}
        if direct>0 {return "\(direct.formatted()) restricted or separate"}
        return "Scan coverage"
    }
    var breakdown:String {
        let reasons=CoverageKind.allCases.filter{$0 != .scanned && $0 != .partial && self[$0]>0}
        return reasons.map{"\(self[$0].formatted()) "+$0.title.lowercased()}.joined(separator:" · ")
    }
}

extension Storage {
    // A system-looking filename is insufficient. Confirm a service location,
    // object identity, owner and restrictive directory mode without opening it.
    private func systemEvidence(_ p:String,_ n:STNode)->Bool {
        guard n.issue==EACCES,n.ino != 0,n.uid<500,n.uid != getuid(),n.dir,
              ["/System/","/Library/","/private/var/","/private/etc/","/usr/","/.Spotlight-V100","/.fseventsd","/.DocumentRevisions-V100"].contains(where:{p==$0 || p.hasPrefix($0.hasSuffix("/") ? $0:$0+"/")}) else{return false}
        var info=stat()
        guard lstat(p,&info)==0,info.st_ino==n.ino,info.st_dev==device,info.st_uid==n.uid,
              info.st_mode & S_IFMT == S_IFDIR else{return false}
        let group=groupIDs.contains(info.st_gid)
        let required:mode_t=group ? 0o050:0o005
        return info.st_mode & required != required
    }
    static func memberships()->Set<gid_t>{
        let count=getgroups(0,nil)
        var groups=[gid_t](repeating:0,count:max(0,Int(count)))
        if count>0 && getgroups(count,&groups)<0 {groups.removeAll()}
        return Set(groups+[getegid()])
    }
    func classifyException(_ i:Int)->CoverageKind {
        let n=nodes[i],p=path(i)
        let virtual=(n.mount || n.issue==ESTALE || n.dir) && st_is_virtual(raw,p)
        let userLocation=p==home || p.hasPrefix(home+"/")
        let promptScope=["Desktop","Documents","Downloads","Library/Mail","Library/Messages"].contains{p==home+"/"+$0 || p.hasPrefix(home+"/"+$0+"/")}
        let actionable=userLocation && (promptScope || (n.issue==EACCES && n.ino != 0 && n.uid==getuid()))
        return CoverageKind.classify(code:Int32(n.issue),virtual:virtual,mount:n.mount,cloud:n.cloud,link:n.linked,partial:n.partial,
                                     systemEvidence:systemEvidence(p,n),userScope:actionable)
    }
    @inline(__always) func coverageKind(_ i:Int)->CoverageKind {
        let n=nodes[i]
        if n.issue != 0 || n.mount {return exceptions[i] ?? classifyException(i)}
        if n.cloud {return .cloud}
        if n.linked {return .link}
        return n.partial ? .partial:.scanned
    }
    func coverageWarning(_ i:Int)->String? {
        let k=coverageKind(i)
        if k == .scanned {return nodes[i].hard ? "Hard link · counted once":nil}
        if k == .partial && nodes[i].unreadable==0 {return "Online-only items inside"}
        return k.title
    }
    func measuredSize(_ i:Int)->String {
        let n=nodes[i]
        if n.cloud || n.mount || n.linked || (n.issue != 0 && n.bytes==0) {return "—"}
        return size(n.bytes)
    }
    func itemCount(_ i:Int)->String {
        let n=nodes[i],count=Int(n.end)-i-1
        if n.partial || n.mount || n.cloud || n.issue != 0 {
            return count==0 ? "Not counted":"\(count.formatted()) listed"
        }
        return count==1 ? "1 item":"\(count.formatted()) items"
    }
    func technicalDetail(_ i:Int)->String {
        let n=nodes[i]
        if n.issue != 0 {
            let code=Int32(n.issue)
            let symbol:[Int32:String]=[EACCES:"EACCES",EPERM:"EPERM",ESTALE:"ESTALE",ENOENT:"ENOENT",ENOTDIR:"ENOTDIR",EIO:"EIO",EAGAIN:"EAGAIN",EINTR:"EINTR",ETIMEDOUT:"ETIMEDOUT"]
            return "\(symbol[code] ?? "errno") (\(code)) · "+String(cString:strerror(code))
        }
        switch coverageKind(i) {
        case .volume:return "Different device · ST_MOUNT"
        case .virtual:return "macOS virtual mount table · ST_MOUNT"
        case .cloud:return "SF_DATALESS"
        case .link:return "ST_LINK"
        case .partial:return "Inherited ST_PART"
        default:return "Metadata indexed"
        }
    }
    func coverageCounts(_ i:Int,includeRoot:Bool=true)->CoverageCounts {
        if i==0 && includeRoot {return coverage}
        var stats=CoverageCounts()
        let start=includeRoot ? i:i+1
        for j in start..<Int(nodes[i].end){
            if j%32768==0 && Task.isCancelled {return CoverageCounts()}
            stats.add(coverageKind(j),cloudOnly:nodes[j].unreadable==0)
        }
        return stats
    }
}
