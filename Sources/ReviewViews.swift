import SwiftUI
import AppKit

struct Tile:Identifiable {
    let id:Int
    var bytes:Int64
    var rect=CGRect.zero
    static func layout(_ input:[Tile],in rect:CGRect)->[Tile] {
        if input.count<2 {return input.map{Tile(id:$0.id,bytes:$0.bytes,rect:rect)}}
        let sum=input.reduce(Int64(0)){$0+$1.bytes}
        var head=input[0].bytes,split=1
        while split<input.count-1 && abs(head+input[split].bytes-sum/2)<abs(head-sum/2){
            head+=input[split].bytes;split+=1
        }
        let width=rect.width>=rect.height
        let amount=(width ? rect.width:rect.height)*CGFloat(head)/CGFloat(max(1,sum))
        let (a,b)=rect.divided(atDistance:amount,from:width ? .minXEdge:.minYEdge)
        return layout(Array(input.prefix(split)),in:a)+layout(Array(input.dropFirst(split)),in:b)
    }
}
final class HoveredTile:ObservableObject {@Published var value:Int?}
struct StorageMap:View {
    @ObservedObject var m:StateModel
    let s:Storage
    var root:Int {m.req.folder}
    @StateObject private var hover=HoveredTile()
    var ancestors:[Int] {
        var result=[root],id=root
        while id>0 {id=Int(s.nodes[id].parent);result.append(id)}
        return result.reversed()
    }
    var items:[Tile] {
        var children=[Tile](),j=root+1
        while j<Int(s.nodes[root].end){
            let n=s.nodes[j]
            if n.bytes>0 {children.append(Tile(id:j,bytes:n.bytes))}
            j=Int(n.end)
        }
        children.sort{$0.bytes>$1.bytes}
        if children.count>m.mapLimit {
            let top=Array(children.prefix(m.mapLimit))
            return top+[Tile(id:-1,bytes:children.dropFirst(m.mapLimit).reduce(0){$0+$1.bytes})]
        }
        return children
    }
    func select(_ id:Int){
        if id<0 {m.open(root)}
        else if s.nodes[id].dir {m.navigate(Request(page:.map,folder:id))}
        else if m.req.page == .map {m.pickRow(id);m.inspectorOpen=true}
        else {m.selected=id}
    }
    func tile(_ item:Tile,_ index:Int)->some View {
        let rect=item.rect
        let label=item.id<0 ? "Other items":s.name(item.id)
        return Button{select(item.id)}label:{
            ZStack(alignment:.topLeading){
                RoundedRectangle(cornerRadius:7).fill(item.id<0 ? Color.gray.opacity(0.75):[Color(red:0.06,green:0.38,blue:0.70),Color(red:0.0,green:0.44,blue:0.41),Color.indigo,Color(red:0.55,green:0.30,blue:0.64),Color(red:0.65,green:0.35,blue:0.08),ink][index%6])
                if rect.width>56 && rect.height>30{
                    VStack(alignment:.leading,spacing:4){
                        Text(label).font(.headline).lineLimit(1).truncationMode(.middle)
                        if rect.height>62 {Text(size(item.bytes)).font(.callout.monospacedDigit())}
                    }.foregroundStyle(.white).padding(9)
                }
            }.frame(width:max(0,rect.width-3),height:max(0,rect.height-3)).clipped()
        }.buttonStyle(.plain)
            .overlay(RoundedRectangle(cornerRadius:7).stroke(hover.value==item.id ? berry:Color.clear,lineWidth:3))
            .onHover{hover.value=$0 ? item.id:nil}
            .accessibilityLabel(label+" "+size(item.bytes))
            .position(x:rect.midX,y:rect.midY).help(label+" • "+size(item.bytes))
    }
    var body:some View {
        let data=items
        VStack(alignment:.leading,spacing:14){
            HStack{
                Button("Up"){m.navigate(Request(page:.map,folder:Int(s.nodes[root].parent)))}.disabled(root==0)
                Text(size(s.nodes[root].bytes)).font(.headline).lineLimit(1)
                Spacer()
                Picker("",selection:$m.mapMode){Text("Tiles").tag("Tiles");Text("Radial").tag("Radial")}.labelsHidden().pickerStyle(.segmented).frame(width:142)
                Picker("",selection:$m.mapLimit){ForEach([8,12,24,48],id:\.self){n in Text("Top \(n)").tag(n)}}.frame(width:116)
                Button("List view"){m.open(root)}
            }
            ScrollView(.horizontal){
                HStack{
                    ForEach(ancestors,id:\.self){i in
                        Button(i==0 ? m.disk.name:s.name(i)){m.navigate(Request(page:.map,folder:i))}.buttonStyle(.link).disabled(i==root)
                        if i != root {Image(systemName:"chevron.right").font(.caption)}
                    }
                }
            }
            Text("Area represents allocated bytes. Click a folder to zoom in, a file to inspect it, or Other items for the full list.").foregroundStyle(muted)
            if !data.isEmpty {
                if m.mapMode=="Radial" {RadialView(data:data,s:s,root:root,select:select)}else{
                GeometryReader{g in
                    let tiles=Tile.layout(data,in:CGRect(origin:.zero,size:g.size))
                    ZStack(alignment:.topLeading){
                        ForEach(tiles.indices,id:\.self){i in tile(tiles[i],i)}
                    }
                }.frame(height:350)}
                VStack(spacing:0){
                    ForEach(data.filter{$0.id>=0}){t in
                        StorageRow(m:m,s:s,i:t.id,base:s.nodes[root].bytes)
                            .background(hover.value==t.id ? berry.opacity(0.1):.clear)
                            .onHover{hover.value=$0 ? t.id:nil}
                    }
                }.panel(8)
            }else{Text("No allocated regular file data here.").panel()}
        }
    }
}
struct DuplicateView:View {
    @ObservedObject var m:StateModel
    let s:Storage
    var body:some View {
        VStack(alignment:.leading,spacing:15){
            if m.duplicateCheck==nil {
                Text("Find identical local files").font(.title2.bold())
                Text(s.root==dataRoot || s.root==home ? "Mac and Home checks cover your Desktop, Documents, Downloads, Movies, Music and Pictures. Use Scan location to narrow the search." : "Checks the current folder and its subfolders.").foregroundStyle(muted)
                Text("Only this check reads file contents. It compares length, SHA-256 and the full data bytes. Hidden, cloud-flagged, linked and common package files are skipped. Metadata, tags and sidecars can differ.").fixedSize(horizontal:false,vertical:true)
                Label("Use Review to see both paths. Only you can confirm a move to Trash.",systemImage:"checkmark.shield").font(.callout.weight(.medium)).foregroundStyle(mint)
            }
            VStack(alignment:.leading,spacing:12){
                VStack(alignment:.leading,spacing:8){
                    Picker("",selection:$m.duplicateType){ForEach(["All files","Photos","Videos"],id:\.self){Text($0).tag($0)}}.pickerStyle(.segmented).frame(maxWidth:325)
                    HStack{
                    Picker("",selection:$m.duplicateMin){
                        ForEach([Int64(1),100_000,1_000_000,10_000_000,100_000_000,1_000_000_000],id:\.self){k in Text(k==1 ? "Any size":"≥ "+size(k)).tag(k)}
                    }.frame(width:130)
                    Spacer()
                    Button("Compare files"){m.compareFiles()}.buttonStyle(.borderedProminent).disabled(m.stale)
                    }
                }.disabled(m.running)
                if m.duplicateRunning {HStack{ProgressView().controlSize(.small);Text(m.duplicateStatus).lineLimit(1);Spacer();Button("Stop"){m.duplicateControl?.stop()}}}
                else if !m.duplicateStatus.isEmpty {Text(m.duplicateStatus)}
                if m.stale {Text("Rescan after a move to run a new comparison.").foregroundStyle(.orange)}
            }.panel()
            if let check=m.duplicateCheck {
                let groups=check.results.count
                let label=groups==1 ? "1 group":countText(groups)+" groups"
                Text(label+"   •   "+countText(check.checked)+" candidates   •   "+countText(check.skipped)+" skipped or changed").font(.headline)
                if check.results.isEmpty {
                    Label("No verified duplicates in this search. Try Any size or a different location.",systemImage:"doc.text.magnifyingglass").foregroundStyle(muted)
                } else {
                    Text("Review both paths before moving. Tidy rechecks the bytes and keeps a reference. Shared blocks can reduce space recovered.").foregroundStyle(muted).fixedSize(horizontal:false,vertical:true)
                }
                if !check.results.isEmpty {ComparePane(m:m,s:s)}
            }
        }
        .onChange(of:m.duplicateMin){_,_ in m.duplicateCheck=nil}
        .onChange(of:m.duplicateType){_,_ in m.duplicateCheck=nil}
    }
}
struct DeveloperPanel:View {
    @ObservedObject var m:StateModel
    var body:some View {
        VStack(alignment:.leading,spacing:10){
            Text("Build tools & caches").font(.headline)
            Text("Inspect ⓘ for eligible npm, pip and Xcode derived caches. Quit build tools first. Virtual environments, dependencies, archives, devices and Docker disks need review in their owning tools. Nested sizes overlap.").font(.callout).fixedSize(horizontal:false,vertical:true)
            HStack{
                Button("Docker usage"){m.loadSystem(true)}.disabled(m.dockerText=="Reading…")
                Button("Open Docker Desktop"){
                    let url=URL(fileURLWithPath:"/Applications/Docker.app")
                    NSWorkspace.shared.open(url)
                }
                Spacer()
                Text("Local Docker Desktop only").foregroundStyle(muted).font(.caption)
            }
            if !m.dockerText.isEmpty {
                ScrollView(.horizontal){Text(m.dockerText).font(.system(size:12,design:.monospaced)).textSelection(.enabled).fixedSize()}
            }
        }.panel()
    }
}
struct SnapshotView:View {
    @ObservedObject var m:StateModel
    var body:some View {
        VStack(alignment:.leading,spacing:15){
            Text("Time Machine & APFS").font(.title2.bold())
            Text("Read local snapshot records for a mounted volume. Both tools can list the same snapshot. Shared blocks make snapshot counts a poor estimate of recoverable space.").fixedSize(horizontal:false,vertical:true).foregroundStyle(muted)
            HStack{
                Picker("Volume",selection:$m.snapshotPath){
                    Text("Startup system").tag("/")
                    ForEach(m.drives){d in Text(d.name).tag(d.path)}
                }.frame(maxWidth:355)
                Spacer()
                Button("List snapshots"){m.loadSystem()}.disabled(m.snapshotText=="Reading…").buttonStyle(.borderedProminent)
            }.onChange(of:m.snapshotPath){_,_ in m.snapshotText=""}
            if !m.snapshotText.isEmpty {
                Text(m.snapshotText).font(.system(size:12,design:.monospaced)).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading).panel()
            }
            Label("Read-only. No snapshot thinning or deletion.",systemImage:"lock.shield").foregroundStyle(sea)
        }
    }
}
