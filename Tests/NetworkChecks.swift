import Foundation
import AppKit
@main struct NetworkChecks {
    @MainActor static func main() {
        let a=MeterReading(index:2,time:0,received:4_294_967_295,sent:0)
        let b=MeterReading(index:2,time:1.25,received:4_296_217_295,sent:2_500_000)
        let rate=TrafficRate(a,b)!
        precondition(rate.down==1e6 && rate.up==2e6)
        precondition(MeterBadge.speed(rate.down,down:true).number=="1.0")
        precondition(MeterBadge.speed(rate.down,down:true).unit=="MB")
        precondition(MeterBadge.speed(999_999,down:false).number=="999")
        precondition(MeterBadge.speed(999_999,down:false).unit=="KB")
        precondition(MeterBadge.speed(0,down:true).number=="0")
        precondition(MeterBadge.speed(nil,down:false).number=="—")
        let samples:[Double?]=[nil,0,80,1000,19200,999999,1000000,13400000,1e9,1e10]
        let disk=MeterBadge.storage(123_456_789_000,threshold:20)
        for v in samples {
            let cells=[disk,MeterBadge.speed(v,down:true),MeterBadge.speed(5e6,down:false)]
            precondition(MeterBadge.width(cells)==227)
            precondition(MeterBadge.image(cells).size.width==227)
            precondition(cells[2].number=="5.0" && cells[2].unit=="MB")
        }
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
        for mask in 0..<16 {
            options.ram = mask & 8 != 0
            options.storage = mask & 1 != 0
            options.download = mask & 2 != 0
            options.upload = mask & 4 != 0
            precondition(options.visible == (mask != 0))
            precondition(meter.sampling == (mask & 6 != 0))
        }
        options.ram=false;options.storage=false;options.download=true;options.upload=false;options.bits=false
        precondition(options.visible && meter.sampling)
        let saved=MeterPreferences(defaults:defaults,meter:meter)
        precondition(saved.download && !saved.upload && !saved.bits && !saved.storage)
        let id=UUID()
        meter.show(id,visible:true)
        options.download=false
        precondition(meter.sampling)
        print("PASS · 64-bit counters, time deltas, rate units, reset, offline gaps, benchmark parser and settings")
        if CommandLine.arguments.contains("--live") {
            for _ in 0..<5 {
                RunLoop.main.run(until:Date().addingTimeInterval(1.1))
                print(meter.link?.label ?? "No connection",meter.state,meter.current.map{TrafficRate.format($0.down,bits:false)} ?? "—")
            }
            precondition(meter.current != nil && !meter.history.isEmpty)
        }
        meter.show(id,visible:false)
        precondition(!meter.sampling && meter.current==nil)
        defaults.removePersistentDomain(forName:suite)
        defaults.set(true,forKey:"menuNetwork73")
        let migrated=MeterPreferences(defaults:defaults,meter:meter)
        precondition(migrated.download && migrated.upload)
        migrated.upload=false
        let again=MeterPreferences(defaults:defaults,meter:meter)
        precondition(again.download && !again.upload)
        meter.shutdown()
        print("PASS · 16 combinations, legacy migration, KB/MB boundary and stable widths")
    }
}
