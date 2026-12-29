import SwiftUI
import AppKit

extension StateModel {
    func deltaForPath(_ p:String)->Int64? {growthDeltas[p]}
    var syncRows:[GrowthLine] {
        comparison.lines.filter{row in
            let p=row.id.lowercased()
            return ["/library/cloudstorage","/library/mobile documents","/icloud","/clouddocs","/cloudkit","/dropbox","/onedrive","/googledrive"].contains(where:p.contains)
        }
    }
}
struct RelatedTools:View {
    @ObservedObject var m:StateModel
    var related:[Page] {
        switch m.req.page{
        case .cloudRoots,.localFiles,.online:return [.cloudRoots,.localFiles,.online,.sync]
        case .installed,.shared,.containers,.remnants:return [.installed,.containers,.shared,.remnants]
        case .dev,.temp,.ideas,.ai,.bin:return [.ideas,.temp,.dev,.ai,.bin]
        case .folder,.big,.renders:return [.folder,.big,.copies,.renders,.map]
        case .hidden,.users,.gaps:return [.users,.gaps,.snapshots,.hidden]
        default:return []
        }
    }
    var body:some View {
        if !related.isEmpty{
            HStack{
                ForEach(related.filter{$0 != m.req.page},id:\.self){p in Button(p.rawValue){m.go(p)}}
                Spacer()
            }.controlSize(.regular)
        }
    }
}
struct ActivityView:View {
    @ObservedObject var m:StateModel
    let compact:Bool
    var body:some View {
        let latest=m.comparison.lines.filter{($0.delta ?? 0)>0 && ["Projects","Apps","Temp","Codex","Temp patterns","Developer"].contains($0.point.group)}
        VStack(alignment:.leading,spacing:17){
            ActivityCards(m:m,repeated:latest.filter{$0.hits>1}.count,compact:compact)
            ActivityActions(m:m)
            if !m.autoError.isEmpty {Text(m.autoError).foregroundStyle(amber)}
            VStack(alignment:.leading,spacing:10) {
                HStack{Text("What’s growing").font(.system(size:18,weight:.semibold));Spacer();Button("Full history"){m.growth("All")}.buttonStyle(.link)}
                if let first=m.comparison.samples.first,let end=m.comparison.samples.last {
                    Text(first.date.formatted()+"  →  "+end.date.formatted()+"   •   Nested paths overlap").font(.caption).foregroundStyle(muted)
                }
                if latest.isEmpty { Text(m.comparison.samples.count<2 ? "Run two comparable Mac scans to observe increases.":"No increases found in the selected period.").foregroundStyle(muted) }
                ForEach(latest.prefix(8)){line in
                    Divider()
                    Button{m.growth("All");m.growthSearch=line.id;m.expandedPath=line.id}label:{
                        HStack {
                            TaskBadge(page:line.point.group=="Apps" ? .installed:line.point.group=="Projects" ? .growth:.temp,
                                      theme:line.point.group=="Apps" ? .apps:line.point.group=="Projects" ? .growth:.clean,edge:29)
                            VStack(alignment:.leading,spacing:3){
                                Text(sourceTitle(line.point)).font(.headline).lineLimit(1)
                                Text(shortPath(line.id)).font(.caption).foregroundStyle(muted).lineLimit(1).truncationMode(.middle)
                            }
                            Spacer()
                            MiniTrend(series:line.series)
                            Text(size(line.point.bytes)).frame(width:96,alignment:.trailing)
                            Text(signedSize(line.delta ?? 0)).foregroundStyle(amber).frame(width:100,alignment:.trailing)
                            Image(systemName:"chevron.right").font(.caption)
                        }.monospacedDigit().padding(.vertical,4).contentShape(Rectangle())
                    }.buttonStyle(HighlightButton()).help(line.id)
                }
            }.frame(maxWidth:.infinity,alignment:.leading).padding(20).glassCard(lilac)
            VStack(alignment:.leading,spacing:10) {
                HStack{
                    Text("Trash history").font(.system(size:18,weight:.semibold))
                    Spacer()
                    Text(countText(m.receipts.count)).monospacedDigit().foregroundStyle(muted)
                }
                if m.receipts.isEmpty {Text("No moves recorded in Tidy yet.").frame(maxWidth:.infinity,alignment:.leading).foregroundStyle(muted)}
                ForEach(m.receipts){r in
                    HStack{
                        VStack(alignment:.leading){
                            Text(r.original).lineLimit(2).textSelection(.enabled)
                            Text(r.time.formatted()+"  ·  "+size(r.bytes)+" moved").font(.caption).foregroundStyle(muted)
                        }
                        Spacer()
                        if let p=r.destination,FileManager.default.fileExists(atPath:p) {
                            Button("Show in Trash"){NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath:p)])}
                        }else{Text("Path unavailable").font(.caption)}
                    }
                }
            }.frame(maxWidth:.infinity,alignment:.leading).padding(20).glassCard(accent)
        }
    }
}
struct SyncView:View{
    @ObservedObject var m:StateModel
    var body:some View{
        VStack(alignment:.leading,spacing:12){
            Text("Changes in local allocation at known sync paths. These readings do not measure remote quota or prove a sync operation.").foregroundStyle(muted)
            if let a=m.comparison.samples.first,let b=m.comparison.samples.last {Text(a.date.formatted()+" → "+b.date.formatted()).font(.callout)}
            HStack{
                Button("Measure Mac"){m.start(dataRoot)}.disabled(m.running)
                Button("Synced folders"){m.go(.cloudRoots)}
                Button("All growth"){m.growth("All")}
            }
            if m.syncRows.isEmpty { Text("No tracked sync paths in the current history window.").panel() }
            ForEach(m.syncRows){r in
                Button{m.growth("All");m.growthSearch=r.id;m.expandedPath=r.id}label:{
                    HStack{
                        Text(shortPath(r.id)).lineLimit(2).truncationMode(.middle)
                        Spacer()
                        MiniTrend(series:r.series)
                        Text(size(r.point.bytes)).frame(width:93,alignment:.trailing)
                        Text(r.delta.map(signedSize) ?? "Unknown").foregroundStyle(amber).frame(width:100,alignment:.trailing)
                    }.panel()
                }.buttonStyle(Press())
            }
        }
    }
}
