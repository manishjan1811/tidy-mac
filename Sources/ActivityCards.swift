import SwiftUI
import AppKit

private struct LiftedCard:ButtonStyle {
    let tint:Color
    @StateObject private var hover=HoverState()
    @Environment(\.accessibilityReduceMotion) private var reduced
    func makeBody(configuration:Configuration)->some View{
        configuration.label
            .glassCard(tint,highlighted:hover.active)
            .scaleEffect(!reduced && configuration.isPressed ? 0.99:1)
            .onHover{hover.active=$0}
            .animation(reduced ? nil:.easeOut(duration:0.12),value:hover.active)
    }
}

private struct CapacityArt:View {
    let compact:Bool
    let tone:Color
    var body:some View{
        let edge:CGFloat=compact ? 132:183
        let ring=LinearGradient(colors:[tone,.white.opacity(0.94),accent],startPoint:.topLeading,endPoint:.bottom)
        ZStack{
            Circle().fill(RadialGradient(colors:[tone.opacity(0.29),.clear],center:.center,startRadius:0,endRadius:edge/2))
            Circle().stroke(ring,lineWidth:10).blur(radius:18).opacity(0.45)
            Circle().stroke(ring,lineWidth:4).blur(radius:3)
            Circle().stroke(ring,lineWidth:1.4)
            Jewel(hub:.home,edge:edge*0.56).offset(x:-edge*0.14,y:edge*0.12)
        }.frame(width:edge,height:edge)
            .offset(x:edge*0.36,y:-edge*0.25).accessibilityHidden(true)
    }
}

struct ActivityCards:View {
    @ObservedObject var m:StateModel
    let repeated:Int
    let compact:Bool
    private var capacity:some View {
        let total=m.drives.first(where:{$0.path==dataRoot})?.total ?? 0
        let known=total>0 && m.free>=0 && total>=m.free
        let low=known && m.free<Int64(m.warningGB)*1_000_000_000
        let tone=low ? Color(rgb:0xFFD49A):mint
        return Button{m.go(.home)}label:{
            ZStack(alignment:.topTrailing) {
                CapacityArt(compact:compact,tone:tone)
                VStack(alignment:.leading,spacing:8){
                    Text("Mac storage").font(.system(size:15,weight:.medium))
                    Text(known ? size(m.free):"Unavailable").font(.system(size:compact ? 25:31,weight:.medium))
                        .monospacedDigit().lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(tone)
                        .padding(.trailing,compact ? 68:100)
                    if known {
                        Text(low ? "Free  ·  Low space":"Free space").foregroundStyle(muted).font(.system(size:13))
                    }
                    Spacer(minLength:12)
                    if known {
                        HStack(spacing:4){
                            Text(size(total-m.free)+" of "+size(total)+" used").lineLimit(1).minimumScaleFactor(0.8)
                            Spacer(minLength:0)
                            Image(systemName:"chevron.right").font(.caption.bold())
                        }.font(.system(size:13,weight:.medium)).foregroundStyle(muted)
                        Meter(ratio:Double(total-m.free)/Double(total),color:tone)
                    }else{Text("Open Mac overview").foregroundStyle(muted)}
                }.padding(compact ? 16:21).frame(maxWidth:.infinity,alignment:.leading)
            }.multilineTextAlignment(.leading)
        }.buttonStyle(LiftedCard(tint:tone)).accessibilityHint("Open Mac overview")
    }
    private func metric(_ title:String,_ value:String,_ caption:String,_ art:Hub,_ action:@escaping ()->Void)->some View{
        Button(action:action){
            VStack(alignment:.leading,spacing:6){
                HStack{
                    Jewel(hub:art,edge:compact ? 50:63)
                        .shadow(color:art.colors[3].opacity(0.34),radius:10,y:3)
                    Spacer()
                    Image(systemName:"chevron.right").font(.caption.bold()).foregroundStyle(muted)
                }
                Spacer(minLength:2)
                Text(title).font(.system(size:14,weight:.medium)).foregroundStyle(muted)
                Text(value).font(.system(size:compact ? 21:25,weight:.medium))
                    .lineLimit(1).minimumScaleFactor(0.75).monospacedDigit()
                Text(caption).font(.system(size:12.5)).foregroundStyle(muted).lineLimit(2)
                    .minimumScaleFactor(0.89)
            }.padding(compact ? 15:19).frame(maxWidth:.infinity,alignment:.leading)
                .multilineTextAlignment(.leading)
        }.buttonStyle(LiftedCard(tint:art.colors[4]))
    }
    var body:some View{
        let last=m.history.last
        let readings=m.comparison.samples.count
        GeometryReader{g in
            HStack(spacing:compact ? 12:16){
                capacity.frame(width:g.size.width*0.40)
                metric("Repeat growth",readings<2 ? "Not enough data":countText(repeated)+(repeated==1 ? " path":" paths"),
                       readings==0 ? "No readings yet":readings==1 ? "One reading so far":"\(readings) readings compared",.growth){m.growth("All")}
                metric("Last Mac scan",last.map{countText($0.errors)+($0.errors==1 ? " code":" codes")} ?? "No scan",
                       last?.date.formatted(date:.abbreviated,time:.shortened) ?? "Measure to begin",.activity){m.go(.monitor)}
            }.frame(width:g.size.width,height:g.size.height)
        }.frame(height:compact ? 186:211)
    }
}

struct ActivityActions:View {
    @ObservedObject var m:StateModel
    var body:some View {
        ViewThatFits(in:.horizontal){
            actions(labels:true).fixedSize(horizontal:true,vertical:false)
            actions(labels:false)
        }.frame(maxWidth:.infinity,alignment:.leading)
    }
    private func actions(labels:Bool)->some View {
        HStack(spacing:labels ? 11:7){
            Button("Measure Mac"){m.start(dataRoot)}.disabled(m.running)
                .buttonStyle(.borderedProminent)
            Button("Saved scans"){m.go(.recent)}
            Button(labels ? "Monitoring & reports":"Monitoring"){m.go(.monitor)}.help("Monitoring & reports")
            Button("Processes"){m.go(.processes)}
            if let url=m.reportURL {Button("Weekly report"){NSWorkspace.shared.open(url)}}
        }.controlSize(.regular).lineLimit(1)
    }
}
