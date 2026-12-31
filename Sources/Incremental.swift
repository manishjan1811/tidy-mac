import Foundation
import Darwin

struct RefreshSummary:Codable {
    let root:String
    let date:Date
    let kind:String
    let visited:Int
    let reused:Int
    let directories:Int
    let events:Int
    let duration:Double
    let reason:String?
    var retries:Int?=nil
    var recovered:Int?=nil
    var label:String {
        let seconds=String(format:"%.2f s",duration)
        if reused==0 {return "\(kind)  ·  \(visited.formatted()) entries  ·  \(seconds)"}
        return "\(kind)  ·  \(visited.formatted()) checked  ·  \(reused.formatted()) reused  ·  \(seconds)"
    }
}

struct RefreshResult {
    let storage:Storage
    let report:RefreshSummary
    let unchanged:Bool
}

extension Storage {
    var tracked:Bool {st_tracked(raw)}
    static func reason(_ status:Int32)->String{
        switch Int(status) {
        case ST_NOBASE:return "A first full scan is needed to start tracking this saved location."
        case ST_UNAVAILABLE:return "macOS change history is unavailable for this location."
        case ST_RESET:return "The volume or its journal changed."
        case ST_GAP:return "macOS reported a gap in the file-change history."
        case ST_OVERFLOW:return "This batch exceeds the change-history limit."
        case ST_TIMEOUT:return "The change journal did not respond in time."
        case ST_IDENTITY:return "The original drive or folder is no longer at this path."
        default:return "Changes could not be reconciled safely."
        }
    }

    /// The baseline is immutable. A failed or cancelled update never mutates it.
    static func measure(_ root:String,base:Storage?,control:ScanControl,force:Bool=false,
                        scheduled:Bool=false,recheck:Bool=false,diskBase:RecentIndex?=nil,onFallback:(String)->Void={_ in})->RefreshResult? {
        let start=ProcessInfo.processInfo.systemUptime
        func result(_ s:Storage,_ kind:String,_ stats:STUpdate,_ reason:String?=nil,_ unchanged:Bool=false)->RefreshResult{
            let report=RefreshSummary(root:root,date:Date(),kind:kind,visited:Int(stats.visited),
                reused:Int(stats.reused),directories:Int(stats.directories),events:Int(stats.events),
                duration:ProcessInfo.processInfo.systemUptime-start,reason:reason,
                retries:unchanged ? 0:Int(st_retries(s.raw)),recovered:unchanged ? 0:Int(st_recovered(s.raw)))
            return RefreshResult(storage:s,report:report,unchanged:unchanged)
        }
        guard !control.cancelled else{return nil}
        var fallback:String?
        if scheduled,!force,!recheck,base==nil,let slot=diskBase,slot.root==root,
           let raw=slot.readExclusive(control) {
            var stats=STUpdate(),unchanged=false
            let ctx=Unmanaged.passUnretained(control).toOpaque()
            let merged=st_consume_snapshot(raw,root,{ctx,n,p in
                let task=Unmanaged<ScanControl>.fromOpaque(ctx!).takeUnretainedValue()
                task.report?(Int(n),String(cString:p!))
                return task.checkpoint()
            },ctx,&stats,&unchanged)
            if let merged {
                guard let index=Storage(root,control,merged:merged) else{return nil}
                return result(index,unchanged ? "No changes":"Incremental",stats,nil,unchanged)
            }
            if control.cancelled || stats.status==ST_INTERRUPTED {return nil}
            fallback=reason(stats.status)
            onFallback(fallback!)
            if [ST_IDENTITY,ST_TIMEOUT,ST_UNAVAILABLE,ST_INCOMPLETE,ST_NOBASE].contains(Int(stats.status)) {return nil}
        }
        if !force,let previous=base,previous.root==root,previous.nodes[0].issue==0 {
            var stats=STUpdate()
            let ctx=Unmanaged.passUnretained(control).toOpaque()
            let ids:[UInt32]=recheck ? previous.exceptions.compactMap{ i,kind in
                kind == .access || kind == .restricted || kind == .changed || kind == .failure ? UInt32(i):nil
            }:[]
            let data=ids.withUnsafeBufferPointer { rows in
                st_recheck(previous.raw,root,{ctx,n,p in
                let task=Unmanaged<ScanControl>.fromOpaque(ctx!).takeUnretainedValue()
                task.report?(Int(n),String(cString:p!))
                return task.checkpoint()
                },ctx,&stats,rows.baseAddress,UInt32(rows.count))
            }
            if let data {
                guard let merged=Storage(root,control,merged:data) else{return nil}
                return result(merged,recheck ? "Coverage recheck":"Incremental",stats)
            }
            if control.cancelled || stats.status==ST_INTERRUPTED {return nil}
            if stats.status==0 {return result(previous,"No changes",stats,nil,true)}
            fallback=reason(stats.status)
            onFallback(fallback!)
            if stats.status==ST_IDENTITY || (scheduled && [ST_TIMEOUT,ST_UNAVAILABLE,ST_INCOMPLETE,ST_NOBASE].contains(Int(stats.status))) {return nil}
        }
        guard !control.cancelled,let s=Storage(root,control),!control.cancelled else{return nil}
        var stats=STUpdate()
        stats.visited=UInt32(s.count)
        return result(s,"Full scan",stats,fallback ?? (s.tracked ? nil:reason(Int32(ST_UNAVAILABLE))))
    }
    // Recover the current Explorer location from names after row offsets change.
    func resolveFolder(_ parts:[String])->Int? {
        var i=0
        for part in parts {
            var child=i+1
            while child<Int(nodes[i].end) {
                if nodes[child].dir && name(child)==part {break}
                child=Int(nodes[child].end)
            }
            if child>=Int(nodes[i].end){return nil}
            i=child
        }
        return i
    }
    func components(_ i:Int)->[String]{
        var row=i,parts=[String]()
        while row>0 {parts.append(name(row));row=Int(nodes[row].parent)}
        return parts.reversed()
    }
}
