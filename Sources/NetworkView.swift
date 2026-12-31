import AppKit
import SwiftUI

struct MeterSettings:View {
    @ObservedObject private var options=MeterPreferences.shared
    private func row(_ name:String,_ icon:String,_ color:Color,_ value:Binding<Bool>)->some View {
        HStack {
            Image(systemName:icon).foregroundStyle(color).frame(width:22)
            Text(name)
            Spacer()
            Toggle(name,isOn:value).labelsHidden().accessibilityLabel(name)
        }
    }
    var body:some View {
        VStack(alignment:.leading,spacing:14) {
            Label("Menu bar",systemImage:"menubar.rectangle").font(.title3.bold())
            row("Free space on this Mac","internaldrive",.purple,$options.storage)
            row("RAM in use","memorychip",.orange,$options.ram)
            row("Download","arrow.down.circle.fill",.teal,$options.download)
            row("Upload","arrow.up.circle.fill",.blue,$options.upload)
            Text("Each speed uses KB or MB per second. The menu bar keeps a fixed space for each reading.").font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            Picker("Chart units",selection:$options.bits) {
                Text("Bits/s · Mbps").tag(true)
                Text("Bytes/s · MB/s").tag(false)
            }.pickerStyle(.segmented).frame(maxWidth:400)
            if !options.visible {
                Text("Menu bar hidden. Reopen Tidy and press ⌘, to enable a meter.").font(.callout).foregroundStyle(.secondary)
            }
        }.toggleStyle(.switch)
    }
}

struct TidySettings:View {
    @ObservedObject var m:StateModel
    var body:some View {
        TabView {
            AppearanceSettings(m:m).tabItem {Label("Appearance",systemImage:"paintpalette")}
            VStack(alignment:.leading,spacing:16) {
                LoginControl()
                Divider()
                MeterSettings()
                Divider()
                Text("Free space refreshes every minute. Network speed updates about once a second without sending test traffic.").foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                Text("Close the window to keep meters running. Quit Tidy to stop.").foregroundStyle(.secondary)
            }.padding(24).frame(width:560).tabItem {Label("Menu Bar",systemImage:"menubar.rectangle")}
        }.frame(width:580,height:540)
    }
}

