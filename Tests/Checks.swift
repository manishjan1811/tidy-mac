import Foundation
import Darwin
@main struct Checks {
    static func main() throws {
        setbuf(stdout,nil)
        let fm=FileManager.default
        let tmp=fm.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent("SpaceTrailTests-"+UUID().uuidString)
        try fm.createDirectory(at:tmp,withIntermediateDirectories:true)
        defer {try? fm.removeItem(at:tmp)}
        func file(_ name:String,_ bytes:Int,old:Bool=true)throws->URL {
            let url=tmp.appendingPathComponent(name)
            try fm.createDirectory(at:url.deletingLastPathComponent(),withIntermediateDirectories:true)
            try Data(repeating:0xA4,count:bytes).write(to:url)
            if old {try fm.setAttributes([.modificationDate:Date(timeIntervalSinceNow:-Double(month*2))],ofItemAtPath:url.path)}
            return url
        }
        func kind(_ e:Int32,_ system:Bool=false,_ user:Bool=false,_ virtual:Bool=false)->CoverageKind{
            CoverageKind.classify(code:e,virtual:virtual,mount:false,cloud:false,link:false,partial:true,systemEvidence:system,userScope:user)
        }
        precondition(kind(EACCES,true) == .system && kind(EACCES) == .restricted)
        precondition(kind(EACCES,false,true) == .access && kind(EPERM) == .restricted)
        precondition(kind(ESTALE,false,false,true) == .virtual && kind(ESTALE) == .changed)
        precondition(kind(ENOENT) == .changed && kind(EIO) == .failure && kind(0) == .partial)
        print("PASS • ownership, access scope, virtual mount, identity change and unknown failure")
        let f=try file("Caches/app/old.bin",1_750_000)
        let active=try file("Caches/current.log",1000,old:false)
        let session=try file(".codex/sessions/test.jsonl",4200)
        let hard=try file("videos/movie.mov",1_500_000)
        try fm.linkItem(at:hard,to:tmp.appendingPathComponent("again.mov"))
        try fm.createSymbolicLink(at:tmp.appendingPathComponent("loop"),withDestinationURL:tmp)
        let trash=try file(".Trash/trash-file",1500)
        let pack=try file("Test.app/Contents/myFile",900)
        let node=try file("src/node_modules/mydependency",4500)
        let cache=try file(".npm/_cacache/cache-file",2000)
        let sz=try file("sparse",0)
        let fh=try FileHandle(forWritingTo:sz)
        try fh.truncate(atOffset:20_000_000);try fh.close()
        var expected:Int64=0
        for url in [f,active,session,hard,trash,pack,node,cache,sz] {
            var st=stat();precondition(lstat(url.path,&st)==0);expected+=st.st_blocks*512
        }
        let c=ScanControl()
        let s=Storage(tmp.path,c)!
        func id(_ url:URL)->Int {s.nodes.indices.first(where:{s.path($0)==url.path})!}
        let i=id(f)
        print("Measured",s.nodes[0].bytes,"expected",expected,"entries",s.count,"links",s.links)
        precondition(s.nodes[0].bytes==expected && s.issues==0 && s.links==1)
        precondition(s.categories.reduce(Int64(0)){$0+$1.bytes}==expected)
        precondition(s.owners[getuid()]!.bytes==expected)
        precondition(s.nodes[id(hard)].hard)
        precondition(s.nodes[id(sz)].logical==20_000_000)
        precondition(s.nodes[id(trash)].kind==8 && s.nodes[id(session)].kind==6)
        precondition(s.nodes[id(node)].kind==5 && s.nodes[id(cache)].kind==1)
        precondition(s.query(Request(page:.folder,search:"OLD.BIN"),c)==[i])
        precondition(s.query(Request(page:.ideas),c).contains(i))
        precondition(s.query(Request(page:.big),c).count==2)
        precondition(s.query(Request(page:.folder),c).allSatisfy{s.nodes[$0].parent==0})
        let ownerRows=s.query(Request(page:.users,owner:getuid()),c)
        precondition(ownerRows.count==s.files && ownerRows.allSatisfy{s.nodes[$0].uid==getuid()})
        for group in groups.indices.dropFirst() {
            let rows=s.query(Request(page:.types,kind:group),c)
            precondition(rows.count==s.categories[group].count)
            precondition(rows.reduce(Int64(0)){$0+s.nodes[$1].bytes}==s.categories[group].bytes)
        }
        for (page,leaf) in [(Page.ai,".codex"),(.temp,"Caches"),(.bin,".Trash"),(.dev,"node_modules")] {
            precondition(s.query(Request(page:page),c).contains{s.name($0)==leaf})
        }
        let large=s.query(Request(page:.folder,search:"bin",sort:.name,minimum:1_600_000),c)
        precondition(large==[i])
        precondition(s.coverage.total==s.count)
        for filter in CoverageKind.allCases {
            let ids=s.query(Request(page:.gaps,coverageFilter:filter),ScanControl())
            precondition(ids.count==s.coverage[filter] && ids.allSatisfy{s.coverageKind($0)==filter})
        }
        let links=s.query(Request(page:.gaps,placeholders:true),c)
        precondition(links.isEmpty)
        print("PASS • all category rollups, owner totals, filters, AI, temp, Trash and dependencies")
        precondition(s.trashBlock(id(active))==nil && !s.isIdea(s.nodes[id(active)]))
        for x in [session,trash,pack,hard,node] {precondition(s.trashBlock(id(x)) != nil)}
        print("Aged fixture:",s.trashBlock(i) ?? "eligible")
        precondition(s.trashBlock(i)==nil)
        try Data("changed".utf8).write(to:f)
        precondition(s.trashBlock(i) != nil)
        let dev=try file("demo-project/package.json",256)
        let original=try file("test/shot.mp4",150000)
        let copy=try file("test/shot-copy.mov",150000)
        let diff=try file("test/other.mp4",150000)
        try Data(repeating:7,count:150000).write(to:diff)
        _=try file("test/.hidden/hidden.mp4",150000)
        _=try file("Test.app/Contents/res.mp4",150000)
        _=try file("test/exports/preview.mp4",20000)
        let picture=try file("test/frame.png",40001)
        _=try file("test/layer.jpg",40001)
        let fresh=Storage(tmp.path,c)!
        let insights=Insights(fresh)
        precondition(insights.sample.points.contains{$0.path==dev.deletingLastPathComponent().path && $0.group=="Projects"})
        precondition(insights.renders.contains{fresh.name($0)=="exports"})
        let photos=DuplicateCheck(fresh,minimum:1,filter:"Photos",control:c)
        let video=DuplicateCheck(fresh,minimum:100_000,filter:"Videos",control:c)
        precondition(photos.results.count==1 && photos.results.first!.ids.count==2)
        precondition(video.results.count==1 && Set(video.results[0].ids.map(fresh.path))==[copy.path,original.path])
        let vids=video.results[0].ids
        precondition(photos.results[0].ids.contains{fresh.path($0)==picture.path})
        precondition(video.stamps.count==2)
        precondition((try? DuplicateCheck.equal(fresh,vids[0],vids[1],c,expected:video.stamps))==true)
        let keeper=URL(fileURLWithPath:fresh.path(vids[0]))
        let oldDate=try fm.attributesOfItem(atPath:keeper.path)[.modificationDate] as! Date
        // Even a same-size rewrite with the old mtime must invalidate a prior match.
        try Data(repeating:0xA4,count:150000).write(to:keeper)
        try fm.setAttributes([.modificationDate:oldDate],ofItemAtPath:keeper.path)
        precondition((try? DuplicateCheck.equal(fresh,vids[0],vids[1],c,expected:video.stamps)) != true)
        let updated=DuplicateCheck(fresh,minimum:100_000,filter:"Videos",control:c)
        precondition(updated.results.first?.ids==vids)
        let link=tmp.appendingPathComponent("new-link.mp4")
        try fm.linkItem(at:keeper,to:link)
        precondition((try? DuplicateCheck.equal(fresh,vids[0],vids[1],c,expected:updated.stamps)) != true)
        try fm.removeItem(at:link)
        try fm.moveItem(at:keeper,to:link)
        precondition((try? DuplicateCheck.equal(fresh,vids[0],vids[1],c,expected:updated.stamps)) != true)
        try fm.moveItem(at:link,to:keeper)
        print("PASS • stable reference, identical rewrite, new hard link and missing reference")
        try Data("gone".utf8).write(to:copy)
        let unchanged=(try? DuplicateCheck.equal(fresh,vids[0],vids[1],c)) ?? false
        precondition(!unchanged)
        func reading(_ seq:Int,_ amount:Int64,_ bad:Bool=false)->Sample {
            let pts=[Point(path:"/private/tmp/job15",group:"Temp",bytes:amount,partial:bad),
                     Point(path:"/private/tmp/job16",group:"Temp",bytes:12000,partial:false)]
            return Sample(date:Date(timeIntervalSince1970:1_801_000_000+Double(seq)*3600),root:dataRoot,total:amount,free:0,errors:0,points:pts).withTempFamilies()
        }
        let history=[reading(0,10),reading(1,3_000_010),reading(2,10),reading(3,2_000_010)]
        let cmp=Comparison(history,days:7)
        let repeatRow=cmp.lines.first{$0.point.group=="Temp patterns"}!
        precondition(repeatRow.hits==2 && repeatRow.gain==5_000_000 && repeatRow.delta==2_000_000)
        precondition(Comparison(history,days:0).samples.count==2)
        precondition(Comparison(history+[reading(4,50,true)],days:7).lines.first{$0.point.group=="Temp patterns"}!.delta==nil)
        precondition(Comparison([history.first!],days:7).lines.allSatisfy{$0.delta==nil})
        precondition(Comparison(history+[reading(40,20)],days:1).samples.count==1)
        precondition(Journal.keep(history+[reading(1600,50)]).count==1)
        let journal=Journal(folder:tmp.appendingPathComponent("journal"))
        try journal.save(history)
        let loaded=try journal.load()
        let report=try journal.report(loaded)!
        let contents=try String(contentsOf:report,encoding:.utf8)
        precondition(loaded.count==4 && contents.contains("TEMP PATTERNS"))
        print("PASS • project and render detection, duplicate bytes and exclusions, growth and coverage, report persistence")
        let watchName="trail-check-"+UUID().uuidString
        let root=URL(fileURLWithPath:"/private/tmp/"+watchName)
        try fm.createDirectory(at:root,withIntermediateDirectories:false)
        defer{try? fm.removeItem(at:root)}
        let folder=WorkspaceFolder.read(watchName)!
        let fields=["p50","R1","ccodex","ftxt","n/test/codex","p51","R50","cnode","fcwd","a ","n/tmp/"+watchName,"f1","au","n"+folder.path+"/db.sqlite","p52","R1","cother","fcwd","n"+folder.path+"2"]
        let result=LiveSample.decode(Data(fields.joined(separator:"\0").utf8),[folder])
        precondition(result.hits[folder.id]?.count==1)
        let hit=result.hits[folder.id]!.first!
        precondition(hit.pid==51 && hit.chain=="node (51) ← codex (50)" && hit.evidence.contains("Writable"))
        let diagnostics=["p51","R1","cnode","ftxt","n"+folder.path+"/mapped","f5","ar","n"+folder.path+"/notes","fcwd","n"+folder.path,"f6","aw","n/tmp/"+watchName+"/result"]
        let data=Data(("\0\n"+diagnostics.joined(separator:"\0\n")+"\0").utf8)
        let roles=LiveSample.decode(data,[folder]).hits[folder.id]!.first!
        precondition(roles.executable==folder.path+"/mapped")
        precondition(roles.evidence=="Mapped file + Open file + Working directory + Writable handle")
        precondition(!LiveSample.decode(Data(),[folder]).valid)
        let when=Date(timeIntervalSince1970:folder.birth)
        func match(_ cmd:String,_ offset:Int=0)throws->LinkEvidence?{
            let row:[String:Any]=["timestamp":ISO8601DateFormatter().string(from:when.addingTimeInterval(Double(offset))),"type":"response_item","payload":["type":"custom_tool_call","name":"exec","input":cmd]]
            return SessionLinks.extract(try JSONSerialization.data(withJSONObject:row),folder:folder,workspace:"/project",session:"test")
        }
        let yes=try match("mkdir -p ../"+watchName+"/{qa,output}")
        let no=try match("mkdir -p /tmp/"+watchName+"26")
        let late=try match("mkdir -p /tmp/"+watchName,500)
        precondition(yes?.strength==3 && no==nil && late==nil)
        let process:[String:Any]=["audit_token":["pid":51,"euid":Int(getuid())],"ppid":50,"executable":["path":"/usr/bin/mkdir"]]
        func decodeEvent(_ event:[String:Any],_ user:UInt32=getuid())throws->TraceEvent?{
            let data=try JSONSerialization.data(withJSONObject:["process":process,"event":event])
            return TraceEvent.decode(data,prefix:"trail-check",uid:user)
        }
        let create=["create":["destination":["existing_file":["path":folder.path]]]]
        let made=try decodeEvent(create)
        let other=try decodeEvent(create,getuid()+1)
        let renamed=try decodeEvent(["rename":["destination":["new_path":["dir":["path":"/tmp"],"filename":watchName]]]])
        let inside=try decodeEvent(["create":["destination":["existing_file":["path":folder.path+"/in"]]]])
        let changed=try decodeEvent(["close":["modified":true,"target":["path":folder.path+"/out"]]])
        let readonly=try decodeEvent(["close":["modified":false,"target":["path":folder.path+"/out"]]])
        precondition(made?.action=="Created folder" && made?.pid==51 && other==nil && renamed?.action=="Renamed into location")
        precondition(inside?.action=="Created inside" && changed?.action=="Closed modified file" && readonly==nil)
        let old=BuildAudit(dependencies:240,cache:5,modified:Int64(Date().timeIntervalSince1970)-90000,manifest:true,lockfile:true)
        precondition(old.rebuildable==245 && old.eligible(now:Date(),active:false,recent:false,valid:true))
        precondition(!old.eligible(now:Date(),active:true,recent:false,valid:true) && !old.eligible(now:Date(),active:false,recent:true,valid:true) && !old.eligible(now:Date(),active:false,recent:false,valid:false))
        print("PASS • PID parent chain, path boundary, time limits, synthetic creation and rename events, user scoping, activity protections")
        let snap=tmp.appendingPathComponent("test.gz")
        let date=Date()
        precondition(fresh.writeSnapshot(snap,at:date))
        let cached=Storage(tmp.path,ScanControl(),cache:snap)!
        precondition(cached.restored && cached.count==fresh.count && cached.nodes[0].bytes==fresh.nodes[0].bytes)
        precondition(cached.nodes.indices.allSatisfy{cached.path($0)==fresh.path($0)})
        precondition(cached.query(Request(page:.big),c)==fresh.query(Request(page:.big),c))
        precondition(Storage(tmp.deletingLastPathComponent().path,c,cache:snap)==nil)
        let truncated=try FileHandle(forUpdating:snap)
        try truncated.truncate(atOffset:53)
        try truncated.close()
        precondition(Storage(tmp.path,c,cache:snap)==nil)
        print("PASS • restored hierarchy, file list, wrong root and damaged snapshot")
        c.stop();precondition(Storage(tmp.path,c)==nil)
        print("PASS • metadata, allocation, ownership, search, categories, links, cancellation and trash guards")
    }
}
