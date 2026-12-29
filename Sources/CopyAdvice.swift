import SwiftUI
import Darwin

enum CopyAdvice:Equatable {
    case keep, candidate, review(String), blocked(String), moved
    var title:String {
        switch self {
        case .keep:return "Keep this copy"
        case .candidate:return "Can move to Trash"
        case .review:return "Review first"
        case .blocked:return "Move unavailable"
        case .moved:return "Moved to Trash"
        }
    }
    var color:Color {
        switch self {
        case .keep,.blocked:return accent
        case .candidate:return mint
        case .review:return amber
        case .moved:return muted
        }
    }
    var icon:String {
        switch self {
        case .keep:return "lock.fill"
        case .candidate:return "checkmark.circle.fill"
        case .review:return "exclamationmark.triangle.fill"
        case .blocked:return "shield.fill"
        case .moved:return "trash"
        }
    }
    var reason:String {
        switch self {
        case .keep:return "Locked for this scan. Earliest modified, then first by path for ties. It may not be the original."
        case .candidate:return "Exact extra copy. Move it only if no app or project needs this path."
        case .review(let reason),.blocked(let reason):return reason
        case .moved:return "Use Put Back in Finder if available. Refresh the scan to update totals."
        }
    }
    static func matching(_ path:String,keeper:String)->CopyAdvice {
        let file=URL(fileURLWithPath:path),ref=URL(fileURLWithPath:keeper)
        guard file.pathExtension.lowercased()==ref.pathExtension.lowercased() else {
            return .review("Same bytes, different file types. Check which name your apps use.")
        }
        guard file.deletingLastPathComponent()==ref.deletingLastPathComponent() else {
            return .review("Same bytes in different folders. This may be a backup or linked project file.")
        }
        let base=ref.deletingPathExtension().lastPathComponent.lowercased()
        let extra=file.deletingPathExtension().lastPathComponent.lowercased()
        let suffix=String(extra.dropFirst(base.count))
        guard !base.isEmpty,extra.hasPrefix(base),
              suffix.range(of:#"^ (copy( [0-9]+)?|\([0-9]+\))$"#,options:.regularExpression) != nil else {
            return .review("Identical contents, different names. Check for references to this filename.")
        }
        // Read metadata only for likely extra copies. A data-fork match does not cover it.
        for key in ["com.apple.ResourceFork","com.apple.metadata:_kMDItemUserTags","com.apple.metadata:kMDItemFinderComment"] {
            if getxattr(path,key,nil,0,0,XATTR_NOFOLLOW) >= 0 || errno != ENOATTR {
                return .review("Tags, comments or extra file data may differ. Check Finder before moving.")
            }
        }
        for ext in ["xmp","aae","srt","vtt"] {
            if FileManager.default.fileExists(atPath:file.deletingPathExtension().appendingPathExtension(ext).path) {
                return .review("A companion file uses this name. Check edits or subtitles first.")
            }
        }
        return .candidate
    }
}

extension StateModel {
    func advice(_ s:Storage,_ i:Int,block:String?)->CopyAdvice {
        if wasMoved(i,s){return .moved}
        if protectedCopy[i]==i {return .keep}
        if let block {return .blocked(block)}
        if s.nodes[i].file,protectedCopy[i]==nil,let (area,_)=Storage.folderArea(s.path(i)),area == .scratch || area == .cache {
            return .review("Temporary and cache files can hold active work. Close the owner, check the preview and confirm only if this file is no longer needed.")
        }
        if s.nodes[i].dir {
            let area=Storage.folderArea(s.path(i))?.0
            if area == .scratch || area == .cache {return .review("This may include unsaved work, offline data or active builds. Quit the owner first. Tidy checks contents and open handles before moving the folder.")}
            return .review("Includes every nested item. Check backups and project links. Tidy checks contents and open handles before moving.")
        }
        guard let ref=protectedCopy[i] else {
            return .review("No verified match for this item in this scan. Check the contents and backup before moving.")
        }
        return .matching(s.path(i),keeper:s.path(ref))
    }
    func trashPrompt(_ s:Storage,_ i:Int)->String {
        var text="Move to Trash\n"+s.path(i)
        if s.nodes[i].dir {
            text+="\n\nIncludes all "+countText(Int(s.nodes[i].end)-i-1)+" nested items. Close apps using them and check for original work."
        } else if let ref=protectedCopy[i],ref != i {
            text+="\n\nKeep on Mac\n"+s.path(ref)+"\n\nTidy will compare both files again. Check project links, tags and companion files first."
        } else {
            text+="\n\nConfirm that you have a backup or no longer need this item."
        }
        return text+"\n\n"+size(s.nodes[i].bytes)+" on disk. Trash stays recoverable until emptied."
    }
}

struct SafetyNote:View {
    let advice:CopyAdvice
    var body:some View {
        HStack(alignment:.firstTextBaseline,spacing:10){
            Label(advice.title,systemImage:advice.icon).font(.callout.weight(.semibold))
                .foregroundStyle(advice.color).fixedSize()
            Text(advice.reason).font(.callout).foregroundStyle(muted)
                .fixedSize(horizontal:false,vertical:true)
        }.frame(maxWidth:.infinity,alignment:.leading)
    }
}

struct CopyRow:View {
    @ObservedObject var m:StateModel
    let s:Storage
    let id:Int
    let length:Int64
    var body:some View {
        VStack(alignment:.leading,spacing:2){
            StorageRow(m:m,s:s,i:id,base:length)
            HStack(alignment:.firstTextBaseline,spacing:10){
                SafetyNote(advice:m.advice(s,id,block:m.blocked(s,id)))
                Button("Review…"){m.dismissPreview();m.selected=id}
                    .help("Inspect both paths and review Trash eligibility")
                    .disabled(m.moved.contains(id))
            }.padding(.horizontal,10).padding(.bottom,8)
        }
    }
}
