import AppKit
import SwiftUI

struct ProcessView:View {
    @ObservedObject var watch:ProcessWatch
    @ObservedObject var m:StateModel
    var filtered:[WorkspaceFolder] {
        watch.folders.filter{f in
            switch watch.filter {
            case "In use":return watch.label(f)=="In use"
            case "Review builds":return watch.label(f)=="Review builds"
            case "Unmatched":return watch.links[f.id]==nil
            default:return true
            }
        }
    }
    func reveal(_ path:String){
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath:path)])
    }
    var scope:some View {
        VStack(alignment:.leading,spacing:10){
            HStack{
                Text("/private/tmp/").font(.system(.body,design:.monospaced))
                TextField("Prefix",text:$watch.draft).textFieldStyle(.roundedBorder).frame(width:155)
                Text("*")
                Button("Watch"){watch.change(watch.draft)}.disabled(!safePrefix(watch.draft) || watch.checking || watch.analyzing)
                Spacer()
                Button(watch.enabled ? "Pause sampling":"Resume sampling"){watch.toggle()}.disabled(legacyRunning())
                Button{watch.poll()}label:{Image(systemName:"arrow.clockwise")}.disabled(watch.checking).help("Refresh process list")
            }
            HStack{
                Image(systemName:"circle.fill").font(.system(size:8)).foregroundStyle(watch.enabled ? sea:muted)
                Text(legacyRunning() ? "Close the older app to resume automatic sampling" : (watch.enabled ? "Sampling every 30 seconds and on folder changes":"Process sampling paused"))
                if watch.sampled != .distantPast { Text(watch.sampled,format:.dateTime.hour().minute().second()) }
                Spacer()
                if watch.checking || watch.analyzing {ProgressView().controlSize(.small)}
                Button("Capture events…"){watch.askTrace=true}
            }.font(.callout)
            Text("Open files and working directories show current users of a folder. Only a recorded folder creation event identifies its original process ID. Short jobs can finish between samples. New folders are checked against previously linked Codex sessions.").font(.caption).foregroundStyle(muted).fixedSize(horizontal:false,vertical:true)
        }.panel()
    }
    func badge(_ title:String,_ amount:String)->some View {
        VStack(alignment:.leading,spacing:5){Text(title).font(.caption.bold()).foregroundStyle(Color(rgb:0x75EACE));Text(amount).font(.system(size:22,weight:.semibold,design:.rounded)).lineLimit(1).minimumScaleFactor(0.75)}.frame(maxWidth:.infinity,alignment:.leading)
    }
    var summary:some View {
        let active=watch.folders.filter{watch.label($0)=="In use"}
        let candidates=watch.folders.filter{watch.label($0)=="Review builds"}.compactMap{watch.audits[$0.id]}
        let matches=watch.folders.filter{watch.links[$0.id] != nil}
        return HStack {
            badge("Codex links","\(matches.count) / \(watch.folders.count)")
            badge("In use","\(active.count) folders")
            badge("Review • cache",size(candidates.reduce(0){$0+$1.cache}))
            badge("Review • dependencies",size(candidates.reduce(0){$0+($1.lockfile && $1.manifest ? $1.dependencies:0)}))
        }.foregroundStyle(.white).padding(19).background(ink,in:RoundedRectangle(cornerRadius:15))
    }
    func entry(_ f:WorkspaceFolder)->some View {
        let label=watch.label(f),link=watch.links[f.id]
        return VStack(alignment:.leading,spacing:10){
            Button {watch.expanded=watch.expanded==f.id ? "":f.id}label:{
                HStack(spacing:11){
                    Image(systemName:watch.expanded==f.id ? "chevron.down":"chevron.right").frame(width:14)
                    Image(systemName:"folder.fill").foregroundStyle(accent)
                    VStack(alignment:.leading,spacing:3){
                        Text(f.name).font(.headline)
                        Text(link.map{"Codex  /  "+leaf($0.workspace)} ?? "Workspace unconfirmed").font(.caption).foregroundStyle(muted)
                    }.lineLimit(1)
                    Spacer()
                    Text(label).font(.caption.bold()).foregroundStyle(label=="In use" ? Color.orange:label=="Review builds" ? sea:muted)
                    Text(watch.audits[f.id].map{size($0.total)} ?? "—").frame(width:93,alignment:.trailing).monospacedDigit()
                }.contentShape(Rectangle())
            }.buttonStyle(.plain)
            if watch.expanded==f.id {detail(f)}
        }.panel(13)
    }
    @ViewBuilder func detail(_ f:WorkspaceFolder)->some View {
        let current=watch.live.hits[f.id] ?? []
        let history=watch.prior[f.id] ?? []
        Divider()
        HStack{
            Text("Created "+Date(timeIntervalSince1970:f.birth).formatted(date:.abbreviated,time:.standard)).font(.callout)
            Spacer()
            Button("Review folder"){m.start(f.path,then:.folder)}.disabled(m.running)
            Button("Finder"){reveal(f.path)}
        }
        if let link=watch.links[f.id] {
            VStack(alignment:.leading,spacing:6){
                heading("Codex evidence")
                Text(shortPath(link.workspace)).textSelection(.enabled).font(.callout.weight(.semibold))
                Text(link.title+" • "+link.time.formatted(date:.abbreviated,time:.standard)).foregroundStyle(muted)
                HStack{Text("Session  "+link.session).font(.system(.caption,design:.monospaced)).textSelection(.enabled);Spacer();Button("Project"){reveal(link.workspace)}}
            }.frame(maxWidth:.infinity,alignment:.leading).padding(12).background(accent.opacity(0.08),in:RoundedRectangle(cornerRadius:9))
        }
        let events=watch.records(f)
        if !events.isEmpty {
            heading("Captured events")
            ForEach(events.prefix(12),id:\.self){event in
                Text(event.action+" • "+leaf(event.executable)+" (\(event.pid)) • parent \(event.parent) • "+event.time.formatted()).font(.callout).textSelection(.enabled)
            }
        }
        heading("Open handles & working directories")
        if current.isEmpty {Text("No current match in the last visible sample. This alone cannot establish that a folder is safe to remove.").font(.callout).foregroundStyle(muted)}
        let hits=current.isEmpty ? Array(history.prefix(4)):current
        ForEach(hits,id:\.self){hit in
            VStack(alignment:.leading,spacing:3){
                Text(hit.chain).font(.system(.callout,design:.monospaced)).textSelection(.enabled)
                Text((current.isEmpty ? "Last seen • ":"")+hit.evidence+" • "+hit.time.formatted(date:.abbreviated,time:.standard)).foregroundStyle(muted).font(.caption)
            }.help(hit.executable)
        }
        if let audit=watch.audits[f.id] {
            Divider()
            heading("Cleanup review • "+audit.recorded.formatted())
            if watch.label(f)=="Review builds" {
                Text("No use detected recently. Quit any server or build first. Keep project sources, exports, databases and QA work.").font(.callout)
                if audit.cache>0 {candidate(f,".next/cache",audit.cache,"Next.js can regenerate this cache.")}
                if audit.dependencies>0 && audit.manifest && audit.lockfile {candidate(f,"node_modules",audit.dependencies,"Only if dependencies can be reinstalled and no local package edits are needed.")}
            }else{
                Label("Keep this folder. It is active, recent, unverified or has no reviewed build output.",systemImage:"lock").foregroundStyle(.orange).font(.callout)
                Text("Dependencies  "+size(audit.dependencies)+"     Next.js cache  "+size(audit.cache)).foregroundStyle(muted)
            }
        }
    }
    func candidate(_ f:WorkspaceFolder,_ name:String,_ bytes:Int64,_ note:String)->some View {
        HStack{
            VStack(alignment:.leading){Text(name+"  ·  "+size(bytes)).font(.headline);Text(note).font(.caption).foregroundStyle(muted)}
            Spacer()
            Button("Show in Finder"){reveal(f.path+"/"+name)}
        }
    }
    var body:some View {
        VStack(alignment:.leading,spacing:13){
            scope
            summary
            HStack {
                Picker("",selection:$watch.filter){ForEach(["All","In use","Review builds","Unmatched"],id:\.self){Text($0).tag($0)}}.labelsHidden().frame(width:146)
                Spacer()
                if watch.analyzing {Button("Stop"){watch.cancel?.stop()}}
                else {
                    Button("Match Codex…"){watch.askLogs=true}.disabled(watch.folders.isEmpty)
                    Button("Audit folders"){watch.analyze(logs:false)}.buttonStyle(.borderedProminent).disabled(watch.folders.isEmpty)
                }
            }
            if !watch.warning.isEmpty {Text(watch.warning).foregroundStyle(.orange)}
            if !watch.status.isEmpty {Text(watch.status).font(.callout).foregroundStyle(muted)}
            Text("Build suggestions require 24 quiet hours and a recent audit. Review folder opens a fresh scan. A manual Trash move checks contents and open handles again.").font(.caption).foregroundStyle(muted)
            if filtered.isEmpty {Text("No matching folders. Check your prefix or filter.").panel()}
            LazyVStack(spacing:9){ForEach(filtered){f in entry(f)}}
        }
        .alert("Check local Codex session records?",isPresented:$watch.askLogs){
            Button("Cancel",role:.cancel){}
            Button("Match locally"){watch.analyze(logs:true)}
        }message:{Text("Looks for matching tool commands within three minutes of creation. Saves the workspace, session ID, time and evidence type locally. No raw commands or messages are saved.")}
        .alert("Start an optional Terminal diagnostic?",isPresented:$watch.askTrace){
            Button("Cancel",role:.cancel){}
            Button("Open Terminal"){watch.startTrace()}
        }message:{Text("Apple eslogger requires admin authentication and Terminal Full Disk Access. Its system-wide creation, rename and close events pass through a local filter. Only matching process metadata for /private/tmp/"+watch.prefix+"* is saved. Press Control-C in Terminal to stop. This captures future events only.")}
    }
}
