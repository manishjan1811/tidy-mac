import SwiftUI
import AppKit

final class ProcessWatch:ObservableObject {
    @Published var prefix=UserDefaults.standard.string(forKey:"tempPrefix") ?? "mj-pico"
    @Published var draft=""
    @Published var enabled=UserDefaults.standard.object(forKey:"watchProcesses") as? Bool ?? true
    @Published var folders=[WorkspaceFolder]()
    @Published var live=LiveSample()
    @Published var audits=[String:BuildAudit]()
    @Published var links=[String:LinkEvidence]()
    @Published var prior=[String:[PIDHit]]()
    @Published var events=[TraceEvent]()
    @Published var sampled=Date.distantPast
    @Published var checking=false
    @Published var analyzing=false
    @Published var status=""
    @Published var warning=""
    @Published var expanded=""
    @Published var filter="All"
    @Published var askTrace=false
    @Published var askLogs=false
    var timer:Timer?
    var source:DispatchSourceFileSystemObject?
    var cancel:ScanControl?
    private let fm=FileManager.default
    private let queue=DispatchQueue(label:"local.spacetrail.sampling",qos:.utility)
    private var lastNames=Set<String>()
    private var revision=0
    private var rechecked=Set<String>()
    private var lookupBusy=false
    private var liveValid:Bool {live.valid && Date().timeIntervalSince(sampled)<65}
    var traceURL:URL {storageBase.appendingPathComponent("trace-events.json")}
    init(){
        if !safePrefix(prefix){prefix="mj-pico"}
        draft=prefix
        audits=load("audits.json") ?? [:]
        links=load("links.json") ?? [:]
        prior=load("process-hits.json") ?? [:]
        events=load("trace-events.json") ?? []
        guard !AccessStatus.fixture else{return}
        // Let the first window paint before starting the first process listing.
        DispatchQueue.main.asyncAfter(deadline:.now()+0.55){[weak self] in
            guard let self,self.timer==nil else{return}
            if self.enabled && !legacyRunning(){self.resume()}
            else {
                self.folders=(try? WorkspaceFolder.list(self.prefix)) ?? []
                self.expanded=self.folders.first?.id ?? ""
            }
        }
    }
    func stopForQuit(){
        revision+=1;timer?.invalidate();timer=nil;source?.cancel();source=nil
        cancel?.stop()
    }
    func load<T:Decodable>(_ name:String)->T? {
        guard let d=try? Data(contentsOf:storageBase.appendingPathComponent(name)) else{return nil}
        return try? JSONDecoder().decode(T.self,from:d)
    }
    func save<T:Encodable>(_ state:T,_ name:String) {
        do{
            try fm.createDirectory(at:storageBase,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
            try JSONEncoder().encode(state).write(to:storageBase.appendingPathComponent(name),options:.atomic)
        }catch{warning="Could not save local monitoring data. "+error.localizedDescription}
    }
    func toggle(){
        enabled.toggle()
        UserDefaults.standard.set(enabled,forKey:"watchProcesses")
        if enabled && !legacyRunning() && ProcessInfo.processInfo.environment["TIDY_FIXTURES"] != "1" {resume()}
        else {timer?.invalidate();timer=nil;source?.cancel();source=nil;live=LiveSample();sampled = .distantPast;revision+=1}
    }
    func checkLegacy(){
        guard enabled else{return}
        if legacyRunning(){
            timer?.invalidate();timer=nil;source?.cancel();source=nil;live=LiveSample()
            warning="Sampling is paused while the older app runs."
        }else if timer==nil{resume()}
    }
    func resume(){
        timer=Timer.scheduledTimer(withTimeInterval:30,repeats:true){[weak self] _ in
            guard let self else{return}
            if ProcessInfo.processInfo.isLowPowerModeEnabled && Date().timeIntervalSince(self.sampled)<110{return}
            self.poll()
        }
        timer?.tolerance=4
        let fd=Darwin.open("/private/tmp",O_EVTONLY|O_CLOEXEC)
        if fd>=0 {
            let stream=DispatchSource.makeFileSystemObjectSource(fileDescriptor:fd,eventMask:[.write,.rename],queue:.main)
            stream.setEventHandler{[weak self] in
                guard let self,self.enabled,!self.checking else{return}
                let names=Set(((try? WorkspaceFolder.list(self.prefix)) ?? []).map(\.id))
                if names != self.lastNames {self.poll()}
            }
            stream.setCancelHandler{Darwin.close(fd)}
            stream.resume();source=stream
        }
        poll()
    }
    func change(_ text:String){
        guard safePrefix(text),!analyzing,!checking else{return}
        prefix=text;draft=text;filter="All";expanded="";live=LiveSample();status=""
        UserDefaults.standard.set(text,forKey:"tempPrefix")
        folders=(try? WorkspaceFolder.list(prefix)) ?? []
        poll()
    }
    func poll(){
        guard !checking else{return}
        checking=true
        let value=prefix,revision=self.revision
        queue.async {
            do {
                let current=try WorkspaceFolder.list(value)
                let data=current.isEmpty ? LiveSample(hits:[:],valid:true,note:""):LiveSample.capture(current)
                DispatchQueue.main.async{
                    self.checking=false
                    guard revision==self.revision else{return}
                    if self.sampled == .distantPast && self.expanded.isEmpty {self.expanded=current.first?.id ?? ""}
                    self.folders=current;self.lastNames=Set(current.map(\.id))
                    self.followNew(current)
                    self.live=data;self.sampled=Date()
                    self.events=self.load("trace-events.json") ?? []
                    self.warning=data.note
                    let cutoff=Date().addingTimeInterval(-7*86400)
                    var keep=self.prior.compactMapValues{hits->[PIDHit]? in
                        let valid=hits.filter{$0.time>cutoff};return valid.isEmpty ? nil:valid
                    }
                    for (key,hits) in data.hits{
                        let ids=Set(hits.map(\.pid))
                        keep[key]=Array((hits+(keep[key] ?? []).filter{!ids.contains($0.pid)}).prefix(35))
                    }
                    if keep != self.prior {self.prior=keep;self.save(keep,"process-hits.json")}
                }
            }catch{DispatchQueue.main.async{self.warning=error.localizedDescription;self.checking=false;self.live=LiveSample()}}
        }
    }
    // For newly observed builds only, recheck sessions previously associated
    // with this prefix. Searching other sessions requires Match Codex.
    private func followNew(_ current:[WorkspaceFolder]){
        guard enabled,!analyzing,!lookupBusy else{return}
        let known=Set(current.compactMap{links[$0.id]?.session})
        guard !known.isEmpty else{return}
        let recent=current.filter{f in
            let age=Date().timeIntervalSince1970-f.birth
            return age>=15 && age<1800 && links[f.id]==nil && !rechecked.contains(f.id)
        }
        guard !recent.isEmpty else{return}
        lookupBusy=true
        let target=prefix
        let epoch=revision
        rechecked.formUnion(recent.map(\.id))
        DispatchQueue.global(qos:.utility).async{
            var related=SessionLinks()
            related.search(recent,prefix:target,base:URL(fileURLWithPath:home+"/.codex/sessions"),only:known)
            let hits=related.links
            DispatchQueue.main.async{
                self.lookupBusy=false
                guard epoch==self.revision, self.prefix==target,!hits.isEmpty else{return}
                self.links.merge(hits){old,_ in old}
                self.save(self.links,"links.json")
            }
        }
    }
    func analyze(logs:Bool){
        guard !analyzing else{return}
        let current=folders,value=prefix,c=ScanControl()
        analyzing=true;cancel=c
        status=logs ? "Checking local tool records…":"Inspecting generated folders…"
        DispatchQueue.global(qos:.utility).async{
            var trace=SessionLinks(),measured=[String:BuildAudit]()
            if logs {
                trace.search(current,prefix:value,base:URL(fileURLWithPath:home+"/.codex/sessions"),stop:{c.cancelled})
            }else{
                for (index,f) in current.enumerated(){
                    if c.cancelled {break}
                    DispatchQueue.main.async { self.status="Checking \(index+1) of \(current.count) • "+f.name }
                    measured[f.id]=BuildAudit.inspect(f,c)
                }
            }
            let links=trace.links,failures=trace.failed,report=measured
            DispatchQueue.main.async{
                self.analyzing=false;self.cancel=nil
                guard !c.cancelled else{self.status="Stopped. Previous results retained.";return}
                if logs {
                    self.links.merge(links){_,new in new}
                    self.save(self.links,"links.json")
                    self.status="\(links.count) command matches • \(failures) logs unreadable. Only tool calls near folder creation qualify."
                }else{
                    for f in current {self.audits[f.id]=report[f.id]}
                    self.save(self.audits,"audits.json")
                    self.status="\(report.count) folders checked. Review candidates after jobs finish."
                }
                self.poll()
            }
        }
    }
    func records(_ f:WorkspaceFolder)->[TraceEvent] {
        events.filter{$0.folderID==f.id && Date().timeIntervalSince($0.time)<604800}.sorted{$0.time>$1.time}
    }
    func label(_ f:WorkspaceFolder)->String {
        if live.hits[f.id] != nil && liveValid {return "In use"}
        if !liveValid {return "Check processes"}
        let recent=prior[f.id]?.contains{Date().timeIntervalSince($0.time)<86400}==true || records(f).contains{Date().timeIntervalSince($0.time)<86400}
        if recent {return "Recent use"}
        guard let audit=audits[f.id] else{return "Needs audit"}
        if audit.partial {return "Partial"}
        if Date().timeIntervalSince(audit.recorded)>3600 {return "Refresh audit"}
        if audit.eligible(now:Date(),active:false,recent:recent,valid:liveValid) {return "Review builds"}
        return "Keep"
    }
    func startTrace(){
        guard safePrefix(prefix),let script=Bundle.main.url(forResource:"Trace",withExtension:"command") else{return}
        do{
            try fm.createDirectory(at:storageBase,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
            try prefix.write(to:storageBase.appendingPathComponent("trace-prefix.txt"),atomically:true,encoding:.utf8)
            if !NSWorkspace.shared.open(script){warning="Could not open the Terminal diagnostic."}
        }catch{warning=error.localizedDescription}
    }
}
