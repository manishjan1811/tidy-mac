import Darwin
import Foundation
import Network
import AppKit

struct MeterInterface: Equatable {
    let index:Int32
    let name:String
    let type:String
    init(index:Int32,name:String,type:String) {
        self.index=index; self.name=name; self.type=type
    }
    init?(_ path:NWPath) {
        guard path.status == .satisfied else { return nil }
        // Use one interface on the current path. Never add VPN and physical traffic together.
        let candidates=path.availableInterfaces.filter { $0.type != .loopback && path.usesInterfaceType($0.type) }
        guard let current=candidates.first(where:{ $0.type == .wifi || $0.type == .wiredEthernet || $0.type == .cellular }) ?? candidates.first else {return nil}
        index=Int32(current.index)
        name=current.name
        switch current.type {
        case .wifi:type="Wi-Fi"
        case .wiredEthernet:type="Ethernet"
        case .cellular:type="Cellular"
        default:type="Network"
        }
    }
    var label:String { type+" · "+name }
}

struct MeterReading {
    let index:Int32
    let time:TimeInterval
    let received:UInt64
    let sent:UInt64

    // getifaddrs exposes 32-bit byte totals on Darwin. Read the 64-bit
    // interface record instead, scoped to the selected BSD interface.
    // Each timer owns one buffer on its serial queue. Retain the full precision
    // counter and elapsed-time calculation while avoiding per-tick allocations.
    final class Buffer: @unchecked Sendable {
        var bytes=[UInt8](repeating:0,count:4096)
    }
    static func read(_ link:MeterInterface,using buffer:Buffer=Buffer())->MeterReading? {
        guard link.index > 0, if_nametoindex(link.name)==UInt32(link.index) else {return nil}
        var mib:[Int32]=[CTL_NET,PF_ROUTE,0,0,NET_RT_IFLIST2,link.index]
        var length=buffer.bytes.count
        var ok=buffer.bytes.withUnsafeMutableBytes { sysctl(&mib,6,$0.baseAddress,&length,nil,0) }
        if ok != 0 && errno == ENOMEM {
            length=0
            guard sysctl(&mib,6,nil,&length,nil,0)==0,length>0,length<=4_194_304 else{return nil}
            buffer.bytes=[UInt8](repeating:0,count:length)
            ok=buffer.bytes.withUnsafeMutableBytes { sysctl(&mib,6,$0.baseAddress,&length,nil,0) }
        }
        guard ok==0,length<=buffer.bytes.count else{return nil}
        return buffer.bytes.withUnsafeBytes { raw -> MeterReading? in
            var i=0
            while length-i >= 4 {
                let n=Int(raw.loadUnaligned(fromByteOffset:i,as:UInt16.self))
                guard n>=4,n<=length-i else {return nil}
                if raw[i+3]==UInt8(RTM_IFINFO2), n>=MemoryLayout<if_msghdr2>.size {
                    let row=raw.loadUnaligned(fromByteOffset:i,as:if_msghdr2.self)
                    if Int32(row.ifm_index)==link.index {
                        return MeterReading(index:link.index,time:ProcessInfo.processInfo.systemUptime,
                            received:row.ifm_data.ifi_ibytes,sent:row.ifm_data.ifi_obytes)
                    }
                }
                i+=n
            }
            return nil
        }
    }
}

struct TrafficRate: Equatable {
    let down:Double
    let up:Double
    init(down:Double,up:Double) {self.down=down;self.up=up}
    init?(_ first:MeterReading,_ last:MeterReading) {
        let seconds=last.time-first.time
        guard first.index==last.index,seconds>=0.15,seconds<=4,
              last.received>=first.received,last.sent>=first.sent else {return nil}
        down=Double(last.received-first.received)/seconds
        up=Double(last.sent-first.sent)/seconds
    }
    static func format(_ bytes:Double,bits:Bool)->String {
        let suffix=bits ? ["bps","Kbps","Mbps","Gbps","Tbps"] : ["B/s","KB/s","MB/s","GB/s","TB/s"]
        var v=bytes*(bits ? 8:1), unit=0
        while v>=999.5 && unit<suffix.count-1 { v/=1000;unit+=1 }
        return String(format:v>=100 || unit==0 ? "%.0f %@" : "%.1f %@",v,suffix[unit])
    }

}

struct CapacityResult {
    let down:String
    let up:String
    let time:Date
    static func parse(_ text:String)->Self? {
        func extract(_ key:String)->String? {
            guard let line=text.split(whereSeparator:\.isNewline).map({$0.trimmingCharacters(in:.whitespaces)}).first(where:{$0.hasPrefix(key)}) else {return nil}
            let pieces=line.dropFirst(key.count).split(whereSeparator:\.isWhitespace)
            guard pieces.count>=2, let value=Double(pieces[0]),value.isFinite,value>=0,
                  ["bps","Kbps","kbps","Mbps","Gbps","Tbps"].contains(String(pieces[1])) else {return nil}
            return "\(pieces[0]) \(pieces[1])"
        }
        guard let down=extract("Downlink capacity:"),let up=extract("Uplink capacity:") else {return nil}
        return Self(down:down,up:up,time:Date())
    }
}

