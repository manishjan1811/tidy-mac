import Foundation
import Darwin

let dataRoot = "/System/Volumes/Data"
let home = FileManager.default.homeDirectoryForCurrentUser.path
let userTemp = FileManager.default.temporaryDirectory.resolvingSymlinksInPath().path
let month: Int64 = 30 * 86400
func size(_ bytes: Int64) -> String {
    if bytes == 0 { return "0 B" }
    let units = ["B","KB","MB","GB","TB","PB"]
    var v = Double(bytes), i = 0
    while v >= 1000 && i < 5 { v /= 1000; i += 1 }
    return String(format: i == 0 ? "%.0f %@" : v >= 100 ? "%.1f %@" : "%.2f %@", v, units[i])
}
func normalPath(_ p: String) -> String {
    if p.hasPrefix(dataRoot + "/") {
        let sub = String(p.dropFirst(dataRoot.count))
        if ["/Users","/Applications","/private","/opt","/Library","/usr/local"].contains(where:{ sub == $0 || sub.hasPrefix($0+"/") }) { return sub }
    }
    return p
}
struct Drive: Identifiable {
    let path: String
    let name: String
    let total, free: Int64
    var id: String { path }
    var used: Int64 { max(0,total-free) }
    var ratio: Double { total > 0 ? Double(used)/Double(total) : 0 }
    init(_ path: String, _ name: String) {
        self.path=path; self.name=name
        let a = try? FileManager.default.attributesOfFileSystem(forPath: path)
        total = (a?[.systemSize] as? NSNumber)?.int64Value ?? 0
        free = (a?[.systemFreeSize] as? NSNumber)?.int64Value ?? 0
    }
    static func all() -> [Drive] {
        var items = [Drive(dataRoot, "Mac • Data")]
        let fm = FileManager.default
        for u in fm.mountedVolumeURLs(includingResourceValuesForKeys:[.volumeNameKey],options:[.skipHiddenVolumes]) ?? [] where u.path.hasPrefix("/Volumes/") && u.resolvingSymlinksInPath().path != "/" {
            items.append(Drive(u.path, u.lastPathComponent))
        }
        return items
    }
}
struct Totals {
    var bytes: Int64 = 0
    var count = 0
    mutating func add(_ n: STNode) { bytes += n.bytes; count += 1 }
}
let groups = ["All","Caches","Temporary files","Logs","Build data","Dependencies","Codex","AI tools","Trash","Applications","App data & backups","Developer tools","Library & system","Media","Archives & installers","Other files"]
let icons = ["internaldrive","square.stack.3d.up","clock","doc.text","hammer","shippingbox","terminal","sparkles","trash","app.dashed","archivebox","wrench.and.screwdriver","gearshape","play.rectangle","doc.zipper","doc"]
extension STNode {
    var dir: Bool { flags & 1 != 0 }
    var file: Bool { flags & 2 != 0 }
    var linked: Bool { flags & 4 != 0 }
    var cloud: Bool { flags & 8 != 0 }
    var hard: Bool { flags & 16 != 0 }
    var partial: Bool { flags & 32 != 0 }
    var mount: Bool { flags & 64 != 0 }
    var category: String { groups[Int(kind)] }
    var warning: String? {
        if issue != 0 {return String(cString:strerror(Int32(issue)))}
        if mount {return "Separate volume"}
        if cloud {return "Cloud placeholder"}
        if linked {return "Link • not followed"}
        if hard {return "Hard link • allocated once"}
        if partial {return "Partial · see coverage"}
        if !file && !dir {return "Special file"}
        return nil
    }
}
enum Page: String, CaseIterable {
    case recent="Saved scans"
    case home="Mac overview", clean="Cleanup", safety="File protection", changes="Storage growth", apps="Applications", media="Your files", lens="Disk overview", cloud="Cloud files"
    case hidden="Hidden items", tools="All tools", activity="Activity", guarded="Protection", review="Review list"
    case installed="Application bundles", containers="App data", shared="Shared containers", cloudRoots="Synced folders", localFiles="Local cloud copies", online="Online-only items", sync="Sync activity"
    case processes="Processes", networkSpeed="Network speed", memory="RAM usage"
    case growth="Growth", monitor="Monitoring", map="Storage map", copies="Duplicates", renders="Editing files", remnants="App leftovers", snapshots="Snapshots"
    case dashboard="Overview", folder="Explorer", users="Users", types="Categories", big="Largest files", ideas="Cleanup ideas", ai="Codex & AI", temp="Cache & temp", dev="Developer", bin="Trash", gaps="Scan coverage"
    var icon: String {
        switch self {
        case .recent:return "clock.arrow.circlepath"
        case .hidden:return "eye.slash"
        case .installed,.apps:return "app.fill"
        case .containers,.shared:return "archivebox.fill"
        case .cloud,.cloudRoots,.localFiles,.online,.sync:return "icloud.fill"
        case .home:return "desktopcomputer"
        case .clean:return "sparkles"
        case .safety,.guarded:return "checkmark.shield.fill"
        case .changes:return "chart.line.uptrend.xyaxis"
        case .media:return "folder.fill"
        case .lens:return "chart.pie.fill"
        case .tools:return "square.grid.2x2.fill"
        case .review:return "tray.full.fill"
        case .activity:return "clock.fill"
        case .processes:return "cpu"
        case .growth:return "chart.line.uptrend.xyaxis"
        case .monitor:return "waveform.path.ecg"
        case .memory:return "memorychip"
        case .networkSpeed:return "wifi"
        case .map:return "square.grid.3x3.fill"
        case .copies:return "doc.on.doc"
        case .renders:return "film"
        case .remnants:return "puzzlepiece.extension"
        case .snapshots:return "clock.arrow.2.circlepath"
        case .dashboard:return "square.grid.2x2"
        case .folder:return "folder"
        case .users:return "person.2"
        case .types:return "chart.pie"
        case .big:return "arrow.up.arrow.down"
        case .ideas:return "lightbulb"
        case .ai:return "terminal"
        case .temp:return "clock.arrow.circlepath"
        case .dev:return "hammer"
        case .bin:return "trash"
        case .gaps:return "shield.lefthalf.filled"
        }
    }
}
enum SortOrder:String,CaseIterable {case disk="Size on disk", logical="File size", old="Oldest modified", recent="Newest modified", name="Name"}
struct Request: Hashable {
    var page: Page
    var folder=0
    var kind: Int?=nil
    var owner: UInt32?=nil
    var search=""
    var sort=SortOrder.disk
    var minimum:Int64=0
    var placeholders=false
    var coverageFilter:CoverageKind?=nil
    var coverageSorted=false
    var summary=false
    var fileGroup="All"
    var ageDays=0
    var reverse=false
}
struct ScanMetrics {
    let files,apps,issues:Int
    let caches:Int64
    init(_ s:Storage) {
        files=s.files;apps=s.apps.count;issues=s.coverage.attention
        caches=s.categories[1].bytes+s.categories[2].bytes+s.categories[3].bytes
    }
}
final class ScanControl: @unchecked Sendable {
    private let lock=NSCondition()
    private var stopped=false
    private var paused=false
    // Only scan workers wait. Main-thread cancellation and result delivery never block.
    func pause(_ on:Bool) {
        lock.lock();paused=on
        if !on {lock.broadcast()}
        lock.unlock()
    }
    func checkpoint()->Bool {
        lock.lock();defer{lock.unlock()}
        while paused && !stopped {lock.wait()}
        return !stopped
    }
    var progress:((Bool,Int,Int)->Void)?
    var counted:((ScanMetrics)->Void)?
    var report: ((Int,String)->Void)?
    func stop() { lock.lock(); stopped=true; lock.broadcast(); lock.unlock() }
    var cancelled: Bool { lock.lock(); defer {lock.unlock()}; return stopped }
}
final class Storage: @unchecked Sendable {
    let raw:OpaquePointer
    let nodes:UnsafeBufferPointer<STNode>
    let root:String
    let date:Date
    let restored:Bool
    let device:dev_t
    var categories = [Totals](repeating:Totals(),count:groups.count)
    var owners = [UInt32:Totals]()
    var coverage=CoverageCounts()
    var exceptions=[Int:CoverageKind]()
    let groupIDs=Storage.memberships()
    var issues=0, clouds=0, mounts=0, links=0, files=0
    var homes=[Int](), top=[Int](), highlights=[Int]()
    var locations=[Page:[Int]]()
    var localCloud=Totals(),largeCount=0,ideasCount=0
    var cloudSpans=[Range<Int>]()
    var cloudRoots=[Int](),apps=[Int](),containers=[Int](),shared=[Int]()
    var hiddenRoots=[Int]()
    let now=Int64(Date().timeIntervalSince1970)
    var count:Int { nodes.count }
    init?(_ root:String, _ control:ScanControl,cache:URL?=nil,patch:URL?=nil,merged:OpaquePointer?=nil){
        self.root=root
        var st=stat()
        lstat(root,&st); device=st.st_dev
        let ctx=Unmanaged.passUnretained(control).toOpaque()
        var saved:Int64=0
        let data:OpaquePointer?
        if let merged {data=merged}
        else if let cache,let patch {data=st_load_patch(cache.path,patch.path,root,&saved)}
        else if let cache {data=st_load(cache.path,root,&saved)}
        else {data=st_scan(root,{ctx,n,p in
            let c=Unmanaged<ScanControl>.fromOpaque(ctx!).takeUnretainedValue()
            c.report?(Int(n),String(cString:p!))
            return c.checkpoint()
        },ctx)}
        guard let a=data else{return nil}
        restored=cache != nil
        date=restored ? Date(timeIntervalSince1970:Double(saved)):Date()
        raw=a; nodes=UnsafeBufferPointer(start:st_nodes(a),count:Int(st_count(a)))
        if nodes[0].issue != 0 { issues += 1 }
        if nodes[0].cloud { clouds += 1 }
        var userRoot:Int? = normalPath(root)=="/Users" ? 0:nil
        var aiEnd=0, tempEnd=0, devEnd=0, binEnd=0
        var providerEnd=0,appEnd=0
        let startsInCloud = root.contains("/Library/Mobile Documents/") || root.contains("/Library/CloudStorage/")
        for i in nodes.indices {
            if i%32768==0 {
                guard control.checkpoint() else{return nil}
                if cache==nil && i%131072==0 {control.progress?(false,i,nodes.count)}
            }
            let n=nodes[i], k=Int(n.kind)
            if n.issue != 0 || n.mount {
                let kind=classifyException(i)
                exceptions[i]=kind
                coverage.add(kind)
            } else {
                coverage.add(n.cloud ? .cloud:n.linked ? .link:n.partial ? .partial:.scanned,cloudOnly:n.unreadable==0)
            }
            if n.dir && i>=providerEnd && ((i==0 && startsInCloud) || st_matches(raw,UInt32(i),"CloudStorage") || st_matches(raw,UInt32(i),"Mobile Documents")) {
                let p=path(i)
                if (i==0 && startsInCloud) || p.hasSuffix("/Library/Mobile Documents") || p.hasSuffix("/Library/CloudStorage") {
                    providerEnd=Int(n.end);cloudSpans.append(i..<providerEnd)
                    if i>0{cloudRoots.append(i)}
                }
            }
            if n.file && i<providerEnd && !n.cloud && n.bytes>0 {localCloud.add(n)}
            if n.file && n.bytes>=1_000_000 {largeCount+=1}
            if isIdea(n){ideasCount+=1}
            if n.dir && i>=appEnd && k==9 && name(i).lowercased().hasSuffix(".app") {
                if i>0 {apps.append(i)};appEnd=Int(n.end)
            }
            if n.file {
                categories[k].add(n); owners[n.uid,default:Totals()].add(n);files+=1
                if n.bytes>=500_000_000 { highlights.append(i) }
            }
            if i==0 {continue}
            if n.issue != 0 {issues+=1}
            if n.cloud {clouds+=1}
            if n.mount {mounts+=1}
            if n.linked {links+=1}
            let parent=Int(n.parent)
            if parent==0 {
                top.append(i)
                if n.dir && name(i)=="Users" && [dataRoot,"/"].contains(root) {userRoot=i}
            }
            if parent==userRoot && n.dir {homes.append(i)}
            if parent==0 && name(i).hasPrefix("."){hiddenRoots.append(i)}
            if !n.dir {continue}
            if parent==0 && i<providerEnd && cloudSpans.first?.lowerBound==0 {cloudRoots.append(i)}
            if nodes[parent].kind==10 {
                let type=name(parent)
                if type=="Group Containers" {shared.append(i)}
                if type=="Application Support" || type=="Containers" {containers.append(i)}
            }
            if (k==6 || k==7) && i>=aiEnd {locations[.ai,default:[]].append(i);aiEnd=Int(n.end)}
            if (1...3).contains(k) && i>=tempEnd {locations[.temp,default:[]].append(i);tempEnd=Int(n.end)}
            if (k==4 || k==5 || k==11) && i>=devEnd {locations[.dev,default:[]].append(i);devEnd=Int(n.end)}
            if k==8 && i>=binEnd {locations[.bin,default:[]].append(i);binEnd=Int(n.end)}
        }
        top.sort{nodes[$0].bytes>nodes[$1].bytes}
        homes.sort{nodes[$0].bytes>nodes[$1].bytes}
        highlights.sort{nodes[$0].bytes>nodes[$1].bytes}
    }
    deinit { st_free(raw) }
    func name(_ i:Int)->String {String(cString:st_name(raw,UInt32(i)))}
    func path(_ i:Int)->String {
        var j=i, parts=[String]()
        while j>0 {parts.append(name(j)); j=Int(nodes[j].parent)}
        return normalPath((root=="/" ? "":root)+parts.reversed().map{"/"+$0}.joined()).nonempty ?? "/"
    }
    func writeSnapshot(_ url:URL,at time:Date)->Bool {
        st_save(raw,url.path,root,Int64(time.timeIntervalSince1970))
    }
    func isIdea(_ n:STNode)->Bool {
        guard n.file && !n.partial && !n.hard && n.uid==getuid() && n.modified>0 && n.bytes>0 else{return false}
        let age=now-n.modified
        switch n.kind {
        case 1,2,3: return age>=month && n.bytes>=1_000_000
        case 14:return age>=month && n.bytes>=50_000_000
        case 13,15:return age>=3*month && n.bytes>=500_000_000
        default:return false
        }
    }
    func advice(_ i:Int)->String {
        let n=nodes[i]
        if n.issue != 0 || n.mount || n.cloud || n.linked {return coverageKind(i).reason}
        if n.cloud {return "Cloud-only content was skipped. Manage local copies in Finder."}
        if n.linked || n.mount {return "This reference was skipped to avoid counting its destination twice."}
        if n.hard {return "Multiple names point to one file. Removing one may free no space."}
        if path(i).contains("/.npm/_cacache") { return "npm package cache. Review if online reinstall is available. Use npm’s own cache management once installs finish." }
        let p=path(i).lowercased()
        if p.hasSuffix("docker.raw") || p.hasSuffix("docker.qcow2") {return "Docker virtual disk. Removing this can destroy volumes, images and databases. Review usage inside Docker Desktop."}
        if p.contains("/deriveddata/") || p.hasSuffix("/deriveddata"){return "Xcode build products. Quit Xcode and verify source projects before clearing a derived build."}
        if p.contains("/pip/") || p.hasSuffix("/pip"){return "Use pip cache info for the active Python environment. Wheels can be downloaded again if the packages remain available."}
        if p.contains("/coresimulator") || p.contains("/xcode/archives"){return "Use Xcode’s Devices or Organizer. Simulator state, archives and signing records can be unique."}
        if p.contains("/cacheclip/") || editors.contains(name(i).lowercased()) {return "May include unique exports. Review the timeline in the editor. Use its generated media or render cache controls for verified rebuildable content."}
        switch n.kind {
        case 1:return "Often rebuildable. Quit the app first. Check for offline downloads or editing previews."
        case 2:return "May belong to an active job. Check the creator and date. Keep anything in use."
        case 3:return "Older logs can help diagnose problems. Remove only if no longer needed."
        case 4,5:return "Check the project and its lockfile. Prefer the build tool’s own clean command."
        case 6,7:return "Keep sessions, attachments, models and settings. Review cache and temp subfolders separately."
        case 8:return "Already in Trash. Restore anything important in Finder before emptying it. Emptying is permanent."
        case 9,10,11,12:return "May contain app state, backups or system data. Manage it through the owning app."
        case 14:return "Check that the installer or archive can be downloaded again and contains no unique work."
        default:return n.dir ? "Open to inspect the contents. Folder totals include nested files." : "Check the file in Finder. Size and modification date cannot determine whether you still need it."
        }
    }
    func query(_ r:Request, _ control:ScanControl, custom:[Int]?=nil)->[Int] {
        var out=[Int]()
        let k=Int(nodes[0].kind)
        let focus=locations[r.page] ?? []
        let isFocus=[Page.ai,.temp,.dev,.bin].contains(r.page)
        let rootFocus=(r.page == .ai && [6,7].contains(k)) || (r.page == .temp && (1...3).contains(k)) ||
            (r.page == .dev && [4,5,11].contains(k)) || (r.page == .bin && k==8)
        if r.page == .localFiles {
            for span in cloudSpans {
                for i in span where nodes[i].file && !nodes[i].cloud && nodes[i].bytes>0 {out.append(i)}
            }
        } else if r.page == .online {
            for i in nodes.indices where nodes[i].cloud {out.append(i)}
        } else if let custom {out=custom}
        else if isFocus && !rootFocus {
            out=focus
        } else if r.page == .users && r.owner==nil {out=homes}
        else if r.page == .gaps {
            let category:CoverageKind?=r.placeholders ? .cloud:r.coverageFilter
            let first=r.folder==0 ? 0:r.folder+1
            for i in first..<Int(nodes[r.folder].end) {
                if i%32768==0 && control.cancelled {return []}
                if let category {
                    if coverageKind(i)==category {out.append(i)}
                }else if nodes[i].issue != 0 || nodes[i].mount {out.append(i)}
            }
        } else if r.page == .folder && r.search.isEmpty || rootFocus {
            var j=r.folder+1
            while j<Int(nodes[r.folder].end){out.append(j);j=Int(nodes[j].end)}
        } else {
            r.search.withCString { q in
                for i in (r.folder+1)..<Int(nodes[r.folder].end){
                    if i%65536==0 && control.cancelled {return}
                    let n=nodes[i]
                    if n.bytes<r.minimum {continue}
                    switch r.page {
                    case .folder: if !st_matches(raw,UInt32(i),q){continue}
                    case .types: if !n.file || Int(n.kind) != r.kind {continue}
                    case .users: if !n.file || n.uid != r.owner {continue}
                    case .big: if !n.file || n.bytes<1_000_000 {continue}
                    case .ideas: if !isIdea(n){continue}
                    default:continue
                    }
                    out.append(i)
                }
            }
        }
        if control.cancelled {return []}
        if r.minimum>0 || (!r.search.isEmpty && r.page != .folder){
            out=out.filter{nodes[$0].bytes>=r.minimum && (r.search.isEmpty || name($0).localizedCaseInsensitiveContains(r.search))}
        }
        if r.fileGroup != "All" || r.ageDays>0 {
            out=out.filter { id in
                let n=nodes[id]
                if r.ageDays>0 && (n.modified<=0 || now-n.modified<Int64(r.ageDays)*86400){return false}
                switch r.fileGroup {
                case "Folders":return n.dir
                case "Files":return n.file
                case "Photos":return n.file && photoTypes.contains((name(id) as NSString).pathExtension.lowercased())
                case "Videos":return n.file && videoTypes.contains((name(id) as NSString).pathExtension.lowercased())
                case "Audio":return n.file && ["aac","aiff","aif","wav","mp3","m4a","flac","opus","ogg"].contains((name(id) as NSString).pathExtension.lowercased())
                case "Archives":return n.kind==14
                default:return true
                }
            }
        }
        if control.cancelled {return []}
        if r.page == .gaps && r.coverageFilter != nil && r.sort == .disk && !r.coverageSorted {
            if r.reverse {out.reverse()}
            return out
        }
        out.sort{a,b in
            let x=nodes[a],y=nodes[b]
            switch r.sort {
            case .disk:if x.bytes != y.bytes{return x.bytes>y.bytes}
            case .logical:if x.logical != y.logical{return x.logical>y.logical}
            case .old:if x.modified != y.modified{return x.modified<y.modified}
            case .recent:if x.modified != y.modified{return x.modified>y.modified}
            case .name:return name(a).localizedStandardCompare(name(b)) == .orderedAscending
            }
            return a<b
        }
        if r.reverse {out.reverse()}
        return out
    }
    // Revalidate the live file and every ancestor before handing a single URL to Finder's Trash.
    func trashBlock(_ i:Int)->String? {
        let n=nodes[i], p=path(i)
        if n.cloud {return "This item is online-only. Review it in the cloud provider."}
        if n.hard {return "This file has multiple hard links. Removing one name may free no space."}
        if n.linked || n.mount {return "Tidy does not follow symbolic links or move a mounted volume."}
        if n.kind==8 {return "Already in Trash. Use Finder to put it back."}
        if n.issue != 0 || n.partial {return "The scan could not verify this file. Check Scan coverage."}
        if n.uid != getuid(){return "This item belongs to another account or macOS."}
        if !n.file || n.flags != 2 || i==0 {return "Only verified regular files can be moved here."}
        guard let (_,root)=Self.folderArea(p) else{return "Outside a supported user location. System and application data stay in Finder."}
        if let issue=boundaryIssue(i,root:root) {return issue}
        let url=URL(fileURLWithPath:p)
        guard url.resolvingSymlinksInPath().path==p else{return "Path changed or contains a symbolic link."}
        var st=stat()
        guard lstat(p,&st)==0, st.st_dev==device, st.st_ino==n.ino, st.st_uid==getuid(),
              (st.st_mode & S_IFMT)==S_IFREG, st.st_nlink==1, st.st_flags & UInt32(SF_DATALESS)==0,
              st.st_size==n.logical, st.st_mtimespec.tv_sec==n.modified else{return "File changed or is unavailable. Rescan first."}
        if FileManager.default.isUbiquitousItem(at:url) {return "iCloud items are protected."}
        if st.st_flags & UInt32(UF_IMMUTABLE | SF_IMMUTABLE) != 0 {return "Locked file. Check Finder permissions first."}
        var parent=url.deletingLastPathComponent()
        while parent.path != "/" {
            if (try? parent.resourceValues(forKeys:[.isPackageKey]).isPackage) != false {return "Package contents or inaccessible folder."}
            parent.deleteLastPathComponent()
        }
        return nil
    }
}
extension String { var nonempty:String? {isEmpty ? nil : self} }

