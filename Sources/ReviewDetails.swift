import SwiftUI
import AppKit
import QuickLookThumbnailing

struct ProtectionButton:View {
    @ObservedObject var m:StateModel
    let path:String
    var body:some View {
        if let exact=m.guarded.first(where:{canonical($0)==canonical(path)}) {
            Button("Unprotect"){m.unprotect(exact)}.help("Remove this Tidy rule. The item stays in place.")
        }else if m.protectedPath(path) {
            Button("Manage protection"){m.selected=nil;m.go(.guarded)}
        }else{
            Button("Protect"){m.protect(path)}
        }
    }
}
struct ProtectionInfo:View {
    @ObservedObject var m:StateModel
    let path:String
    var body:some View {
        VStack(alignment:.leading,spacing:4){
            ForEach(m.guarded.filter{overlaps(canonical($0),canonical(path))},id:\.self){p in
                Label(canonical(p)==canonical(path) ? "Protected by Tidy":"Overlapping protection rule",systemImage:"lock.fill")
                    .font(.headline).foregroundStyle(mint)
                Text(p).font(.caption).foregroundStyle(muted).textSelection(.enabled).fixedSize(horizontal:false,vertical:true)
            }
        }
    }
}

struct SelectionSheet:View {
    @ObservedObject var m:StateModel
    let s:Storage
    @StateObject private var confirm=HoverState()
    var ids:[Int] {m.checked.sorted()}
    var body:some View {
        VStack(alignment:.leading,spacing:14){
            Text("Review selection").font(.title.bold())
            Text("\(ids.count) items · \(size(m.checkedBytes)) allocated").font(.headline).monospacedDigit()
            Text("Folders include all nested files. Check project links, originals and backups. Shared blocks may reduce the space you recover.").foregroundStyle(muted).fixedSize(horizontal:false,vertical:true)
            Divider()
            ScrollView{
                LazyVStack(alignment:.leading,spacing:12){
                    ForEach(ids,id:\.self){i in
                        HStack(alignment:.top,spacing:12){
                            Image(systemName:s.nodes[i].dir ? "folder.fill":"doc.fill").font(.title2).foregroundStyle(berry)
                            VStack(alignment:.leading,spacing:5){
                                Text(s.name(i)).font(.headline)
                                Text(s.path(i)).font(.callout).textSelection(.enabled).fixedSize(horizontal:false,vertical:true)
                                if s.nodes[i].dir {Text("Includes \(Int(s.nodes[i].end)-i-1) nested entries").foregroundStyle(amber)}
                                if let reference=m.protectedCopy[i],reference != i {
                                    Text("Keep on Mac · "+s.path(reference)).foregroundStyle(mint).textSelection(.enabled)
                                }
                                if let problem=m.batchIssues[i] {Label(problem,systemImage:"lock.fill").foregroundStyle(amber)}
                                else {Text(s.advice(i)).font(.callout).foregroundStyle(muted)}
                            }
                            Spacer()
                            Text(size(s.nodes[i].bytes)).monospacedDigit()
                            Button("Finder"){m.reveal(i)}
                            Button{m.checked.remove(i);m.batchIssues.removeValue(forKey:i)}label:{Image(systemName:"minus.circle")}.disabled(m.checkingBatch).help("Remove from selection").accessibilityLabel("Remove "+s.name(i)+" from selection")
                        }
                        Divider()
                    }
                }
            }
            if m.checkingBatch {HStack {ProgressView().controlSize(.small);Text("Checking folder contents…")}}
            else if !m.batchIssues.isEmpty {Text("Remove blocked items from the selection to continue.").foregroundStyle(amber)}
            HStack {
                Button("Cancel"){m.batchOpen=false}.keyboardShortcut(.cancelAction)
                Button("Save for review"){
                    for i in ids where !m.basket.contains(s.path(i)) {m.review(s.path(i))}
                    m.batchOpen=false
                }.disabled(ids.isEmpty || m.checkingBatch)
                Button("Protect"){
                    for i in ids {m.protect(s.path(i))}
                    m.batchOpen=false
                }.disabled(ids.isEmpty || m.checkingBatch)
                Spacer()
                Button("Move to Trash…",role:.destructive){confirm.active=true}
                    .disabled(ids.isEmpty || m.running || !m.batchIssues.isEmpty)
            }.controlSize(.large)
        }.padding(22).frame(width:760,height:530)
            .alert("Move \(ids.count) reviewed items to Trash?",isPresented:$confirm.active){
                Button("Cancel",role:.cancel){}
                Button("Move to Trash",role:.destructive){m.moveConfirmed(ids,in:s)}
            }message:{
                Text("This includes the contents of every selected folder. Tidy rechecks each item, stops on failure and leaves Trash recoverable. No automatic emptying.")
            }
    }
}

