import Foundation

struct Journal {
    var folder=storageBase
    var file:URL {folder.appendingPathComponent("measurements.json")}
    var reports:URL {folder.appendingPathComponent("Weekly",isDirectory:true)}
    func load()throws->[Sample] {
        guard FileManager.default.fileExists(atPath:file.path) else{return []}
        return try JSONDecoder().decode([Sample].self,from:Data(contentsOf:file))
    }
    static func keep(_ input:[Sample])->[Sample] {
        let ordered=input.sorted{$0.date>$1.date}
        guard let latest=ordered.first else{return []}
        var days=Set<Date>(), recent=0
        let filtered=ordered.filter{ p in
            let age=latest.date.timeIntervalSince(p.date)
            if age>56*86400 {return false}
            if age<7*86400 && recent<90 {recent+=1;return true}
            return days.insert(Calendar.current.startOfDay(for:p.date)).inserted
        }
        return filtered.reversed()
    }
    func save(_ samples:[Sample])throws{
        try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        try JSONEncoder().encode(samples).write(to:file,options:.atomic)
    }
    func report(_ samples:[Sample],reuseIfCurrent:Bool=false)throws->URL? {
        guard let sample=samples.last else{return nil}
        let cal=Calendar(identifier:.iso8601)
        let week=cal.component(.weekOfYear,from:sample.date)
        let year=cal.component(.yearForWeekOfYear,from:sample.date)
        let url=reports.appendingPathComponent(String(format:"%d-W%02d.txt",year,week))
        if reuseIfCurrent,let time=try? url.resourceValues(forKeys:[.contentModificationDateKey]).contentModificationDate,
           let historyDate=try? file.resourceValues(forKeys:[.contentModificationDateKey]).contentModificationDate,
           time>=historyDate {return url}
        try FileManager.default.createDirectory(at:reports,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        let first=cal.dateInterval(of:.weekOfYear,for:sample.date)!.start
        let cmp=Comparison(samples.filter{$0.date>=first},days:7)
        var text="Tidy  /  Week \(week), \(year)\n"
        text+="From \(cmp.samples.first!.date.formatted()) to \(sample.date.formatted()) • \(cmp.samples.count) readings\n"
        text+="Visible files   \(size(sample.total))     Free   \(size(sample.free))     Recorded scanner codes   \(sample.errors)\n"
        text+="Measured folder changes. Nested paths overlap. A change in access or cloud residency can affect totals.\n"
        if cmp.samples.count<2 {text+="Baseline only. Another measurement is needed to calculate growth.\n"}
        for group in ["Pinned","Projects","Apps","Codex","Temp","Temp patterns","Editing","Developer","Folders"] {
            let rows=cmp.lines.filter{$0.point.group==group}.prefix(20)
            if rows.isEmpty {continue}
            text+="\n\(group.uppercased())\nChange   |   Total   |   Growth intervals of 1 MB or more   |   Location\n"
            for row in rows {
                let clean=row.id.components(separatedBy:.newlines).joined(separator:" ")
                text+="\(row.delta.map(signedSize) ?? (row.point.partial ? "Partial":"Uncompared"))   |   \(size(row.point.bytes))   |   \(row.hits)   |   \(clean)\n"
            }
        }
        try text.write(to:url,atomically:true,encoding:.utf8)
        return url
    }
}

enum SystemRead {
    static func output(_ tool:String,_ args:[String])->String {
        let proc=Process(),pipe=Pipe()
        proc.executableURL=URL(fileURLWithPath:tool)
        proc.arguments=args
        proc.standardOutput=pipe;proc.standardError=pipe
        do {
            try proc.run()
            DispatchQueue.global().asyncAfter(deadline:.now()+30){if proc.isRunning {proc.terminate()}}
            let data=pipe.fileHandleForReading.readDataToEndOfFile()
            proc.waitUntilExit()
            let result=String(decoding:data.prefix(40000),as:UTF8.self).trimmingCharacters(in:.whitespacesAndNewlines)
            if proc.terminationStatus != 0 {return "Unavailable • "+result}
            return result.isEmpty ? "No records returned.":result
        }catch{return error.localizedDescription}
    }
    static func snapshots(_ path:String)->String {
        let apfs=output("/usr/sbin/diskutil",["apfs","listSnapshots",path])
        let tm=output("/usr/bin/tmutil",["listlocalsnapshots",path])
        let list=tm.components(separatedBy:.newlines).filter{$0.hasPrefix("com.apple.TimeMachine.")}
        return "TIME MACHINE   /   "+(tm.hasPrefix("Unavailable") ? "Unavailable":"\(list.count) local records")+"\n"+tm+"\n\nAPFS   /   "+path+"\n"+apfs
    }
    static func docker()->String {
        let cli="/Applications/Docker.app/Contents/Resources/bin/docker"
        guard FileManager.default.isExecutableFile(atPath:cli) else{return "Docker Desktop CLI is not installed in Applications."}
        let sock=home+"/.docker/run/docker.sock"
        guard FileManager.default.fileExists(atPath:sock) else{return "Local Docker Desktop socket unavailable. Open Docker Desktop and try again."}
        return output(cli,["--host","unix://"+sock,"system","df"])
    }
}
