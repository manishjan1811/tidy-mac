import Foundation
import SwiftUI
import Darwin

struct RecentIndex:Codable,Identifiable {
    let root:String
    let time:Date
    let total:Int64
    let count:Int
    let gaps:Int
    var patch:Bool?=nil
    var tracking:Bool?=nil
    var report:RefreshSummary?=nil
    static func delta(_ mac:Bool)->URL { folder.appendingPathComponent(mac ? "Mac.delta.gz":"Folder.delta.gz") }
    var id:String {root}
    var label:String {root==dataRoot ? "Mac data":leaf(root)}
    static var folder:URL {storageBase.appendingPathComponent("Last scans",isDirectory:true)}
    static func file(_ mac:Bool)->URL{folder.appendingPathComponent(mac ? "Mac.gz":"Folder.gz")}
    static func manifest(_ mac:Bool)->URL{folder.appendingPathComponent(mac ? "Mac.json":"Folder.json")}
    var url:URL{Self.file(root==dataRoot)}
    var diskBytes:Int64 {
        let files = patch==true ? [url,Self.delta(root==dataRoot)]:[url]
        return files.reduce(Int64(0)){sum,item in
            sum+(((try? FileManager.default.attributesOfItem(atPath:item.path)[.size]) as? NSNumber)?.int64Value ?? 0)
        }
    }
    static func list()->[RecentIndex] {
        [true,false].compactMap{mac->RecentIndex? in
            guard let data=try? Data(contentsOf:manifest(mac)),let s=try? JSONDecoder().decode(Self.self,from:data),
                  mac==(s.root==dataRoot),s.root.hasPrefix("/"),s.diskBytes>0 else{return nil}
            return s
        }.sorted{$0.time>$1.time}
    }
    static func save(_ storage:Storage,at date:Date,report:RefreshSummary?=nil)throws{
        guard storage.nodes[0].issue==0,storage.nodes[0].dir,!storage.nodes[0].cloud else{throw CocoaError(.fileReadNoPermission)}
        let fm=FileManager.default
        try fm.createDirectory(at:folder,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        var st=stat()
        guard lstat(folder.path,&st)==0,(st.st_mode&S_IFMT)==S_IFDIR,st.st_uid==getuid(),st.st_mode&0o077==0 else{throw CocoaError(.fileWriteNoPermission)}
        let free=Drive(folder.path,"cache").free
        guard free>max(600_000_000,Int64(storage.count)*100+300_000_000) else{throw CocoaError(.fileWriteOutOfSpace)}
        let patchURL=delta(storage.root==dataRoot)
        var record=Self(root:storage.root,time:date,total:storage.nodes[0].bytes,count:storage.count,gaps:storage.issues,tracking:storage.tracked,report:report)
        let usePatch=st_save_patch(storage.raw,record.url.path,patchURL.path,storage.root,Int64(date.timeIntervalSince1970))
        record.patch=usePatch
        if !usePatch {
            guard storage.writeSnapshot(record.url,at:date) else{throw CocoaError(.fileWriteUnknown)}
        }
        try JSONEncoder().encode(record).write(to:manifest(storage.root==dataRoot),options:.atomic)
        if !usePatch && fm.fileExists(atPath:patchURL.path) {try? fm.removeItem(at:patchURL)}
        var dir=folder,values=URLResourceValues()
        values.isExcludedFromBackup=true
        try? dir.setResourceValues(values)
    }
    func read(_ control:ScanControl)->Storage? {
        guard let s=Storage(root,control,cache:url,patch:patch==true ? Self.delta(root==dataRoot):nil),s.count==count,s.nodes[0].bytes==total,
              Int64(time.timeIntervalSince1970)==Int64(s.date.timeIntervalSince1970) else{return nil}
        return s
    }
}

extension StateModel {
    func loadLast(){
        guard cacheOn,ProcessInfo.processInfo.environment["TIDY_FIXTURES"] != "1" else{return}
        let path=UserDefaults.standard.string(forKey:"foregroundRoot")
        if let slot=recents.first(where:{$0.root==path}) ?? recents.first {restore(slot,automatic:true)}
    }
    func restore(_ slot:RecentIndex,automatic:Bool=false,open page:Page = .dashboard){
        guard !running,!savingIndex,selected==nil else{return}
        if !automatic,storage?.root==slot.root,let lastScan,abs(lastScan.timeIntervalSince(slot.time))<1.1{
            go(page);return
        }
        restoring=true;cacheWarning=""
        let control=ScanControl(),pinned=pins
        restoreControl=control
        indexQueue.async{
            let s=slot.read(control)
            DispatchQueue.main.async{
                guard self.restoreControl===control,!control.cancelled else{return}
                guard let s else{
                    self.restoring=false;self.restoreControl=nil
                    self.cacheWarning="Saved scan unavailable. Check the drive or rescan the location."
                    if automatic,let fallback=self.recents.first(where:{$0.root==dataRoot}),slot.root != dataRoot{self.restore(fallback,automatic:true)}
                    return
                }
                self.queryControl?.stop();self.queryControl=nil
                self.dismissPreview();self.focusRow=nil
                self.rows=[];self.offset=0;self.trail=[];self.analysis=nil;self.busy=false
                self.duplicateCheck=nil;self.duplicateStatus="";self.protectedCopy=[:];self.moved=[]
                self.disk=Drive(slot.root,slot.label);self.change=nil
                self.storage=s;self.lastScan=slot.time;self.refreshSummary=slot.report;self.restoring=false
                self.enriching=true
                UserDefaults.standard.set(slot.root,forKey:"foregroundRoot")
                self.navigate(automatic ? self.req:Request(page:page),remember:false)
            }
            guard let s,!control.cancelled else{return}
            let insights=Insights(s,pins:pinned)
            DispatchQueue.main.async{
                guard self.restoreControl===control,self.storage===s else{return}
                self.enriching=false;self.analysis=insights;self.restoreControl=nil
                if [Page.renders,.dev,.remnants].contains(self.req.page) {self.navigate(self.req,remember:false)}
            }
        }
    }
    func remember(_ s:Storage,_ time:Date,foreground:Bool,report:RefreshSummary?=nil){
        guard cacheOn,s.nodes[0].issue==0 else{return}
        savingIndex=true
        if foreground {UserDefaults.standard.set(s.root,forKey:"foregroundRoot")}
        indexQueue.async{
            var issue=""
            do{try RecentIndex.save(s,at:time,report:report)}catch{issue="Couldn’t save this scan. "+error.localizedDescription}
            let warning=issue
            DispatchQueue.main.async {
                self.recents=RecentIndex.list();self.savingIndex=false;self.cacheWarning=warning
            }
        }
    }
    func clearSavedIndexes(){
        guard !savingIndex,!restoring else{return}
        do{
            let fm=FileManager.default
            for slot in [true,false] {
                for url in [RecentIndex.file(slot),RecentIndex.delta(slot),RecentIndex.manifest(slot)] where fm.fileExists(atPath:url.path) {
                    try fm.removeItem(at:url)
                }
            }
            recents=[];cacheWarning=""
            UserDefaults.standard.removeObject(forKey:"foregroundRoot")
        }catch{cacheWarning=error.localizedDescription}
    }
}

struct RecentScans:View {
    @ObservedObject var m:StateModel
    var body:some View {
        VStack(alignment:.leading,spacing:16){
            HStack(spacing:13) {
                Image(systemName:"clock.arrow.circlepath").font(.title).foregroundStyle(mint)
                VStack(alignment:.leading,spacing:4){
                    Text("Resume without scanning").font(.headline)
                    Text("Saved file names and sizes reflect the time shown. Refresh to see changes.").foregroundStyle(muted)
                }
                Spacer()
                Button("Update Mac"){m.start(dataRoot,then:.dashboard)}.disabled(m.running || m.savingIndex)
            }.panel()
            if let summary=m.lastRefresh {
                VStack(alignment:.leading,spacing:6){
                    heading("Last check  ·  "+summary.date.formatted())
                    Text(summary.label).font(.headline)
                    Text(shortPath(summary.root)).lineLimit(2).foregroundStyle(muted)
                    if summary.reused>0 {Text("\(summary.events.formatted()) journal events  ·  \(summary.directories.formatted()) folders listed").font(.callout).foregroundStyle(muted)}
                }.frame(maxWidth:.infinity,alignment:.leading).panel()
            }
            if m.savingIndex || m.restoring {HStack{ProgressView().controlSize(.small);Text(m.restoring ? "Opening saved scan…":"Saving the file index…")}}
            if !m.cacheWarning.isEmpty {Text(m.cacheWarning).foregroundStyle(amber)}
            if m.recents.isEmpty {Text("Complete one scan to save a browsable result. Previous growth reports are always available in Activity.").foregroundStyle(muted)}
            ForEach(m.recents){slot in
                VStack(alignment:.leading,spacing:10) {
                    HStack {
                        Jewel(hub:slot.root==dataRoot ? .home:.files,edge:48)
                        VStack(alignment:.leading,spacing:4){
                            Text(slot.label).font(.title3.weight(.semibold))
                            Text(shortPath(slot.root)).lineLimit(2).foregroundStyle(muted).textSelection(.enabled)
                        }
                        Spacer()
                        Text(slot.time.formatted()).foregroundStyle(muted)
                    }
                    Divider()
                    Text(size(slot.total)+" indexed   ·   "+countText(slot.count)+" entries   ·   "+countText(slot.gaps)+" recorded codes").monospacedDigit()
                    if let report=slot.report {
                        Text(report.label).font(.callout.weight(.medium)).foregroundStyle(mint)
                        if let why=report.reason {Text(why).font(.caption).foregroundStyle(amber)}
                    }else if slot.tracking != true {Text("One full scan starts change tracking for this older index.").foregroundStyle(amber)}
                    HStack{
                        Button("Open results"){m.restore(slot)}
                        Button("Largest files"){m.restore(slot,open:.big)}
                        Button("Explorer"){m.restore(slot,open:.folder)}
                        Spacer()
                        Button("Update changes"){m.start(slot.root,then:.dashboard)}
                        Button("Full scan"){m.start(slot.root,then:.dashboard,force:true)}
                    }.disabled(m.running || m.savingIndex)
                }.panel(19)
            }
            VStack(alignment:.leading,spacing:12){
                Toggle("Remember the last Mac scan and one folder or drive",isOn:$m.cacheOn)
                    .onChange(of:m.cacheOn){_,v in UserDefaults.standard.set(v,forKey:"restoreResults")}
                    .disabled(m.savingIndex || m.restoring)
                Text("Only a compressed metadata index is stored locally. File contents and previews are excluded. Turning this off stops automatic loading and saving.").font(.callout).foregroundStyle(muted)
                HStack{
                    Text("Index storage  "+size(m.recents.reduce(0){$0+$1.diskBytes})).foregroundStyle(muted)
                    Spacer()
                    Button("Clear saved indexes…"){m.askClear=true}.disabled(m.savingIndex || m.restoring || m.recents.isEmpty)
                }
                Button("Growth history and monitoring"){m.go(.monitor)}.buttonStyle(.link)
            }.panel()
        }.alert("Clear Tidy’s saved indexes?",isPresented:$m.askClear){
            Button("Cancel",role:.cancel){}
            Button("Clear indexes",role:.destructive){m.clearSavedIndexes()}
        }message:{Text("Your original files, open results, protected paths and weekly history will stay intact.")}
    }
}