@MainActor final class TrafficMeter: ObservableObject {
    static let shared=TrafficMeter()
    @Published private(set) var link: MeterInterface?
    @Published private(set) var current: TrafficRate?
    @Published private(set) var history=[TrafficRate]()
    @Published private(set) var state="Connecting…"
    @Published private(set) var testing=false
    @Published var confirmTest=false
    @Published private(set) var result:CapacityResult?
    @Published private(set) var testError:String?
    private let queue=DispatchQueue(label:"Tidy.InterfaceRates",qos:.utility)
    private var previous:MeterReading?
    private var watcher:NWPathMonitor?
    private var timer:DispatchSourceTimer?
    private var inMenu=false, screenAsleep=false
    private var windows=Set<UUID>()
    private var generation=0
    private var process:Process?
    private var observers=[NSObjectProtocol]()
    private var running:Bool { inMenu || !windows.isEmpty }
    var sampling:Bool {watcher != nil}
    init() {
        let center=NSWorkspace.shared.notificationCenter
        for (notification,sleeping) in [(NSWorkspace.screensDidSleepNotification,true),(NSWorkspace.screensDidWakeNotification,false)] {
            observers.append(center.addObserver(forName:notification,object:nil,queue:.main) { [weak self] _ in
                Task { @MainActor in self?.screenAsleep=sleeping; self?.reconcile() }
            })
        }
    }
    deinit { for token in observers { NSWorkspace.shared.notificationCenter.removeObserver(token) } }
    func menu(_ enabled:Bool) { inMenu=enabled;reconcile() }
    func show(_ id:UUID,visible:Bool) {
        if visible {windows.insert(id)} else {windows.remove(id)}
        reconcile()
    }
    func shutdown() {inMenu=false;windows.removeAll();reconcile();cancelTest()}
    private func reconcile() {
        guard running && !screenAsleep else {
            watcher?.cancel();watcher=nil
            change(nil)
            return
        }
        guard watcher==nil else {return}
        state="Connecting…"
        let monitor=NWPathMonitor()
        watcher=monitor
        monitor.pathUpdateHandler={ [weak self, weak monitor] path in
            let newLink=MeterInterface(path)
            DispatchQueue.main.async {
                guard let self,let monitor,self.watcher===monitor else{return}
                if newLink != self.link || self.timer==nil {self.change(newLink)}
            }
        }
        monitor.start(queue:queue)
    }
    private func change(_ newLink:MeterInterface?) {
        generation+=1
        let expected=generation
        timer?.cancel();timer=nil
        previous=nil;current=nil;history=[]
        if link != newLink {result=nil;cancelTest()}
        link=newLink
        guard let newLink else {state="Offline";return}
        state="Measuring…"
        let t=DispatchSource.makeTimerSource(queue:queue)
        t.schedule(deadline:.now(),repeating:1.0,leeway:.milliseconds(60))
        let buffer=MeterReading.Buffer()
        t.setEventHandler { [weak self] in
            let frame=MeterReading.read(newLink,using:buffer)
            DispatchQueue.main.async {
                guard let self,self.generation==expected else {return}
                self.accept(frame)
            }
        }
        timer=t;t.resume()
    }
    private func accept(_ frame:MeterReading?) {
        defer {previous=frame}
        if let frame,let previous,let speed=TrafficRate(previous,frame) {
            if !windows.isEmpty {
                if history.count >= 60 {history.removeFirst()}
                history.append(speed)
            }
            if current != speed {current=speed}
            if state != "Live" {state="Live"}
        } else {
            current=nil;history=[]
            state=frame == nil ? "Unavailable":"Measuring…"
        }
    }
    func cancelTest() {
        if let process,process.isRunning { process.terminate() }
        process=nil;testing=false
    }
    func runTest() {
        guard !testing,link != nil else {return}
        let task=Process(),pipe=Pipe()
        task.executableURL=URL(fileURLWithPath:"/usr/bin/networkQuality")
        task.arguments=["-M","14"]
        task.environment=["LC_ALL":"C","LANG":"en_US.UTF-8","PATH":"/usr/bin:/bin:/usr/sbin:/sbin"]
        task.standardOutput=pipe;task.standardError=FileHandle.nullDevice
        result=nil;testError=nil;testing=true;process=task
        task.terminationHandler={ [weak self] finished in
            let data=pipe.fileHandleForReading.readDataToEndOfFile()
            let parsed=finished.terminationStatus==0 ? CapacityResult.parse(String(decoding:data,as:UTF8.self)):nil
            DispatchQueue.main.async {
                guard let self,self.process===finished else{return}
                self.process=nil;self.testing=false;self.result=parsed
                if parsed==nil {self.testError="Test unavailable. Check your connection and try again."}
            }
        }
        do {try task.run()}
        catch {testing=false;process=nil;testError="macOS could not start networkQuality."}
    }
}

@MainActor final class MeterPreferences: ObservableObject {
    static let shared=MeterPreferences()
    private let defaults:UserDefaults
    let meter:TrafficMeter
    @Published var ram:Bool {didSet {defaults.set(ram,forKey:"menuRAM75")}}
    @Published var storage:Bool {didSet {defaults.set(storage,forKey:"menuStorage73")}}
    @Published var download:Bool {didSet {defaults.set(download,forKey:"menuDownload74");meter.menu(network)}}
    @Published var upload:Bool {didSet {defaults.set(upload,forKey:"menuUpload74");meter.menu(network)}}
    var network:Bool { download || upload }
    @Published var bits:Bool {didSet {defaults.set(bits,forKey:"menuBits73")}}
    var visible:Bool {storage || network || ram}
    init(defaults:UserDefaults = .standard, meter:TrafficMeter? = nil) {
        self.defaults=defaults
        self.meter=meter ?? .shared
        ram=defaults.bool(forKey:"menuRAM75")
        storage=defaults.object(forKey:"menuStorage73") as? Bool ?? true
        let legacy=defaults.bool(forKey:"menuNetwork73")
        download=defaults.object(forKey:"menuDownload74") as? Bool ?? legacy
        upload=defaults.object(forKey:"menuUpload74") as? Bool ?? legacy
        bits=defaults.object(forKey:"menuBits73") as? Bool ?? true
        self.meter.menu(network)
    }
}
