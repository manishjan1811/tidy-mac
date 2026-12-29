import SwiftUI
import Quartz
import Darwin

extension Storage {
    func previewable(_ i:Int)->URL?{
        let n=nodes[i]
        guard n.file,!n.cloud,!n.linked,!n.mount,n.issue==0,n.logical>0 else{return nil}
        let path=self.path(i),url=URL(fileURLWithPath:path)
        // Ask Quick Look about all regular, readable local files, including synced
        // copies that are already resident. Never request a placeholder download.
        let physical=(path.hasPrefix("/var/") || path.hasPrefix("/tmp/")) ? "/private"+path:path
        var st=stat()
        guard lstat(path,&st)==0,st.st_dev==device,st.st_ino==n.ino,st.st_uid==n.uid,st.st_size==n.logical,
              st.st_mtimespec.tv_sec==n.modified,(st.st_mode&S_IFMT)==S_IFREG,
              st.st_flags & UInt32(SF_DATALESS)==0,access(path,R_OK)==0 else{return nil}
        let fd=Darwin.open(physical,O_EVTONLY|O_CLOEXEC|O_NOFOLLOW_ANY)
        guard fd>=0 else{return nil}
        defer{Darwin.close(fd)}
        guard fstat(fd,&st)==0,st.st_ino==n.ino,st.st_dev==device,st.st_flags & UInt32(SF_DATALESS)==0 else{return nil}
        if FileManager.default.isUbiquitousItem(at:url) {
            guard let status=try? url.resourceValues(forKeys:[.ubiquitousItemDownloadingStatusKey]).ubiquitousItemDownloadingStatus,
                  status == .current || status == .downloaded else{return nil}
        }
        return url
    }
}
struct MediaPreview:NSViewRepresentable {
    let url:URL
    func makeNSView(context:Context)->QLPreviewView {
        let v=QLPreviewView(frame:.zero)!
        v.shouldCloseWithWindow=false
        v.previewItem=url as NSURL
        return v
    }
    func updateNSView(_ view:QLPreviewView,context:Context){}
    static func dismantleNSView(_ view:QLPreviewView,coordinator:()){view.close()}
}
struct Segment:Shape{
    let start:Double,end:Double
    func path(in rect:CGRect)->Path{
        let r=min(rect.width,rect.height)/2,pt=CGPoint(x:rect.midX,y:rect.midY)
        let a=Angle.degrees(start*360-90),b=Angle.degrees(end*360-90)
        var p=Path()
        p.addArc(center:pt,radius:r,startAngle:a,endAngle:b,clockwise:false)
        p.addArc(center:pt,radius:r*0.55,startAngle:b,endAngle:a,clockwise:true)
        p.closeSubpath()
        return p
    }
}
struct RadialView:View{
    let data:[Tile]
    let s:Storage
    let root:Int
    let select:(Int)->Void
    func color(_ k:Int)->Color {data[k].id<0 ? .gray:palette[k%palette.count]}
    func label(_ k:Int)->String{data[k].id<0 ? "Other items":s.name(data[k].id)}
    var body:some View{
        let total=Double(max(1,s.nodes[root].bytes))
        HStack(spacing:24) {
            ZStack{
                ForEach(data.indices,id:\.self){k in
                    let start=Double(data.prefix(k).reduce(Int64(0)){$0+$1.bytes})/total
                    let end=start+Double(data[k].bytes)/total
                    let shape=Segment(start:start,end:end)
                    shape.fill(LinearGradient(colors:[color(k),color(k).opacity(0.65)],startPoint:.topLeading,endPoint:.bottomTrailing))
                        .overlay(shape.stroke(.black.opacity(0.5),lineWidth:1))
                        .contentShape(shape).onTapGesture{select(data[k].id)}
                        .accessibilityLabel(label(k)+" "+size(data[k].bytes)).accessibilityAddTraits(.isButton)
                        .accessibilityAction{select(data[k].id)}.help(label(k)+" • "+size(data[k].bytes))
                }
                VStack{Text(size(s.nodes[root].bytes)).font(.title3.bold());Text("on disk").foregroundStyle(muted)}
            }.frame(width:288,height:288)
            VStack(alignment:.leading,spacing:12){
                ForEach(data.indices.prefix(9),id:\.self){k in
                    Button{select(data[k].id)}label:{
                        HStack{Circle().fill(color(k)).frame(width:9,height:9);Text(label(k)).lineLimit(1).truncationMode(.middle);Spacer();Text(size(data[k].bytes)).monospacedDigit()}.contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
                if data.count>9{Text("All entries are listed below.").foregroundStyle(muted)}
            }
        }.panel(21)
    }
}
struct FamilyDetails:View{
    @ObservedObject var m:StateModel
    @ObservedObject var watch:ProcessWatch
    let line:GrowthLine
    var body:some View{
        let prefix=String(line.point.label.dropLast())
        let matches=watch.folders.filter{$0.name.hasPrefix(prefix)}
        let sources=Set(matches.compactMap{watch.links[$0.id]?.workspace})
        VStack(alignment:.leading,spacing:6){
            if !sources.isEmpty {
                ForEach(sources.sorted(),id:\.self){p in
                    Label(shortPath(p),systemImage:"terminal").font(.callout.weight(.semibold)).textSelection(.enabled)
                }
                Text("A matching Codex command links the workspace. Open handles show use, not the original creator.").foregroundStyle(muted).font(.caption)
            }
            if let s=m.comparison.samples.first,let e=m.comparison.samples.last,s.id != e.id {
                let old=Set(s.points.filter{$0.group=="Temp" && $0.path.hasPrefix("/private/tmp/"+prefix)}.map(\.path))
                let new=Set(e.points.filter{$0.group=="Temp" && $0.path.hasPrefix("/private/tmp/"+prefix)}.map(\.path))
                Text("\(new.subtracting(old).count) newly seen  ·  \(old.intersection(new).count) present in both  ·  \(old.subtracting(new).count) no longer tracked").font(.callout)
            }
            Text("A name prefix is a clue. Confirm ownership against process or session evidence.").foregroundStyle(muted).font(.caption)
        }
    }
}
