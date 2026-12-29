import Foundation
import Darwin

let storageBase = ProcessInfo.processInfo.environment["TIDY_FIXTURES"]=="1" ? FileManager.default.temporaryDirectory.appendingPathComponent("Tidy-UI-\(getpid())",isDirectory:true):FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Tidy Native",isDirectory:true)
let cloudDesktop=home+"/Library/Mobile Documents/com~apple~CloudDocs/Desktop"
let editors:Set<String>=["render files","render cache","rendercache","cacheclip","adobe premiere pro video previews","adobe premiere pro audio previews","media cache","media cache files","optimized media","proxy media","after effects disk cache","proxies","renders","exports","export","previews"]
let videoTypes:Set<String>=["mp4","mov","m4v","avi","webm","mkv","mxf","mpg","mpeg","mts","m2ts","r3d","braw"]
let photoTypes:Set<String>=["jpg","jpeg","png","heic","heif","gif","tif","tiff","webp","raw","cr2","dng","arw","avif"]
func signedSize(_ n:Int64)->String {(n>0 ? "+":n<0 ? "−":"")+size(abs(n))}
func shortPath(_ path:String)->String {path.hasPrefix(home+"/") ? "~"+path.dropFirst(home.count):path}
func leaf(_ path:String)->String {String(path.split(separator:"/").last ?? "/")}

struct Point:Codable,Hashable {
    var path:String
    var group:String
    var bytes:Int64
    var partial:Bool
    var label:String {leaf(path)}
}
struct Sample:Codable,Identifiable {
    var date:Date
    var root:String
    var total:Int64
    var free:Int64
    var errors:Int
    var points:[Point]
    var id:Date {date}
}
struct GrowthLine:Identifiable {
    var point:Point
    var delta:Int64?
    var hits:Int
    var gain:Int64
    var series:[Int64?]
    var id:String {point.path}
}
struct Comparison {
    var samples:[Sample]
    var lines:[GrowthLine]
    init(_ input:[Sample],days:Int){
        let all=input.sorted{$0.date<$1.date}
        guard let end=all.last else {samples=[];lines=[];return}
        let scoped=all.filter{$0.root==end.root}
        let cutoff=end.date.addingTimeInterval(-Double(days)*86400)
        let selected = days==0 ? Array(scoped.suffix(2)) : scoped.filter{$0.date>=cutoff}
        samples=selected
        let rows=selected.map{Dictionary($0.points.map{($0.path,$0)},uniquingKeysWith:{a,_ in a})}
        lines=end.points.map{p in
            var hits=0,gain:Int64=0
            let values:[Int64?]=rows.map{ row in
                guard let v=row[p.path],!v.partial else{return nil}
                return v.bytes
            }
            for (a,b) in zip(values,values.dropFirst()){
                if let x=a,let y=b,y>x {gain+=y-x;if y-x>=1_000_000 {hits+=1}}
            }
            let delta:Int64?
            if values.count>=2,let first=values[0],let last=values[values.count-1]{delta=last-first}else{delta=nil}
            return GrowthLine(point:p,delta:delta,hits:hits,gain:gain,series:values)
        }.sorted{
            let a=$0.delta ?? 0,b=$1.delta ?? 0
            if a != b {return a>b}
            return $0.point.bytes>$1.point.bytes
        }
    }
}

