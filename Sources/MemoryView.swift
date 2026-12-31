import SwiftUI
import AppKit

struct MemoryView:View {
    @ObservedObject var m:StateModel
    @ObservedObject private var monitor=MemoryMonitor.shared
    @ObservedObject private var preferences=MeterPreferences.shared
    @AppStorage("idleRelease75") private var idleRelease=true
    private func amount(_ n:UInt64)->String {MemoryStats.format(n)}

    var body:some View {
        VStack(alignment:.leading,spacing:16) {
            HStack {
                Label("Memory on this Mac",systemImage:"memorychip").font(.title3.bold())
                Spacer()
                if let date=monitor.updated {
                    Text("Snapshot · "+date.formatted(date:.abbreviated,time:.standard)).foregroundStyle(muted).monospacedDigit()
                }
                Button(monitor.updated == nil ? "Scan RAM":"Scan again"){monitor.scan()}.buttonStyle(.borderedProminent)
            }
            if monitor.updated == nil {
                VStack(spacing:14) {
                    Image(systemName:"memorychip").font(.system(size:46)).foregroundStyle(lilac)
                    Text("Check RAM when you need it").font(.title2.bold())
                    Text("Scan once to see memory pressure, swap and running apps. Your results stay fixed until you scan again.").multilineTextAlignment(.center).foregroundStyle(muted)
                        .frame(maxWidth:420)
                    Button("Scan RAM now"){monitor.scan()}.controlSize(.large)
                }.padding(.vertical,48).frame(maxWidth:.infinity).panel()
            } else {
                if let stats=monitor.stats {
                    summary(stats)
                    breakdown(stats)
                } else {Text("Memory readings unavailable. Scan again.").foregroundStyle(muted)}
                controls
                applications
            }
        }
        .alert("Release Tidy’s scan from RAM?",isPresented:$monitor.confirmRelease){
            Button("Cancel",role:.cancel){}
            Button("Release RAM"){
                if m.releaseScan(automatic:false) {
                    monitor.notice="Scan unloaded. The saved copy and your files are unchanged."
                    monitor.notice+=" Scan again to update the numbers."
                } else {
                    monitor.notice=m.releaseBlock ?? "The saved copy changed. The scan is still loaded."
                }
            }
        } message:{
            Text("This clears the in-memory scan and its navigation history. Opening storage results will reload your saved scan. No files are deleted.")
        }
        .alert(monitor.pending?.force == true ? "Force Quit this app?" : "Quit this app?",
               isPresented:Binding(get:{monitor.pending != nil},set:{if !$0{monitor.pending=nil}}),
               presenting:monitor.pending){ request in
            Button("Cancel",role:.cancel){}
            if request.force {
                Button("Force Quit",role:.destructive){monitor.perform(request)}
            } else {
                Button("Request quit"){monitor.perform(request)}
            }
        } message:{ request in
            let app=request.app
            let action=request.force ? "Unsaved changes can be lost immediately. Try normal Quit first. Only force quit an unresponsive app." : "Save your work first. The app may ask to save changes or decline to quit."
            Text("\(app.name) · PID \(app.id)\n\(app.url?.path ?? "")\n\n"+action)
        }
    }