// A hidden tool window should not keep sampling if the menu meter is off.
struct MeterVisibility:NSViewRepresentable {
    var memory=false
    final class Probe:NSView {
        let token=UUID()
        var memory=false
        private var active=false
        override func viewDidMoveToWindow() {
            NotificationCenter.default.removeObserver(self)
            if let window {
                NotificationCenter.default.addObserver(self,selector:#selector(refresh),name:NSWindow.didChangeOcclusionStateNotification,object:window)
                NotificationCenter.default.addObserver(self,selector:#selector(refresh),name:NSWindow.didMiniaturizeNotification,object:window)
                NotificationCenter.default.addObserver(self,selector:#selector(refresh),name:NSWindow.didDeminiaturizeNotification,object:window)
            }
            DispatchQueue.main.async { [weak self] in self?.refresh() }
        }
        @objc func refresh(){
            setVisible(window?.occlusionState.contains(.visible) == true && window?.isMiniaturized == false)
        }
        func setVisible(_ visible:Bool) {
            guard active != visible else {return}
            active=visible
            if memory {MemoryMonitor.shared.show(token,visible)} else {TrafficMeter.shared.show(token,visible:visible)}
        }
    }
    func makeNSView(context:Context)->Probe { let p=Probe();p.memory=memory;return p }
    func updateNSView(_ view:Probe,context:Context) {}
    static func dismantleNSView(_ view:Probe,coordinator:()) {
        NotificationCenter.default.removeObserver(view)
        view.setVisible(false)
    }
}

private struct RateCard:View {
    let download:Bool
    let value:Double?
    let history:[TrafficRate]
    let bits:Bool
    private var color:Color { download ? sea:lilac }
    var body:some View {
        VStack(alignment:.leading,spacing:10) {
            Label(download ? "Download":"Upload",systemImage:download ? "arrow.down.circle.fill":"arrow.up.circle.fill")
                .font(.headline).foregroundStyle(color)
            Text(value.map { TrafficRate.format($0,bits:bits) } ?? "—")
                .font(.system(size:30,weight:.semibold,design:.rounded)).monospacedDigit().minimumScaleFactor(0.68).lineLimit(1)
            let series=history.map{ download ? $0.down:$0.up }
            let peak=series.max() ?? 0
            Canvas { ctx,area in
                var rules=Path()
                for y in [0.0,0.5,1.0] {
                    rules.move(to:CGPoint(x:0,y:y*area.height))
                    rules.addLine(to:CGPoint(x:area.width,y:y*area.height))
                }
                ctx.stroke(rules,with:.color(.secondary.opacity(0.22)),lineWidth:1)
                guard series.count>1 else{return}
                var trace=Path()
                for (index,v) in series.enumerated() {
                    let point=CGPoint(x:area.width*CGFloat(60-series.count+index)/59,
                        y:area.height-2-(area.height-5)*CGFloat(v/max(1,peak)))
                    if index==0 {trace.move(to:point)} else {trace.addLine(to:point)}
                }
                ctx.stroke(trace,with:.color(color),style:StrokeStyle(lineWidth:2.2,lineJoin:.round))
            }.frame(height:65).accessibilityHidden(true)
            Text("Peak  "+(series.isEmpty ? "—":TrafficRate.format(peak,bits:bits))).foregroundStyle(muted).font(.callout).monospacedDigit()
        }.panel()
    }
}

struct NetworkSpeedView:View {
    @ObservedObject private var meter=TrafficMeter.shared
    @ObservedObject private var options=MeterPreferences.shared
    var body:some View {
        VStack(alignment:.leading,spacing:15) {
            HStack {
                Label(meter.link?.label ?? meter.state,systemImage:meter.link?.type == "Wi-Fi" ? "wifi":"network")
                    .font(.title3.bold())
                if meter.link != nil {Text(meter.state).foregroundStyle(sea)}
                Spacer()
                Text("Last 60 samples").font(.callout).foregroundStyle(muted)
            }
            HStack(spacing:14) {
                RateCard(download:true,value:meter.current?.down,history:meter.history,bits:options.bits)
                RateCard(download:false,value:meter.current?.up,history:meter.history,bits:options.bits)
            }
            Text("Live traffic on this interface includes local transfers and network overhead. Idle speeds can be zero. Each chart has its own scale.").font(.callout).foregroundStyle(muted).fixedSize(horizontal:false,vertical:true)
            VStack(alignment:.leading,spacing:10) {
                HStack {
                    Label("Internet speed test",systemImage:"speedometer").font(.title3.bold())
                    Spacer()
                    if meter.testing {
                        ProgressView().controlSize(.small)
                        Button("Cancel"){meter.cancelTest()}
                    } else {
                        Button("Run test…"){meter.confirmTest=true}.disabled(meter.link==nil)
                    }
                }
                if let last=meter.result {
                    Text("↓ "+last.down+"     ↑ "+last.up).font(.headline.monospacedDigit())
                    Text(last.time.formatted()).font(.caption).foregroundStyle(muted)
                } else if let error=meter.testError {
                    Text(error).foregroundStyle(amber)
                } else {
                    Text(meter.testing ? "Testing the current internet connection…" : "Measure internet capacity using Apple’s networkQuality. Runs only when requested.")
                        .font(.callout).foregroundStyle(muted).fixedSize(horizontal:false,vertical:true)
                }
            }.panel()
            MeterSettings().panel()
        }
        .background(MeterVisibility().frame(width:1,height:1))
        .alert("Run an internet speed test?",isPresented:$meter.confirmTest){
            Button("Cancel",role:.cancel){}
            Button("Run test"){meter.runTest()}
        }message:{Text("Apple’s networkQuality will send and receive test traffic for about 15 seconds. It may use significant data and temporarily slow other apps.")}
    }
}
