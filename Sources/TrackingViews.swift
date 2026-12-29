import SwiftUI
import AppKit

func sourceTitle(_ p:Point)->String {
    switch p.label {
    case "com.docker.docker":return "Docker Desktop"
    case "group.net.whatsapp.WhatsApp.shared":return "WhatsApp"
    case ".codex":return "Codex"
    case ".npm":return "npm"
    case "T":return p.group=="Temp" ? "User temp":"T"
    case "tmp":return p.path=="/private/tmp" ? "Shared temp":p.label
    default:return p.label
    }
}
struct MenuControls:View {
    @ObservedObject var m:StateModel
    @Environment(\.openWindow) var openWindow
    func show(_ page:Page){
        NSApp.activate(ignoringOtherApps:true)
        openWindow(id:"main")
        if !m.scanning {m.go(page)}
    }
    var body:some View {
        Text(size(m.free)+" free on Mac")
        if m.free<Int64(m.warningGB)*1_000_000_000 {Text("Low storage • below \(m.warningGB) GB")}
        if let row=m.comparison.lines.first(where:{($0.delta ?? 0)>0 && ["Apps","Projects","Temp","Codex"].contains($0.point.group)}){
            Text(sourceTitle(row.point)+"  "+signedSize(row.delta!))
        }
        Divider()
        Button("Saved scans"){show(.recent)}
        Button("Open Tidy"){show(.home)}
        Button("Review list"){show(.review)}
        Button("All tools"){show(.tools)}
        Button("Review growth"){show(.growth)}
        Button("Temp processes"){show(.processes)}
        Button("Monitoring settings"){show(.monitor)}
        if m.running {Text("Working…")}
        else {Button("Update Mac data"){show(.home);m.start(dataRoot)}}
        Divider()
        Button("Quit Tidy"){NSApplication.shared.terminate(nil)}.keyboardShortcut("q")
    }
}
struct GrowthLink:View {
    @ObservedObject var m:StateModel
    var body:some View {
        let lead=m.comparison.lines.first(where:{ ($0.delta ?? 0)>0 && ["Apps","Projects","Temp","Codex"].contains($0.point.group) })
        Button {m.go(.growth)} label:{
            HStack(spacing:13){
                Image(systemName:"chart.line.uptrend.xyaxis").font(.title2).foregroundStyle(sea)
                VStack(alignment:.leading,spacing:4) {
                    Text("Mac growth  ·  \(m.comparison.samples.count) measurements").font(.headline)
                    Text(lead.map{sourceTitle($0.point)+" grew "+size($0.delta ?? 0)+" during this comparison."} ?? "Compare tracked projects, apps and temporary folders.").foregroundStyle(muted).lineLimit(1)
                }
                Spacer()
                Text("Review growth").foregroundStyle(accent)
                Image(systemName:"chevron.right").foregroundStyle(muted)
            }.frame(maxWidth:.infinity).panel()
        }.buttonStyle(.plain)
    }
}
struct MiniTrend:View {
    let series:[Int64?]
    var body:some View {
        let data=series.compactMap{$0},low=data.min() ?? 0,high=data.max() ?? 0
        Canvas{ctx,sz in
            var last:CGPoint?
            for (i,v) in series.enumerated(){
                guard let v else{last=nil;continue}
                let x=3+CGFloat(i)*(sz.width-6)/CGFloat(max(1,series.count-1))
                let y=high==low ? sz.height/2 : 3+(sz.height-6)*CGFloat(high-v)/CGFloat(high-low)
                let point=CGPoint(x:x,y:y)
                if let last {
                    var line=Path()
                    line.move(to:last);line.addLine(to:point)
                    ctx.stroke(line,with:.color(accent),lineWidth:1.6)
                }
                if series.count<12 || i==series.count-1{ctx.fill(Path(ellipseIn:CGRect(x:x-2.3,y:y-2.3,width:4.6,height:4.6)),with:.color(accent))}
                last=point
            }
        }.frame(width:75,height:26)
    }
}
struct GrowthView:View {
    @ObservedObject var m:StateModel
    let scopes=["All","Projects","Apps","Codex","Temp","Temp patterns","Editing","Developer","Folders","Pinned"]
    var rows:[GrowthLine] {
        var values=m.comparison.lines.filter{r in
            (m.group=="All" || (m.group=="Pinned" ? m.pins.contains(r.id) : r.point.group==m.group)) &&
            (m.growthSearch.isEmpty || r.id.localizedCaseInsensitiveContains(m.growthSearch) || sourceTitle(r.point).localizedCaseInsensitiveContains(m.growthSearch))
        }
        if m.growthSort=="Repeat growth" {values.sort{a,b in a.hits==b.hits ? a.gain>b.gain:a.hits>b.hits}}
        if m.growthSort=="Current size" {values.sort{$0.point.bytes>$1.point.bytes}}
        if m.growthSort=="First seen" {values=values.filter{!$0.point.partial && $0.delta==nil}.sorted{$0.point.bytes>$1.point.bytes}}
        return values
    }
    func metric(_ name:String,_ value:String)->some View {
        VStack(alignment:.leading,spacing:4){Text(name).foregroundStyle(mint).font(.caption.weight(.semibold));Text(value).font(.system(size:22,weight:.semibold,design:.rounded)).lineLimit(1).minimumScaleFactor(0.7)}.frame(maxWidth:.infinity,alignment:.leading)
    }
    func summary(_ start:Sample,_ end:Sample)->some View {
        VStack(alignment:.leading,spacing:14) {
            HStack{
                Text("\(m.comparison.samples.count) MAC MEASUREMENTS").font(.caption.bold()).tracking(1.2)
                Spacer()
                Text(start.date.formatted(date:.abbreviated,time:.shortened)+"  →  "+end.date.formatted(date:.abbreviated,time:.shortened)).font(.caption)
            }
            HStack(spacing:16) {
                metric("Visible file change",start.id==end.id ? "Baseline":signedSize(end.total-start.total))
                metric("Free space change",start.id==end.id ? "Baseline":signedSize(end.free-start.free))
                metric("Grew 2+ times",String(m.comparison.lines.filter{$0.hits>=2}.count)+" paths")
            }
            if start.errors != end.errors {Label("Read errors changed from \(start.errors) to \(end.errors). Coverage can affect the comparison.",systemImage:"exclamationmark.triangle").foregroundStyle(.orange).font(.caption)}
        }.panel(20)
    }
    func row(_ line:GrowthLine)->some View {
        HStack(spacing:12){
            Button{m.expandedPath = m.expandedPath==line.id ? nil:line.id}label:{
                HStack(spacing:12){
                    VStack(alignment:.leading,spacing:5){
                        HStack{
                            Text(sourceTitle(line.point)).font(.headline).lineLimit(1).truncationMode(.middle)
                            Text(line.point.group).font(.caption2.weight(.semibold)).foregroundStyle(accent)
                        }
                        Text(shortPath(line.id)).font(.caption).foregroundStyle(muted).lineLimit(1).truncationMode(.middle)
                    }.frame(maxWidth:.infinity,alignment:.leading)
                    MiniTrend(series:line.series)
                    Text(size(line.point.bytes)).frame(width:85,alignment:.trailing)
                    Text(line.delta.map(signedSize) ?? (line.point.partial ? "Partial":"No baseline"))
                        .fontWeight(.semibold).foregroundStyle((line.delta ?? 0)>0 ? Color.orange:(line.delta ?? 0)<0 ? sea:muted)
                        .frame(width:94,alignment:.trailing)
                    VStack(alignment:.trailing,spacing:3){
                        Text("\(line.hits)×").fontWeight(.medium)
                        Text("+"+size(line.gain)).foregroundStyle(muted).font(.caption)
                    }.frame(width:82,alignment:.trailing)
                }.contentShape(Rectangle())
            }.buttonStyle(.plain).help(line.id+"\n"+zip(m.comparison.samples,line.series).suffix(10).map{$0.0.date.formatted()+"   "+($0.1.map(size) ?? "Unavailable")}.joined(separator:"\n"))
            Button{m.pin(line.id)}label:{Image(systemName:m.pins.contains(line.id) ? "pin.fill":"pin")}.buttonStyle(.borderless).disabled(line.point.group=="Temp patterns").help("Track in Pinned")
        }.padding(.vertical,9).monospacedDigit()
    }
    func detail(_ line:GrowthLine)->some View {
        VStack(alignment:.leading,spacing:8){
            HStack{
                Text(shortPath(line.id)).textSelection(.enabled).font(.callout)
                Spacer()
                if line.point.group=="Temp patterns",safePrefix(String(line.point.label.dropLast())) {
                    Button("Process evidence"){m.watch.change(String(line.point.label.dropLast()));m.go(.processes)}.disabled(m.watch.analyzing || m.watch.checking)
                }
                Button(line.point.group=="Temp patterns" ? "Show folders":m.analysis?.tracks[line.id] != nil ? "Explore":"Show in Finder"){m.showPoint(line.point)}
            }
            if line.point.group=="Temp patterns" {FamilyDetails(m:m,watch:m.watch,line:line)}
            let highest=line.series.compactMap{$0}.max() ?? 1
            ForEach(line.series.indices.suffix(12),id:\.self){j in
                HStack(spacing:12){
                    Text(m.comparison.samples[j].date.formatted(date:.abbreviated,time:.shortened)).frame(width:185,alignment:.leading)
                    Meter(ratio:Double(line.series[j] ?? 0)/Double(max(1,highest)))
                    Text(line.series[j].map(size) ?? "Unavailable").frame(width:88,alignment:.trailing)
                    if j>0,let a=line.series[j-1],let b=line.series[j] {
                        Text(signedSize(b-a)).frame(width:95,alignment:.trailing).foregroundStyle(b>a ? Color.orange:sea)
                    }else{Text("—").frame(width:95,alignment:.trailing)}
                }.font(.caption.monospacedDigit())
            }
        }.padding(13).background(accent.opacity(0.06),in:RoundedRectangle(cornerRadius:10))
    }
    var body:some View {
        let items=rows
        VStack(alignment:.leading,spacing:14){
            HStack {
                Picker("Period",selection:Binding(get:{m.days},set:{m.days=$0;m.refreshGrowth()})){
                    Text("Last scan").tag(0);Text("24 hours").tag(1);Text("7 days").tag(7);Text("30 days").tag(30)
                }.pickerStyle(.segmented).labelsHidden().frame(maxWidth:410)
                Spacer()
                Button("Monitor"){m.go(.monitor)}
                Button("Measure Mac"){m.start(dataRoot)}.buttonStyle(.borderedProminent).disabled(m.running)
            }
            if let first=m.comparison.samples.first,let last=m.comparison.samples.last {
                summary(first,last)
                if first.date==last.date {Label("One reading in this period. Measure again after a work session to calculate growth.",systemImage:"info.circle").foregroundStyle(muted)}
                Text("Click a row to see readings and explore the path. App names come from folder locations. Nested paths overlap. Repeat counts increases of at least 1 MB. The smaller number sums all increases, including growth later cleaned up.").font(.callout).foregroundStyle(muted).fixedSize(horizontal:false,vertical:true)
                HStack{
                    TextField("Search projects, apps or paths",text:$m.growthSearch).textFieldStyle(.roundedBorder)
                    Picker("",selection:$m.group){ForEach(scopes,id:\.self){Text($0).tag($0)}}.labelsHidden().frame(width:130)
                    Picker("",selection:$m.growthSort){ForEach(["Net growth","Repeat growth","Current size","First seen"],id:\.self){Text($0).tag($0)}}.labelsHidden().frame(width:145)
                }
                HStack(spacing:12){
                    ForEach(["All","Projects","Apps","Codex","Temp","Temp patterns"],id:\.self){ key in
                        Button(key){m.group=key;m.growthSearch="";m.growthLimit=50}.buttonStyle(.borderless).fontWeight(key==m.group ? .bold:.regular)
                    }
                    Spacer()
                }
                if m.group=="Temp patterns" {Text("Groups similarly named tracked temp folders. Click a pattern to see its members. Different apps can use the same prefix.").foregroundStyle(muted).font(.caption)}
                VStack(spacing:0){
                    HStack(spacing:12){
                        heading("Location  /  \(items.count)");Spacer()
                        heading("Trend").frame(width:75)
                        heading("On disk").frame(width:85,alignment:.trailing)
                        heading("Net").frame(width:94,alignment:.trailing)
                        heading("Repeat").frame(width:82,alignment:.trailing)
                        Spacer().frame(width:15)
                    }.padding(.bottom,8)
                    Divider()
                    if items.isEmpty {Text("No tracked locations match these filters.").foregroundStyle(muted).padding()}
                    LazyVStack(spacing:0){ForEach(items.prefix(m.growthLimit)){line in row(line);if m.expandedPath==line.id {detail(line)};Divider().opacity(0.55)}}
                    if m.growthLimit<items.count {Button("Show 50 more"){m.growthLimit+=50}.padding(.top,10)}
                }.panel()
                Text("First seen means a comparable starting value is missing. Hover for readings. Expand a row for up to 12 recent measurements.").font(.caption).foregroundStyle(muted)
            }else{
                Text("Measure Mac data to establish your baseline. Folder-only scans stay separate from Mac history.").panel()
            }
        }
    }
}
struct MonitorView:View {
    @AppStorage("ambientLight") var ambientLight=true
    @AppStorage("motionAllowed") var motionAllowed=true
    @AppStorage("pauseOnLowPower") var pauseOnLowPower=true
    @ObservedObject var m:StateModel
    var body:some View {
        VStack(alignment:.leading,spacing:16){
            HStack{
                Image(systemName:"internaldrive").font(.largeTitle).foregroundStyle(m.free<Int64(m.warningGB)*1_000_000_000 ? Color.orange:sea)
                VStack(alignment:.leading,spacing:5){
                    Text(size(m.free)+" free").font(.title.bold())
                    Text("The menu bar checks free space every minute while Tidy is running.").foregroundStyle(muted)
                }
                Spacer()
                Button("Measure now"){m.start(dataRoot)}.disabled(m.running)
            }.panel()
            VStack(alignment:.leading,spacing:14){
                SettingsLink{Label("Appearance · "+(m.classic ? "Classic (6.0)":"Light review (6.1)"),systemImage:"paintpalette")}
                HStack{Text("Power & performance").font(.title3.bold());Spacer();Button("Permissions…"){m.permissions()}}
                Toggle("Animate section entrances and follow the pointer",isOn:$motionAllowed)
                Toggle("Animate button glow, overview lighting and snow",isOn:$ambientLight).disabled(!motionAllowed)
                    .help("Also controls the moving glow around Scan and Results.")
                Toggle("Pause automatic scans in Low Power Mode",isOn:$pauseOnLowPower)
                Text("Artwork on all eight main sections follows the pointer and rests when you stop. Artwork stays still during scans, with Reduce Motion, in Low Power Mode or under high thermal load.").font(.callout).foregroundStyle(muted)
                Divider()
                Text("Automatic Mac measurements").font(.title3.bold())
                Toggle("Update changed locations using the macOS file journal",isOn:$m.incremental)
                    .onChange(of:m.incremental){_,v in UserDefaults.standard.set(v,forKey:"incremental52")}
                Text("⌘R checks changes since the last scan. ⇧⌘R forces a full scan. Keep Saved scans enabled to resume after restarting. Run a full scan after changing access permissions.").foregroundStyle(muted).font(.callout)
                if let report=m.lastRefresh {Text(report.label).font(.callout).foregroundStyle(mint)}
                Picker("Measure while open",selection:Binding(get:{m.interval},set:{m.interval=$0;UserDefaults.standard.set($0,forKey:"hours")})){
                    Text("Manual only").tag(0)
                    ForEach([1,3,6,12,24],id:\.self){interval in Text("Every \(interval) h").tag(interval)}
                }.frame(maxWidth:350)
                Text("A scheduled scan runs in the background and leaves Explorer unchanged. Close the window to keep monitoring in the menu bar. Quit to stop.").font(.callout).foregroundStyle(muted)
                Divider()
                HStack{
                    Text("Low space alert")
                    Picker("",selection:Binding(get:{m.warningGB},set:{m.warningGB=$0;UserDefaults.standard.set($0,forKey:"warningGB");m.checkSpace()})){
                        ForEach([10,20,30,50,100],id:\.self){n in Text("Below \(n) GB").tag(n)}
                    }.labelsHidden().frame(width:145)
                    Spacer()
                    Button(m.alerts ? "Disable notifications":"Enable notifications"){m.toggleAlerts()}
                }
                Text("Opt in for a macOS notification when space is low. Repeats at most once a day while below the threshold.").foregroundStyle(muted).font(.caption)
            }.panel()
            VStack(alignment:.leading,spacing:12){
                HStack{
                    Text("Weekly reports").font(.title3.bold());Spacer()
                    if let u=m.reportURL {Button("Latest report"){NSWorkspace.shared.open(u)};Button("All reports"){NSWorkspace.shared.open(Journal().reports)}}
                }
                Text("Each Mac scan updates this week’s local text report. History keeps up to 90 recent measurements plus daily samples for eight weeks. Weekly reports remain in Application Support.").foregroundStyle(muted)
                if m.history.isEmpty {Text("Your first Mac scan starts the report.")}
                ForEach(m.history.suffix(8).reversed()){sample in
                    HStack{
                        Text(sample.date.formatted());Spacer()
                        Text(size(sample.total)+" scanned").monospacedDigit()
                        Text(size(sample.free)+" free").frame(width:120,alignment:.trailing)
                        Text("\(sample.errors) errors").frame(width:100,alignment:.trailing).foregroundStyle(muted)
                    }.font(.callout)
                }
            }.panel()
            if !m.autoError.isEmpty {Text(m.autoError).foregroundStyle(.orange)}
        }
    }
}