    func summary(_ stats:MemoryStats)->some View {
        let color=stats.raw.pressure==4 ? salmon:stats.raw.pressure==2 ? amber:stats.raw.pressure==1 ? mint:muted
        return VStack(alignment:.leading,spacing:13) {
            HStack(alignment:.center,spacing:16) {
                ZStack {
                    Circle().stroke(.primary.opacity(0.08),lineWidth:9)
                    Circle().trim(from:0,to:CGFloat(stats.percent)/100)
                        .stroke(AngularGradient(colors:[lilac,accent,mint],center:.center),style:StrokeStyle(lineWidth:9,lineCap:.round))
                        .rotationEffect(.degrees(-90))
                    Text("\(stats.percent)%").font(.system(size:21,weight:.bold,design:.rounded)).monospacedDigit()
                }.frame(width:82,height:82).padding(6)
                VStack(alignment:.leading,spacing:5) {
                    Text(amount(stats.used)+" used").font(.title2.bold()).monospacedDigit()
                    Text(amount(stats.raw.total)+" installed").foregroundStyle(muted)
                    Label("Pressure · "+stats.pressure,systemImage:"gauge.with.dots.needle.50percent").foregroundStyle(color).font(.headline)
                }
                Spacer(minLength:5)
                VStack(alignment:.trailing,spacing:8) {
                    if monitor.samples.count>1 {
                    Canvas { context,area in
                        var line=Path()
                        for (i,n) in monitor.samples.enumerated() {
                            let x=CGFloat(30-monitor.samples.count+i)/29*area.width
                            let point=CGPoint(x:x,y:2+(area.height-4)*(1-CGFloat(n)/100))
                            if i==0 {line.move(to:point)} else {line.addLine(to:point)}
                        }
                        context.stroke(line,with:.color(color),lineWidth:2)
                    }.frame(height:46).background(.primary.opacity(0.05),in:RoundedRectangle(cornerRadius:8))
                    Text("RAM used · last \(monitor.samples.count) scans").font(.caption).foregroundStyle(muted)
                    } else {
                        Label("On demand",systemImage:"hand.tap").foregroundStyle(muted)
                        Text("Scan again to compare").font(.caption).foregroundStyle(muted)
                    }
                }.frame(minWidth:125,maxWidth:235)
            }
            Text(stats.raw.pressure==1 ? "Pressure is normal. macOS can reuse cached files as apps need space." :
                 stats.raw.pressure==0 ? "Memory pressure is unavailable. Usage alone cannot show whether you need to close apps." :
                 "Save your work and consider closing a large app you no longer need.")
                .font(.callout).foregroundStyle(muted).fixedSize(horizontal:false,vertical:true)
        }.panel()
    }
    func tile(_ label:String,_ text:String,_ symbol:String,_ tint:Color)->some View {
        VStack(alignment:.leading,spacing:6) {
            Label(label,systemImage:symbol).font(.callout.weight(.medium)).foregroundStyle(tint)
            Text(text).font(.system(size:16,weight:.semibold,design:.rounded)).monospacedDigit().minimumScaleFactor(0.8).lineLimit(1)
        }.frame(maxWidth:.infinity,alignment:.leading).panel(12)
    }
    func breakdown(_ stats:MemoryStats)->some View {
        let raw=stats.raw
        return VStack(alignment:.leading,spacing:9) {
            LazyVGrid(columns:[GridItem(.adaptive(minimum:155),spacing:10)],spacing:10) {
                tile("App estimate",amount(raw.app),"app.fill",accent)
                tile("Wired",amount(raw.wired),"lock.fill",lilac)
                tile("Compressed",amount(raw.compressed),"arrow.down.right.and.arrow.up.left",sea)
                tile("File cache estimate",amount(raw.cached),"archivebox.fill",amber)
                tile("Free pages",amount(raw.free_bytes),"square.dashed",mint)
                tile("Swap on disk",raw.has_swap ? amount(raw.swap_used)+" / "+amount(raw.swap_total):"Unavailable","internaldrive",accent)
            }
            Text("Used RAM estimates app, wired and compressed memory. Cache and free pages can overlap. Swap is disk space. These figures can differ from Activity Monitor.").font(.caption).foregroundStyle(muted).fixedSize(horizontal:false,vertical:true)
        }
    }
    var controls:some View {
        VStack(alignment:.leading,spacing:11) {
            HStack {
                Label("Tidy at scan · "+amount(monitor.own),systemImage:"memorychip").font(.headline).monospacedDigit()
                Spacer()
                if m.parkedScope != nil {
                    Button("Reload saved scan"){m.resumeReleasedScan()}.disabled(m.running)
                } else {
                    Button("Release Tidy RAM…"){monitor.confirmRelease=true}.disabled(m.releaseBlock != nil)
                }
            }
            Text(m.releaseBlock ?? "Unload Tidy’s saved index and cached artwork. Your files and saved scan stay on disk.")
                .foregroundStyle(muted).font(.callout).fixedSize(horizontal:false,vertical:true)
            Divider()
            Toggle("Release an idle saved scan after 90 seconds in the background",isOn:$idleRelease)
                .help("Only on idle overview screens with no selection, navigation history or pending work.")
            Toggle("Show the last RAM scan in the menu bar",isOn:$preferences.ram)
            if !monitor.notice.isEmpty { Text(monitor.notice).font(.callout).foregroundStyle(accent) }
        }.toggleStyle(.switch).panel()
    }
    var applications:some View {
        let needle=monitor.query.trimmingCharacters(in:.whitespacesAndNewlines)
        let list=monitor.apps.filter {needle.isEmpty || $0.name.localizedCaseInsensitiveContains(needle) || String($0.id)==needle}
        let peak=Double(max(1,list.first?.bytes ?? 1))
        return VStack(alignment:.leading,spacing:12) {
            HStack {
                Text("Apps at scan").font(.title3.bold())
                Spacer()
                TextField("App name or PID",text:$monitor.query).frame(maxWidth:180)
                Button("Activity Monitor"){
                    NSWorkspace.shared.open(URL(fileURLWithPath:"/System/Applications/Utilities/Activity Monitor.app"))
                }
            }
            Text("Snapshot of readable apps and menu items in your session. Helpers and system processes may be view only. Save work before quitting. Force Quit can discard unsaved changes.")
                .font(.callout).foregroundStyle(muted).fixedSize(horizontal:false,vertical:true)
            if list.isEmpty { Text("No matching apps to show.").foregroundStyle(muted) }
            ForEach(list.prefix(monitor.showAll ? list.count:10)){ item in
                HStack(spacing:12) {
                    Image(systemName:item.accessory ? "menubar.rectangle":"app.fill").foregroundStyle(lilac).frame(width:22)
                    VStack(alignment:.leading,spacing:4) {
                        Text(item.name).font(.headline).lineLimit(1)
                        Text("PID \(item.id) · "+(item.active ? "Active":item.hidden ? "Hidden":"Open")).font(.caption).foregroundStyle(muted)
                    }.frame(maxWidth:.infinity,alignment:.leading)
                    Meter(ratio:Double(item.bytes)/peak,color:accent).frame(maxWidth:84)
                    Text(amount(item.bytes)).monospacedDigit().frame(width:104,alignment:.trailing)
                    if let reason=item.reason {
                        Text(reason).font(.caption).foregroundStyle(muted).frame(width:171,alignment:.trailing).fixedSize(horizontal:false,vertical:true)
                    } else {
                        HStack(spacing:8) {
                            Button("Quit…"){monitor.pending=MemoryAction(app:item,force:false)}
                            Button("Force Quit…"){monitor.pending=MemoryAction(app:item,force:true)}
                                .foregroundStyle(salmon).help("Unsaved work may be lost")
                        }.frame(width:171,alignment:.trailing)
                    }
                }.padding(.vertical,4)
            }
            if list.count>10 {Button(monitor.showAll ? "Show top 10":"Show all \(list.count) apps"){monitor.showAll.toggle()}}
        }.panel()
    }
}
