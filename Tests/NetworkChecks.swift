import Foundation
import AppKit
@main struct NetworkChecks {
    @MainActor static func main() {
        let a=MeterReading(index:2,time:0,received:4_294_967_295,sent:0)
        let b=MeterReading(index:2,time:1.25,received:4_296_217_295,sent:2_500_000)
        let rate=TrafficRate(a,b)!
        precondition(rate.down==1e6 && rate.up==2e6)
        precondition(rate.compact(bits:true)=="↓8.0 ↑16.0 Mbps")
        precondition(rate.compact(bits:false)=="↓1.0 ↑2.0 MB/s")
        precondition(TrafficRate.format(1e6,bits:true)=="8.0 Mbps")
        precondition(TrafficRate(a,a)==nil)
        precondition(TrafficRate(a,MeterReading(index:1,time:1,received:a.received,sent:0))==nil)
        precondition(TrafficRate(a,MeterReading(index:2,time:10,received:a.received,sent:0))==nil)
        precondition(TrafficRate(a,MeterReading(index:2,time:1,received:4,sent:0))==nil)
        precondition(TrafficRate(a,MeterReading(index:2,time:1,received:a.received,sent:0))?.down==0)
        let sample="==== SUMMARY ====\nUplink capacity: 66.879 Mbps\nDownlink capacity: 13.106 Mbps\nResponsiveness: Low\n"
        let test=CapacityResult.parse(sample)!
        precondition(test.down=="13.106 Mbps" && test.up=="66.879 Mbps")
        precondition(CapacityResult.parse("Uplink capacity: NaN Kbps\nDownlink capacity: 1 Mbps")==nil)
        precondition(CapacityResult.parse("Timed out")==nil)
        let suite="Tidy.Test.\(UUID().uuidString)"
        let defaults=UserDefaults(suiteName:suite)!
        defer {defaults.removePersistentDomain(forName:suite)}
        let meter=TrafficMeter()
        let options=MeterPreferences(defaults:defaults,meter:meter)
        precondition(options.storage && !options.network && !meter.sampling)
        options.storage=false
        precondition(!options.visible)
        options.network=true;options.bits=false
        precondition(options.visible && meter.sampling)
        let saved=MeterPreferences(defaults:defaults,meter:meter)
        precondition(saved.network && !saved.bits && !saved.storage)
        let id=UUID()
        meter.show(id,visible:true)
        options.network=false
        precondition(meter.sampling)
        print("PASS · 64-bit counters, time deltas, rate units, reset, offline gaps, benchmark parser and settings")
        if CommandLine.arguments.contains("--live") {
            for _ in 0..<5 {
                RunLoop.main.run(until:Date().addingTimeInterval(1.1))
                print(meter.link?.label ?? "No connection",meter.state,meter.current?.compact(bits:true) ?? "—")
            }
            precondition(meter.current != nil && !meter.history.isEmpty)
        }
        meter.show(id,visible:false)
        precondition(!meter.sampling && meter.current==nil)
        print("PASS · stops when hidden")
    }
}