struct CheckItem:View {
    @ObservedObject var m:StateModel
    let s:Storage
    let i:Int
    var body:some View {
        let included=m.checked.contains{$0<i && s.nodes[$0].end>i}
        let locked=included || m.protectedPath(s.path(i)) || m.protectedCopy[i]==i || m.wasMoved(i,s)
        let on=m.checked.contains(i)
        Button{m.toggleItem(i,range:NSApp.currentEvent?.modifierFlags.contains(.shift)==true)}label:{
            Image(systemName:included ? "minus.square.fill":locked ? "lock.fill":on ? "checkmark.square.fill":"square")
                .font(.system(size:16)).frame(width:22,height:26)
                .foregroundStyle(locked ? muted:on ? berry:Color(rgb:0x797582))
        }.buttonStyle(.plain).disabled(locked || m.cacheBusy)
            .help(included ? "Included with a selected folder":locked ? "Inspect this protected item":"Select without opening")
            .accessibilityLabel("Select "+s.name(i)).accessibilityValue(included ? "Included with parent":locked ? "Protected":on ? "Selected":"Not selected")
    }
}

struct SideInspector:View {
    @ObservedObject var m:StateModel
    let s:Storage
    @StateObject private var preview=HoverState()
    func pair(_ label:String,_ value:String)->some View {
        HStack(alignment:.firstTextBaseline){
            Text(label).foregroundStyle(muted)
            Spacer()
            Text(value).monospacedDigit().textSelection(.enabled).multilineTextAlignment(.trailing)
        }.font(.callout)
    }
    @ViewBuilder func item(_ id:Int)->some View {
        let n=s.nodes[id],path=s.path(id)
        let block=m.blocked(s,id)
        let url=n.file && !m.wasMoved(id,s) ? s.previewable(id):nil
        VStack(alignment:.leading,spacing:11){
            if preview.active,let url {
                MediaPreview(url:url).frame(height:176).id(url)
            }else if let url,photoTypes.contains(url.pathExtension.lowercased()){
                FileThumb(url:url,edge:148).frame(maxWidth:.infinity)
            }else if n.cloud || n.mount || n.linked || n.issue != 0 {
                Image(systemName:n.cloud ? "icloud":"lock").font(.largeTitle).foregroundStyle(berry)
            }else{
                Image(nsImage:NSWorkspace.shared.icon(forFile:path)).resizable().scaledToFit()
                    .frame(width:66,height:66).frame(maxWidth:.infinity)
            }
            Text(s.name(id)).font(.system(size:16,weight:.semibold)).textSelection(.enabled).fixedSize(horizontal:false,vertical:true)
            Text(path).font(.system(size:12)).foregroundStyle(muted).textSelection(.enabled).fixedSize(horizontal:false,vertical:true)
            HStack{
                if url != nil {Button(preview.active ? "Hide preview":"Preview"){preview.active.toggle()}.help("Inline Quick Look")}
                if n.dir {Button("Explore"){m.open(id)}.disabled(n.mount || n.cloud)}
                Button("Full details"){m.dismissPreview();m.selected=id}
            }
            Divider()
            pair("On disk",size(n.bytes))
            pair("Logical size",size(n.logical))
            pair("Owner",m.username(n.uid))
            pair("Category",n.category)
            if n.dir {pair("Nested items",countText(Int(n.end)-id-1))}
            if let url {
                pair("Type",url.pathExtension.uppercased().nonempty ?? "File")
                if let date=try? url.resourceValues(forKeys:[.creationDateKey]).creationDate {pair("Created",date.formatted(date:.abbreviated,time:.shortened))}
            }
            if n.modified>0 {pair("Modified",Date(timeIntervalSince1970:Double(n.modified)).formatted(date:.abbreviated,time:.shortened))}
            if n.partial && n.dir {CoverageDetails(m:m,s:s,i:id)}
            else if let w=n.warning {pair("Coverage",w)}
            if s.cloudSpans.contains(where:{$0.contains(id)}) {pair("Cloud",n.cloud ? "Online only":"Synced location")}
            if let f=m.watch.folders.first(where:{path==$0.path || path.hasPrefix($0.path+"/")}) {
                if let link=m.watch.links[f.id] {pair("Project",link.workspace)}
                if let hit=m.watch.live.hits[f.id]?.first {pair("Sampled use",hit.chain)}
                Button("Process evidence"){m.watch.expanded=f.id;m.go(.processes)}
            }
            if let ref=m.protectedCopy[id],ref != id {
                Text("Keep on Mac").font(.headline)
                Text(s.path(ref)).font(.callout).textSelection(.enabled)
                Button("Show kept copy"){m.reveal(ref)}
            }
            if m.protectedPath(path){ProtectionInfo(m:m,path:path)}
            let advice=m.advice(s,id,block:block)
            Label(advice.title,systemImage:advice.icon).font(.headline).foregroundStyle(advice.color)
            Text(advice.reason).font(.callout).fixedSize(horizontal:false,vertical:true)
            Text(s.advice(id)).font(.callout).foregroundStyle(muted).fixedSize(horizontal:false,vertical:true)
            HStack{Button("Copy path"){m.copyPath(id)};Button("Finder"){m.reveal(id)}}
        }
    }
    var body:some View {
        VStack(spacing:0){
            HStack {Text("Inspector").font(.headline);Spacer();Button{m.inspectorOpen=false}label:{Image(systemName:"sidebar.right")}.buttonStyle(.plain).accessibilityLabel("Hide inspector")}.padding(16)
            Divider()
            if let i=m.focusRow,s.nodes.indices.contains(i) {
                ScrollView{item(i).padding(16)}.id(i)
                Divider()
                VStack(alignment:.leading,spacing:8){
                    if let why=m.blocked(s,i) ?? m.moveWait {
                        Label(why,systemImage:"lock.fill").font(.caption).foregroundStyle(muted).fixedSize(horizontal:false,vertical:true)
                    }
                    ProtectionButton(m:m,path:s.path(i))
                    Button("Move to Trash…",role:.destructive){m.requestMove(s,i)}
                        .disabled(m.running || m.blocked(s,i) != nil).help(m.blocked(s,i) ?? m.moveWait ?? "Review this move before confirming")
                }.frame(maxWidth:.infinity,alignment:.leading).padding(12)
            }else{
                Spacer()
                StudioArt(hub:m.activeHub,edge:116)
                Text("Select an item").font(.headline)
                Text("See its path, size and safety checks. Press Space on a file to preview.").foregroundStyle(muted).multilineTextAlignment(.center).padding()
                Spacer()
            }
        }.frame(maxWidth:.infinity,maxHeight:.infinity).background(paper).onChange(of:m.focusRow){_,_ in preview.active=false}
    }
}

