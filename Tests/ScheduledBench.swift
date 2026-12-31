import Foundation

// Use only the frozen snapshot under the benchmark directory. The test-only
// journal returns a finite list of simulated notifications, never a live stream.
@main struct ScheduledBench {
    static func main() throws {
        guard let slot=RecentIndex.list().first(where:{$0.root==dataRoot}) else {fatalError("No Mac fixture")}
        let control=ScanControl()
        let start=ProcessInfo.processInfo.systemUptime
        let a=tidy_sample(0)
        #if BASELINE75
        let previous=slot.read(control)!
        let update=Storage.measure(dataRoot,base:previous,control:control,scheduled:true)!
        #else
        let update=Storage.measure(dataRoot,base:nil,control:control,scheduled:true,diskBase:slot)!
        #endif
        precondition(update.report.kind=="Incremental")
        let s=update.storage
        let insights=Insights(s)
        let output=storageBase.appendingPathComponent("test-output-"+UUID().uuidString+".gz")
        precondition(st_save_patch(s.raw,slot.url.path,output.path,dataRoot,Int64(slot.time.timeIntervalSince1970)))
        let b=tidy_sample(0)
        let elapsed=ProcessInfo.processInfo.systemUptime-start
        let names=Int(s.nodes[s.count-1].offset)+strlen(st_name(s.raw,UInt32(s.count-1)))+1
        let checks=s.nodes.withMemoryRebound(to:UInt8.self){crc32(0,$0.baseAddress,UInt32($0.count))}
        let nc=UnsafeRawPointer(st_name(s.raw,0)!).assumingMemoryBound(to:UInt8.self)
        let digest=crc32(0,nc,UInt32(names))
        print(String(format:"%.4f,%.2f,%.2f,%.2f",elapsed,b.cpuMS-a.cpuMS,b.peakMiB,b.energyMJ-a.energyMJ)+",\(s.count),\(s.nodes[0].bytes),\(update.report.visited),\(update.report.reused),\(checks),\(digest),\(insights.sample.total)")
        try FileManager.default.removeItem(at:output)
    }
}
