import SwiftUI
import AppKit

enum Hub:String,CaseIterable {
    case home,clean,protect,growth,apps,files,map,cloud,tools,activity
    var page:Page{
        switch self{
        case .home:return .home
        case .clean:return .clean
        case .protect:return .safety
        case .growth:return .changes
        case .apps:return .apps
        case .files:return .media
        case .map:return .lens
        case .cloud:return .cloud
        case .tools:return .tools
        case .activity:return .activity
        }
    }
    var label:String {switch self {case .protect:return "Protection";case .growth:return "Growth";case .files:return "Files";case .map:return "Storage map";default:return page.rawValue}}
    var colors:[Color] {
        let values:[Int]
        switch self{
        case .home:values=[0x1D0758,0x74189E,0x0D033D,0xCF18BD,0xff75df,0xc30bac]
        case .clean:values=[0x083A12,0x296D1C,0x002D10,0x31AE57,0xABFF9A,0x238532]
        case .protect:values=[0x72064B,0xB52989,0x55062C,0xDF399C,0xFF9FD6,0xC10079]
        case .growth:values=[0x811D02,0xB44707,0x671700,0xF58531,0xffb259,0xda550a]
        case .apps:values=[0x082952,0x114DAD,0x0A235C,0x1E86DD,0x5ad8ff,0x225ed8]
        case .files:values=[0x003D42,0x07847D,0x004458,0x21BCA0,0x76fff0,0x008888]
        case .map:values=[0x160A38,0x481294,0x11072D,0x6342CF,0xc0a0ff,0x6920d3]
        case .cloud:values=[0x052C62,0x055D9D,0x042753,0x1C84D8,0x82ecff,0x0072d7]
        case .tools:values=[0x35224f,0x412154,0x1c1530,0x51336d,0xdfadff,0xac3bea]
        case .activity:values=[0x29274c,0x302454,0x14112e,0x3e396c,0x9dfde9,0x415bab]
        }
        return values.map{Color(rgb:$0)}
    }
}
extension Page {
    var isHero:Bool { [.home,.clean,.safety,.changes,.apps,.media,.lens,.cloud].contains(self) }
    var needsIndex:Bool { !isHero && ![Page.recent,.tools,.activity,.review,.guarded,.growth,.monitor,.networkSpeed,.memory,.snapshots,.processes,.sync].contains(self) }
    var hub:Hub {
        switch self {
        case .home,.dashboard:return .home
        case .clean,.temp,.ideas,.bin,.dev,.ai:return .clean
        case .safety,.guarded,.gaps:return .protect
        case .growth,.changes,.processes:return .growth
        case .apps,.installed,.shared,.containers,.remnants:return .apps
        case .media,.renders,.copies,.big,.folder:return .files
        case .lens,.map,.hidden,.types,.users,.snapshots:return .map
        case .cloud,.localFiles,.online,.cloudRoots,.sync:return .cloud
        case .tools,.review:return .tools
        case .recent,.activity,.monitor,.networkSpeed,.memory:return .activity
        }
    }
    var hint:String {
        switch self{
        case .recent:return "Resume the latest Mac or folder results"
        case .dashboard:return "Summary of the last completed scan"
        case .processes:return "PID chains, open files and Codex workspaces"
        case .growth:return "Compare measurements and repeat growth"
        case .memory:return "Memory pressure, app usage and safe cleanup"
        case .networkSpeed:return "Live Wi-Fi, download, upload and internet test"
        case .monitor:return "Alerts, schedules and weekly reports"
        case .map:return "Drill into a folder by size"
        case .copies:return "Compare identical files, photos and videos"
        case .renders:return "Proxies, render folders and older exports"
        case .remnants:return "Review unmatched app support folders"
        case .snapshots:return "Time Machine and APFS records"
        case .folder:return "Inspect every visible directory and file"
        case .users:return "Home folders and file ownership"
        case .types:return "Storage by category and extension"
        case .big:return "Find the largest items by disk allocation"
        case .ideas:return "Review old files, logs and installers"
        case .ai:return "Codex, ChatGPT, models and session data"
        case .temp:return "Find caches, temporary work and logs"
        case .dev:return "Explore npm, Docker, Xcode and Python"
        case .bin:return "Check local Trash folders in Finder"
        case .gaps:return "Inspect scan outcomes, skipped paths and access"
        case .hidden:return "Hidden children at this scan’s root"
        case .installed:return "Application bundles under this location"
        case .shared:return "Group containers used by multiple apps"
        case .containers:return "App support and sandboxed app data"
        case .cloudRoots:return "On-disk allocation in synced directories"
        case .localFiles:return "Locally present data in synced locations"
        case .online:return "Placeholders skipped during this scan"
        case .sync:return "Changes in sync-related folders over time"
        case .review:return "Paths saved for individual inspection"
        case .guarded:return "Keep important files out of cleanup"
        default:return rawValue
        }
    }
}
struct Fact:Identifiable {
    var title:String
    var art:Hub
    var value:String
    var page:Page
    var group:String?
    var id:String{title}
    init(_ title:String,_ art:Hub,_ value:String?,_ page:Page,_ group:String?=nil){self.title=title;self.art=art;self.value=value ?? "Scan";self.page=page;self.group=group}
}
extension StateModel{
    var activeHub:Hub {scanning ? scanOrigin:req.page.hub}
    var scopeDrive:Drive {disk}
    func heroCopy(_ hub:Hub)->String {
        switch hub{
        case .home:return disk.total>0 ? size(disk.free)+" free of "+size(disk.total)+(disk.path==dataRoot ? ". See what’s filling your Mac and which projects keep growing.":" on this volume. Results cover the selected location only."):"Check a drive or folder and see what’s taking up space."
        case .clean:return "Separate rebuildable data from active projects and files you still need."
        case .protect:return "Keep originals and active projects out of cleanup. Check which locations were skipped."
        case .growth:return "Find out which projects, apps and temporary builds keep growing."
        case .apps:return "Compare app bundles, support folders and shared data on this Mac."
        case .files:return "Inspect large exports, matching media and the project files behind them."
        case .map:return "Explore every visible level of a drive, from users down to individual files."
        case .cloud:return "See which synced folders use local space and which items are stored online."
        default:return hub.label
        }
    }
    func facts(_ hub:Hub)->[Fact]{
        let s=storage
        func count(_ i:Int?)->String? {i.map{countText($0)}}
        func totals(_ k:Int...)->String?{s.map{a in size(k.reduce(Int64(0)){$0+a.categories[$1].bytes})}}
        func recent(_ key:String)->String? {history.last.map{sample in countText(sample.points.filter{$0.group==key}.count)+" paths"}}
        switch hub{
        case .home:return [Fact("Storage breakdown",.map,disk.total>0 ? String(format:"%.1f%% used",disk.ratio*100):nil,.dashboard),Fact("Project growth",.growth,recent("Projects") ?? "History",.growth,"Projects"),Fact("Files to review",.clean,count(s?.ideasCount),.ideas)]
        case .clean:return [Fact("Cache, temp & logs",.clean,totals(1,2,3),.temp),Fact("Developer files",.tools,totals(4,5,11),.dev),Fact("Codex & AI",.apps,totals(6,7),.ai),Fact("Trash bins",.files,totals(8),.bin)]
        case .protect:return [Fact("Protected locations",.protect,count(guarded.count),.guarded),Fact("Active workspaces",.activity,watch.enabled && !legacyRunning() ? (watch.sampled == .distantPast ? "Checking" : String(watch.live.hits.count)+" in use"):"Paused",.processes),Fact("Scan coverage",.map,s.map{$0.coverage.compact},.gaps)]
        case .growth:return [Fact("Project changes",.growth,recent("Projects") ?? "History",.growth,"Projects"),Fact("Application activity",.apps,recent("Apps") ?? "History",.growth,"Apps"),Fact("Temp patterns",.files,recent("Temp patterns") ?? "History",.growth,"Temp patterns"),Fact("Processes",.activity,watch.prefix+"*",.processes)]
        case .apps:return [Fact("App storage",.apps,count(s?.apps.count),.installed),Fact("Support & containers",.files,count(s?.containers.count),.containers),Fact("Shared containers",.map,count(s?.shared.count),.shared),Fact("Possible leftovers",.tools,count(analysis?.leftovers.count),.remnants)]
        case .files:return [Fact("Large files",.files,count(s?.largeCount),.big),Fact("Exact duplicates",.apps,duplicateCheck.map{countText($0.results.count)+" groups"} ?? "Compare",.copies),Fact("Editing outputs",.growth,count(analysis?.renders.count),.renders),Fact("File explorer",.tools,count(s?.files),.folder)]
        case .map:return [Fact("Home folders",.files,count(s?.homes.count),.users),Fact("Categories",.apps,s.map{size($0.nodes[0].bytes)},.types),Fact("Hidden items",.map,count(s?.hiddenRoots.count),.hidden),Fact("Snapshots",.activity,"Inspect",.snapshots)]
        case .cloud:return [Fact("Local copies",.cloud,s.map{size($0.localCloud.bytes)},.localFiles),Fact("Online-only items",.files,count(s?.clouds),.online),Fact("Sync activity",.activity,history.isEmpty ? "History":countText(history.count)+" readings",.sync)]
        default:return []
        }
    }
    func destination(_ hub:Hub)->Page {
        switch hub {
        case .home:return .dashboard
        case .clean:return .ideas
        case .protect:return .guarded
        case .growth:return .growth
        case .apps:return .installed
        case .files:return .folder
        case .map:return .map
        case .cloud:return .cloudRoots
        default:return hub.page
        }
    }
}
