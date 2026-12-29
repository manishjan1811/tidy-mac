import SwiftUI
import AppKit

// A precautionary path rule for Tidy, including descendants and parent folder selections.
func canonical(_ p:String)->String {
    let path=normalPath(URL(fileURLWithPath:p).standardizedFileURL.resolvingSymlinksInPath().path)
    let c=path.precomposedStringWithCanonicalMapping.lowercased()
    // Foundation may preserve a short alias when the saved target is offline.
    return ["/tmp","/var","/etc"].contains(where:{c==$0 || c.hasPrefix($0+"/")}) ? "/private"+c : c
}
func overlaps(_ a:String,_ b:String)->Bool {
    let x=a.precomposedStringWithCanonicalMapping.lowercased(),y=b.precomposedStringWithCanonicalMapping.lowercased()
    return x==y || x=="/" || y=="/" || x.hasPrefix(y+"/") || y.hasPrefix(x+"/")
}
extension StateModel {
    func protectedPath(_ value:String)->Bool {
        guard !guarded.isEmpty else{return false}
        let normalized=canonical(value)
        return guarded.contains{overlaps(canonical($0),normalized)}
    }
    func protect(_ value:String){
        if !guarded.contains(value){guarded.append(value)}
        if let s=storage {checked=checked.filter{!overlaps(canonical(value),canonical(s.path($0)))}}
        let normalized=canonical(value)
        basket.removeAll{overlaps(canonical($0),normalized)}
        saveLists()
    }
    func saveLists(){
        UserDefaults.standard.set(basket,forKey:"tidy.review")
        UserDefaults.standard.set(guarded,forKey:"tidy.keep")
    }
    func review(_ value:String){
        if basket.contains(value){basket.removeAll{$0==value};saveLists();return}
        let normalized=canonical(value)
        guard !protectedPath(value),!basket.contains(where:{overlaps(canonical($0),normalized)}) else{
            selected=nil;message="This path overlaps a protected item or a saved location.";return
        }
        basket.append(value);saveLists()
    }
    func addLocation(_ protecting:Bool){
        let p=NSOpenPanel()
        p.canChooseFiles=true;p.canChooseDirectories=true;p.showsHiddenFiles=true;p.prompt=protecting ? "Protect":"Save for review"
        p.allowsMultipleSelection=true
        if p.runModal() == .OK {
            for url in p.urls {
                if protecting {protect(url.path)}
                else if !basket.contains(url.path){review(url.path)}
            }
        }
    }
}
struct SavedPlaces:View {
    @ObservedObject var m:StateModel
    let protecting:Bool
    var body:some View {
        let paths=m.sortedPaths(protecting ? m.guarded:m.basket)
        let hue=protecting ? mint:amber
        VStack(alignment:.leading,spacing:17){
            HStack(spacing:18){
                TintGlyph(icon:protecting ? "checkmark.shield.fill":"tray.full.fill",color:hue,edge:57)
                VStack(alignment:.leading,spacing:7){
                    Text(protecting ? "Protected locations":"Saved for review").font(.title2.bold())
                    Text(protecting ? "Tidy blocks review and Trash actions for these paths and their contents. Protection doesn’t change Finder permissions or scan for malware." : "Collect paths from different scans in one place. Removing a path here only takes it off this list.").foregroundStyle(muted).fixedSize(horizontal:false,vertical:true)
                }
                Spacer()
                Button(protecting ? "Protect location…":"Add location…"){m.addLocation(protecting)}.controlSize(.large)
            }.panel(20)
            if paths.isEmpty {
                VStack(spacing:13){
                    Image(systemName:protecting ? "folder.badge.plus":"tray").foregroundStyle(hue).font(.system(size:35))
                    Text(!m.managerSearch.isEmpty ? "No matching paths":protecting ? "Choose files or folders to keep":"No saved items yet").font(.headline)
                    Text(protecting ? "Start with projects, originals or client work." : "After a scan, use the bookmark beside a file or folder.").foregroundStyle(muted)
                }.frame(maxWidth:.infinity).padding(.vertical,60)
            }else{
                heading(paths.count==1 ? "1 location":"\(paths.count) locations")
                LazyVStack(spacing:10){
                    ForEach(paths,id:\.self){p in
                        HStack(spacing:14){
                            TintGlyph(icon:protecting ? "lock.fill":"bookmark.fill",color:hue)
                            VStack(alignment:.leading,spacing:3){Text(leaf(p)).bold();Text(shortPath(p)).lineLimit(2).font(.callout).foregroundStyle(muted).textSelection(.enabled)}
                            Spacer()
                            if !protecting {Button("Inspect"){m.inspectSaved(p)}}
                            Button("Finder"){NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath:p)])}
                            if !protecting {Button("Protect"){m.protect(p)}}
                            Button(protecting ? "Unprotect":"Unsave"){if protecting{m.unprotect(p)}else{m.review(p)}}
                        }.panel()
                    }
                }
            }
            Label("Saved on this Mac. No files are moved or deleted.",systemImage:"lock").font(.callout).foregroundStyle(muted)
        }
    }
}