struct Insights {
    var tracks=[String:Int]()
    var projects=[Int](), renders=[Int](), leftovers=[Int](), tools=[Int]()
    var sample:Sample
    init(_ s:Storage,pins:Set<String>=[],control:ScanControl?=nil){
        var points=[Point]()
        var topApps=Set<String>()
        var candidates=[Int]()
        let workspaces:Set<String>=[home+"/Desktop",cloudDesktop,home+"/Documents",home+"/Movies",home+"/Projects",home+"/Developer",home+"/Code",home+"/Sites",home+"/Library/Mobile Documents/com~apple~CloudDocs/Documents"]
        let library=home+"/Library"
        let supports:Set<String>=[library+"/Caches",library+"/Application Support",library+"/Containers",library+"/Group Containers",library+"/Logs","/Library/Application Support","/Library/Caches"]
        let ai:Set<String>=[home+"/.codex",home+"/.claude",home+"/.ollama",home+"/.cursor",home+"/.gemini",home+"/.cache",home+"/.npm",home+"/.docker",home+"/.gradle",library+"/Developer"]
        let scratch:Set<String>=["/private/tmp","/private/var/tmp",userTemp]
        let toolFolders:Set<String>=["_cacache","_npx","deriveddata","archives","coresimulator","ios devicesupport","pip","uv","pypoetry","conda","__pycache__",".venv","venv",".gradle","node_modules",".next",".build","com.docker.docker","docker desktop",".docker","homebrew","yarn","pnpm","huggingface","npm","swiftpm"]
        let pinNames=Set(pins.map(leaf))
        var skipProject=0,renderEnd=0,toolEnd=0
        for i in s.nodes.indices {
            if i%32768==0,let control {
                if !control.checkpoint(){break}
                if i%131072==0 {control.progress?(true,i,s.count)}
            }
            let n=s.nodes[i]
            guard n.dir || (n.file && n.bytes>=10_000_000) else{continue}
            if !n.dir {
                if n.bytes>=50_000_000 && s.now-n.modified>=month && i>=renderEnd && !n.cloud {
                    let filename=s.name(i).lowercased()
                    if videoTypes.contains(String(filename.split(separator:".").last ?? "")) {
                        let p=s.path(i).lowercased()
                        if ["render","export","preview","proxy","final","/cacheclip/","/renders/"].contains(where:p.contains){renders.append(i)}
                    }
                }
                if n.kind==6 && n.bytes>=50_000_000 && s.path(Int(n.parent))==home+"/.codex" {
                    let p=s.path(i)
                    tracks[p]=i
                    points.append(Point(path:p,group:"Codex",bytes:n.bytes,partial:n.partial))
                }
                if n.bytes>=500_000_000 {
                    let name=s.name(i).lowercased()
                    if name=="docker.raw" || name=="docker.qcow2" {tools.append(i)}
                }
                continue
            }
            if n.mount || n.cloud || n.issue != 0 {continue}
            let name=s.name(i)
            let low=name.lowercased()
            if low.hasSuffix(".app"){ topApps.insert(String(low.dropLast(4))) }
            if n.bytes==0 && !["tmp",".tmp","cache","log"].contains(name) && !pinNames.contains(name) && !ai.contains(home+"/"+name) {continue}
            if i>=renderEnd && editors.contains(low) && ![5,8,9].contains(n.kind) {
                let p=s.path(i).lowercased()
                if !p.contains(".photoslibrary/") && !p.contains("/go/pkg/") && !p.contains(".app/") && !p.contains("/xcode/userdata/") {
                    renders.append(i);renderEnd=Int(n.end)
                }
            }
            if i>=toolEnd && toolFolders.contains(low) && n.bytes>100_000 {
                tools.append(i);toolEnd=Int(n.end)
            }
            if [".git","node_modules",".venv","venv","vendor",".gradle","pods","site-packages",".build","deriveddata"].contains(low) || low.hasSuffix(".app") {skipProject=max(skipProject,Int(n.end))}
            let marker=i>=skipProject && n.project>0 && ![1,3,4,5,6,7,8,9,10].contains(n.kind)
            if n.bytes<1_000_000 && n.kind != 6 && !["tmp",".tmp","cache","log"].contains(name) && !marker && !pinNames.contains(name) && i != 0 && Int(n.parent) != 0 {continue}
            let path=s.path(i)
            let parent=i==0 ? (path as NSString).deletingLastPathComponent:s.path(Int(n.parent))
            let lowerParent=leaf(parent).lowercased()
            var group:String?
            if supports.contains(parent) {
                group="Apps"
                if parent==library+"/Caches" || parent==library+"/Application Support" {
                    if low.hasPrefix("com.") && !low.hasPrefix("com.apple.") && low.split(separator:".").count>=3 && n.bytes>=1_000_000 && s.now-n.modified>=month {candidates.append(i)}
                }
            } else if ai.contains(path) || low.hasSuffix(".app") && (parent=="/Applications" || parent==home+"/Applications") {group="Apps"}
            else if parent==home+"/.codex" || parent==library+"/Application Support/Codex" {group="Codex"}
            else if scratch.contains(parent) || scratch.contains(path) || (path.contains("/var/folders/") && (path.hasSuffix("/T") || parent.hasSuffix("/T"))) {group="Temp"}
            else if (marker && (s.root != dataRoot || (path.hasPrefix(home+"/") && !path.contains("/go/pkg/") && !path.contains("/.cache/") && !path.contains("/.npm/") && !path.contains("/.codex/") && !path.contains("/.rustup/")))) || workspaces.contains(parent) || ["chatgpt editing","claude editing","projects","workspaces","editing","repos"].contains(lowerParent) || (i>0 && Int(n.parent)==0 && s.root != dataRoot && s.root != home && !name.hasPrefix(".")) {
                if n.kind != 8 && !low.hasSuffix(".app") {group="Projects"; projects.append(i)}
            } else if editors.contains(low) && renders.contains(i) {group="Editing"}
            else if toolFolders.contains(low) {group="Developer"}
            else if parent==home || parent==library || i==0 || Int(n.parent)==0 || n.bytes>=2_000_000_000 {group="Folders"}
            if pins.contains(path){group="Pinned"}
            if let group {
                tracks[path]=i
                points.append(Point(path:path,group:group,bytes:n.bytes,partial:n.unreadable != 0))
            }
        }
        if s.root==dataRoot || s.root==home || s.root.hasPrefix(home+"/Library") {
            for i in candidates {
                if control?.checkpoint()==false {break}
                let token=s.name(i).lowercased()
                let short=String(token.split(separator:".").last ?? "")
                if short.count<4 || topApps.contains(short) {continue}
                if NSWorkspaceLookup.missing(token) {leftovers.append(i)}
            }
        }
        let priority=["Pinned":0,"Codex":1,"Projects":2,"Apps":3,"Temp":4]
        points.sort{a,b in
            let x=priority[a.group] ?? 5,y=priority[b.group] ?? 5
            return x==y ? a.bytes>b.bytes:x<y
        }
        var limited=[Point]()
        for g in ["Pinned","Codex","Projects","Apps","Temp","Editing","Developer","Folders"] {
            limited.append(contentsOf:points.lazy.filter{$0.group==g}.prefix(g=="Apps" || g=="Projects" ? 500:200))
        }
        sample=Sample(date:Date(),root:s.root,total:s.nodes[0].bytes,free:Drive(s.root,"").free,errors:s.issues,points:limited)
    }
}

import AppKit
enum NSWorkspaceLookup {
    static func missing(_ id:String)->Bool {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier:id)==nil
    }
}

// A naming pattern is a clue, never a claim that a process wrote the files.
extension Sample {
    func withTempFamilies()->Sample {
        var copy=self
        copy.points.removeAll{$0.group=="Temp patterns"}
        var buckets=[String:[Point]]()
        for p in copy.points where p.group=="Temp" && (p.path as NSString).deletingLastPathComponent=="/private/tmp" {
            let stem=p.label.replacingOccurrences(of:"[.][a-zA-Z0-9]{6,12}$",with:"",options:.regularExpression)
                .replacingOccurrences(of:"[-_]?[0-9]{1,10}(-release)?$",with:"",options:.regularExpression)
            if stem.count>=3 && stem != p.label {buckets[stem,default:[]].append(p)}
        }
        for (stem,items) in buckets where items.count>1 {
            copy.points.append(Point(path:"/private/tmp/"+stem+"*",group:"Temp patterns",bytes:items.reduce(0){$0+$1.bytes},partial:items.contains(where:{$0.partial})))
        }
        return copy
    }
}
