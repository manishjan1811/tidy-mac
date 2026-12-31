import Foundation
import SwiftUI
import Darwin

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
