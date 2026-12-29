import Foundation
import Darwin

@main struct EventReader {
    static func main() throws {
        let dir=FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Tidy Native")
        let selected=try String(contentsOf:dir.appendingPathComponent("trace-prefix.txt"),encoding:.utf8)
        guard getuid() != 0,safePrefix(selected) else{print("Invalid scope. Use the Tidy app to start this diagnostic.");return}
        let result=dir.appendingPathComponent("trace-events.json")
        var events=((try? JSONDecoder().decode([TraceEvent].self,from:Data(contentsOf:result))) ?? []).filter{Date().timeIntervalSince($0.time)<604800}
        var lastWrite=Date.distantPast,dirty=false
        func save()throws{
            guard dirty else{return}
            events=Array(events.suffix(1500))
            try JSONEncoder().encode(events).write(to:result,options:.atomic)
            lastWrite=Date();dirty=false
        }
        print("Watching /private/tmp/"+selected+"* owned by this user. Control-C stops capture.")
        var seen=Set<String>()
        while let line=readLine() {
            if dirty && Date().timeIntervalSince(lastWrite)>2 {try save()}
            guard line.contains(selected),let event=TraceEvent.decode(Data(line.utf8),prefix:selected,uid:getuid()) else{continue}
            let key=event.key
            if seen.contains(key),let index=events.lastIndex(where:{$0.key==key}) {
                if event.time.timeIntervalSince(events[index].time)<30 {continue}
                events.remove(at:index)
            }
            seen.insert(key);events.append(event);dirty=true
            if event.action=="Created folder" || Date().timeIntervalSince(lastWrite)>2 {try save()}
        }
        try save()
    }
}