extension Storage {
    func cacheTarget(_ i:Int)->String? {
        let n=nodes[i]
        guard n.dir,n.uid==getuid(),!n.partial,n.issue==0,n.bytes>0 else{return nil}
        let path=path(i)
        if path==home+"/.npm/_cacache" {return "npm package cache"}
        if path==home+"/Library/Caches/pip" || path==home+"/.cache/pip" {return "pip download cache"}
        if (path as NSString).deletingLastPathComponent==home+"/Library/Developer/Xcode/DerivedData" && name(i).contains("-") && !name(i).hasPrefix(".") {return "Xcode derived build"}
        return nil
    }
    func liveDirectory(_ i:Int)->Bool {
        let p=path(i)
        var st=stat()
        return URL(fileURLWithPath:p).resolvingSymlinksInPath().path==p && lstat(p,&st)==0 &&
            (st.st_mode & S_IFMT)==S_IFDIR && st.st_dev==device && st.st_ino==nodes[i].ino &&
            st.st_uid==getuid() && st.st_mtimespec.tv_sec==nodes[i].modified
    }
    func verifyCache(_ i:Int)->Bool {
        cacheTarget(i) != nil && verifyTree(i,cache:true)
    }
    func verifyTree(_ i:Int,cache:Bool=false)->Bool {
        guard liveDirectory(i),let fresh=Storage(path(i),ScanControl()),fresh.device==device,fresh.nodes[0].ino==nodes[i].ino,
            fresh.nodes[0].flags==1,fresh.nodes[0].issue==0,fresh.nodes[0].uid==getuid(),
            fresh.count==Int(nodes[i].end)-i, fresh.nodes[0].bytes==nodes[i].bytes, !fresh.nodes[0].partial else{return false}
        var expected=[UInt64:(Int64,Int64,UInt64,String)]()
        for j in (i+1)..<Int(nodes[i].end) {
            let n=nodes[j]
            guard n.uid==getuid(),n.flags==1 || n.flags==2,n.issue==0,expected[n.ino]==nil else{return false}
            expected[n.ino]=(n.modified,n.logical,nodes[Int(n.parent)].ino,name(j))
        }
        for j in fresh.nodes.indices.dropFirst() {
            let n=fresh.nodes[j]
            if !cache {
                let url=URL(fileURLWithPath:fresh.path(j))
                let name=fresh.name(j).lowercased()
                if n.project != 0 || Self.sensitivePart(name) || FileManager.default.isUbiquitousItem(at:url) {return false}
                if n.dir && (try? url.resourceValues(forKeys:[.isPackageKey]).isPackage) != false {return false}
            }
            guard n.uid==getuid(),n.flags==1 || n.flags==2,n.issue==0,
                  let old=expected.removeValue(forKey:n.ino),old.0==n.modified,old.1==n.logical,
                  old.2==fresh.nodes[Int(n.parent)].ino,old.3==fresh.name(j) else{return false}
        }
        return expected.isEmpty && liveDirectory(i)
    }
}

