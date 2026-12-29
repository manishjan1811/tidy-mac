import Foundation
import Darwin

// Import a user-started diagnostic stream. Unknown event layouts must never be
// labeled as creator events. No unfiltered event or command line is written out.
struct TraceEvent:Codable,Hashable {
    var folderID:String
    var time:Date
    var pid:Int
    var parent:Int
    var executable:String
    var action:String
    var key:String {"\(folderID)|\(pid)|\(action)|\(executable)"}
    static func decode(_ data:Data,prefix:String,uid:UInt32)->Self? {
        typealias Object=[String:Any]
        guard let record=try? JSONSerialization.jsonObject(with:data) as? Object,
              let process=record["process"] as? Object,let token=process["audit_token"] as? Object,
              let pid=token["pid"] as? Int,pid>0,let user=token["euid"] as? Int,user==Int(uid),
              let binary=process["executable"] as? Object,let exe=binary["path"] as? String,
              let event=record["event"] as? Object else{return nil}
        var path:String?,action=""
        if let close=event["close"] as? Object,close["modified"] as? Bool==true,
           let target=close["target"] as? Object {
            path=target["path"] as? String;action="Closed modified file"
        }else if let change=(event["create"] ?? event["rename"]) as? Object,let dest=change["destination"] as? Object {
            if let file=dest["existing_file"] as? Object {
                path=file["path"] as? String
            }else if let fresh=dest["new_path"] as? Object,let dir=fresh["dir"] as? Object,
                     let base=dir["path"] as? String,let name=fresh["filename"] as? String,!name.contains("/"){
                path=base+"/"+name
            }
            action=event["create"] == nil ? "Rename":"Create"
        }
        guard let path,let parts=WorkspaceFolder.parts(path),parts.name.hasPrefix(prefix),
              let folder=WorkspaceFolder.read(parts.name) else{return nil}
        if action=="Create" {action=parts.root ? "Created folder":"Created inside"}
        else if action=="Rename" {action=parts.root ? "Renamed into location":"Renamed inside"}
        else if parts.root {return nil}
        return TraceEvent(folderID:folder.id,time:Date(),pid:pid,parent:process["ppid"] as? Int ?? 0,executable:exe,action:action)
    }
}