private final class ThumbnailState:ObservableObject {
    @Published var image:NSImage?
    private var pending:QLThumbnailGenerator.Request?
    func load(_ url:URL,_ edge:CGFloat){
        cancel()
        let request=QLThumbnailGenerator.Request(fileAt:url,size:CGSize(width:edge,height:edge),scale:2,representationTypes:.all)
        pending=request
        QLThumbnailGenerator.shared.generateBestRepresentation(for:request){[weak self] result,_ in
            DispatchQueue.main.async{
                guard let self,self.pending===request else{return}
                self.image=result?.nsImage
            }
        }
    }
    func cancel(){if let pending {QLThumbnailGenerator.shared.cancel(pending)};pending=nil;image=nil}
}
struct FileThumb:View {
    let url:URL
    let edge:CGFloat
    @StateObject private var state=ThumbnailState()
    var body:some View {
        Group{
            if let image=state.image {Image(nsImage:image).resizable().scaledToFit()}
            else {Image(systemName:"photo").foregroundStyle(muted)}
        }.frame(width:edge,height:edge)
            .onAppear{state.load(url,edge)}.onChange(of:url){_,u in state.load(u,edge)}
            .onDisappear{state.cancel()}.accessibilityHidden(true)
    }
}

private final class CoverageText:ObservableObject {
    @Published var text="Counting skipped entries…"
}
struct CoverageDetails:View {
    @ObservedObject var m:StateModel
    let s:Storage
    let i:Int
    @StateObject private var state=CoverageText()
    var body:some View {
        VStack(alignment:.leading,spacing:5){
            Label("Partial coverage",systemImage:"info.circle.fill").font(.headline).foregroundStyle(amber)
            Text(state.text).font(.callout.weight(.medium)).fixedSize(horizontal:false,vertical:true)
            Text("One skipped item marks its parent folders partial. Online-only content stays in the cloud.").font(.caption).foregroundStyle(muted).fixedSize(horizontal:false,vertical:true)
            Button("Scan coverage"){m.selected=nil;m.go(.gaps)}
        }.frame(maxWidth:.infinity,alignment:.leading).panel(12)
            .task(id:i){
                let worker=Task.detached(priority:.utility){s.coverageNote(i)}
                let note=await withTaskCancellationHandler(operation:{await worker.value},onCancel:{worker.cancel()})
                if !Task.isCancelled {state.text=note}
            }
    }
}