extension Storage {
    static func sensitivePart(_ name:String)->Bool {
        if name==".ds_store" {return false}
        if name.hasPrefix("com.apple.") || name.hasPrefix("onedrive - ") || name.hasPrefix("google drive") ||
            ["cloudkit","clouddocs","mobilebackups","time machine backups","system volume information","keychain","lost+found"].contains(name){return true}
        if name.hasPrefix(".") || ["library","cloudstorage","mobile documents","node_modules","contents","backups.backupdb","sessions","archived_sessions","backups","keychains","secrets","attachments","generated_images","visualizations","onedrive","dropbox","google drive"].contains(name){return true}
        return [".app",".bundle",".framework",".photoslibrary",".fcpbundle",".imovielibrary",".xcodeproj",".logicx",".sparsebundle",".plugin",".package"].contains{ name.hasSuffix($0) }
    }
    enum FolderArea {case personal,cache,scratch,external}
    static var scratchRoots:[String] {[userTemp,"/private/tmp","/private/var/tmp",home+"/.codex/tmp",home+"/.codex/.tmp"]}
    static var cacheRoots:[String] {[home+"/Library/Caches",home+"/Library/Logs",home+"/.cache",home+"/.codex/cache"]}
    static func folderArea(_ path:String)->(FolderArea,String)? {
        let p=normalPath(path)
        guard p.hasPrefix("/"),!p.contains("//"),!p.hasSuffix("/"),
              !p.split(separator:"/").contains(where:{$0=="." || $0==".."}) else{return nil}
        for root in scratchRoots+cacheRoots {
            if p==root {return nil}
            if p.hasPrefix(root+"/"){return (cacheRoots.contains(root) ? .cache:.scratch,root)}
        }
        if p.hasPrefix(home+"/") {
            let rel=String(p.dropFirst(home.count+1))
            let first=rel.split(separator:"/").first.map(String.init) ?? ""
            guard !first.hasPrefix("."),!["library","applications","public","sites","system","volumes"].contains(first.lowercased()) else{return nil}
            if ["desktop","documents","downloads","movies","music","pictures"].contains(rel.lowercased()) {return nil}
            return (.personal,home)
        }
        if p.hasPrefix("/Volumes/"),p.split(separator:"/").count>2 {
            let url=URL(fileURLWithPath:p)
            guard let v=try? url.resourceValues(forKeys:[.volumeURLKey,.volumeIsLocalKey,.volumeIsInternalKey,.volumeIsReadOnlyKey]),
                  v.volumeIsLocal==true,v.volumeIsInternal==false,v.volumeIsReadOnly==false,
                  let root=v.volume?.path,root.hasPrefix("/Volumes/"),p.hasPrefix(root+"/") else{return nil}
            let rel=p.dropFirst(root.count+1)
            guard let first=rel.split(separator:"/").first,
                  !["system","library","applications","users","private","usr","bin","sbin","etc","var","opt","cores","dev","volumes"].contains(first.lowercased()),
                  !FileManager.default.fileExists(atPath:root+"/System/Library/CoreServices/SystemVersion.plist") else{return nil}
            return (.external,root)
        }
        return nil
    }
    func folderBlock(_ i:Int)->String? {
        let n=nodes[i],p=path(i)
        if n.partial {return "This folder has incomplete coverage. Review the skipped entries before moving anything."}
        guard n.flags==1,n.issue==0,n.uid==getuid() else{return "Linked, offline, unreadable or shared folders are protected."}
        guard let (_,root)=Self.folderArea(p) else{return "This root or system location stays in place. Open it to review individual subfolders."}
        if let issue=boundaryIssue(i,root:root) {return issue}
        guard liveDirectory(i) else{return "Folder changed or contains a link. Refresh the scan."}
        var url=URL(fileURLWithPath:p)
        while url.path != "/" {
            if FileManager.default.isUbiquitousItem(at:url) || (try? url.resourceValues(forKeys:[.isPackageKey]).isPackage) != false {return "A synced, packaged or inaccessible parent is protected."}
            url.deleteLastPathComponent()
        }
        return nil
    }
    // A manual file and its containing folder use the same path policy.
    // Age belongs to suggestions. Every move still needs explicit confirmation.
    private func boundaryIssue(_ i:Int,root:String)->String? {
        let p=path(i),n=nodes[i]
        let relative=p.dropFirst(root.count+1)
        if root==home {
            for name in ["Desktop","Documents"] where p.hasPrefix(home+"/"+name+"/") {
                let linked=URL(fileURLWithPath:home+"/Library/Mobile Documents/com~apple~CloudDocs/"+name)
                if linked.resolvingSymlinksInPath().path==home+"/"+name {return "This location is linked to iCloud Drive. Use Finder to review sync consequences."}
            }
        }
        if n.file && ["package.json","package-lock.json","yarn.lock","pnpm-lock.yaml","package.swift","cargo.toml","pyproject.toml","go.mod","requirements.txt","pubspec.yaml"].contains(name(i).lowercased()) {return "Project manifests and lockfiles are protected."}
        guard !relative.split(separator:"/").contains(where:{Self.sensitivePart($0.lowercased())}),n.project==0 else{return "Contains project markers or belongs to a protected location. Inspect the contents in Finder."}
        // A separately scanned subfolder can have unseen project and sync ancestors.
        var parent=(p as NSString).deletingLastPathComponent
        while parent != root && parent.hasPrefix(root+"/") {
            if [".git","Package.swift","package.json","pyproject.toml","Cargo.toml","go.mod","pubspec.yaml"].contains(where:{FileManager.default.fileExists(atPath:parent+"/"+$0)}) {return "This item is inside a detected project. Review it in Finder."}
            parent=(parent as NSString).deletingLastPathComponent
        }
        var ancestor=Int(n.parent)
        while ancestor>0 {
            if nodes[ancestor].project != 0 {return "This item is inside a detected project. Review it in Finder."}
            ancestor=Int(nodes[ancestor].parent)
        }
        if nodes[0].project != 0 {return "This scan is inside a project. Review this item in Finder."}
        return nil
    }
}
