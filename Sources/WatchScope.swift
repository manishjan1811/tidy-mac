import Foundation
import Darwin

func safePrefix(_ value:String)->Bool {
    value.range(of:"^[A-Za-z0-9][A-Za-z0-9._-]{1,63}$",options:.regularExpression) != nil && !value.contains("\n")
}

struct WorkspaceFolder:Codable,Identifiable,Hashable {
    let name:String
    let inode:UInt64
    let birth:Double
    var path:String {"/private/tmp/"+name}
    var id:String {"\(name)#\(inode)#\(birth)"}
    static func read(_ name:String)->Self? {
        guard !name.isEmpty,!name.contains("/"),name != ".",name != ".." else{return nil}
        var st=stat()
        guard lstat("/private/tmp/"+name,&st)==0,(st.st_mode & S_IFMT)==S_IFDIR,st.st_uid==getuid() else{return nil}
        return Self(name:name,inode:st.st_ino,birth:Double(st.st_birthtimespec.tv_sec)+Double(st.st_birthtimespec.tv_nsec)/1e9)
    }
    static func list(_ prefix:String)throws->[Self] {
        guard safePrefix(prefix) else{throw CocoaError(.fileReadInvalidFileName)}
        return try FileManager.default.contentsOfDirectory(atPath:"/private/tmp").filter{$0.hasPrefix(prefix)}.compactMap{read($0)}.sorted{$0.birth>$1.birth}
    }
    static func parts(_ input:String)->(name:String,root:Bool)? {
        let p=input.hasPrefix("/private/tmp/") ? String(input.dropFirst(8)):input
        guard p.hasPrefix("/tmp/") else{return nil}
        let parts=p.dropFirst(5).split(separator:"/",maxSplits:1)
        guard let n=parts.first, n != ".", n != ".." else{return nil}
        return (String(n),parts.count==1)
    }
}

