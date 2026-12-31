import SwiftUI

// The navigation icons and smaller action marks share a 32 pt drawing grid.
// All geometry is local vector art, including at non-Retina scale.
private struct Mark {
    var path=Path()
    mutating func pill(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat,_ r:CGFloat){
        path.addRoundedRect(in:CGRect(x:x,y:y,width:w,height:h),cornerSize:CGSize(width:r,height:r))
    }
    mutating func dot(_ x:CGFloat,_ y:CGFloat,_ r:CGFloat){
        path.addEllipse(in:CGRect(x:x-r,y:y-r,width:r*2,height:r*2))
    }
    mutating func ring(_ x:CGFloat,_ y:CGFloat,_ r:CGFloat,_ width:CGFloat){
        let circle=Path(ellipseIn:CGRect(x:x-r,y:y-r,width:r*2,height:r*2))
        path.addPath(circle.strokedPath(.init(lineWidth:width)))
    }
    mutating func line(_ width:CGFloat,_ coords:CGFloat...){
        var stroke=Path()
        stroke.move(to:CGPoint(x:coords[0],y:coords[1]))
        for i in stride(from:2,to:coords.count,by:2){stroke.addLine(to:CGPoint(x:coords[i],y:coords[i+1]))}
        path.addPath(stroke.strokedPath(.init(lineWidth:width,lineCap:.round,lineJoin:.round)))
    }
    mutating func star(_ x:CGFloat,_ y:CGFloat,_ r:CGFloat){
        var p=Path()
        p.move(to:CGPoint(x:x,y:y-r))
        let center=CGPoint(x:x,y:y)
        for point in [CGPoint(x:x+r,y:y),CGPoint(x:x,y:y+r),CGPoint(x:x-r,y:y),CGPoint(x:x,y:y-r)]{
            p.addQuadCurve(to:point,control:center)
        }
        path.addPath(p)
    }
    mutating func folder(){
        pill(2,6,13,9,3)
        pill(2,9,28,18,3)
    }
    mutating func cloud(){
        dot(9,18,7)
        dot(17,14,8.5)
        dot(24,18.5,6.5)
        pill(9,17,15,8,2)
    }
    mutating func shield(){
        var p=Path()
        p.move(to:CGPoint(x:16,y:1))
        p.addQuadCurve(to:CGPoint(x:28,y:6),control:CGPoint(x:23,y:5))
        p.addCurve(to:CGPoint(x:16,y:31),control1:CGPoint(x:29,y:19),control2:CGPoint(x:26,y:26))
        p.addCurve(to:CGPoint(x:4,y:6),control1:CGPoint(x:6,y:26),control2:CGPoint(x:3,y:19))
        p.addQuadCurve(to:CGPoint(x:16,y:1),control:CGPoint(x:9,y:5))
        path.addPath(p)
    }
    mutating func chart(){
        pill(3,20,6,9,2.7)
        pill(13,15,6,14,2.7)
        pill(23,10,6,19,2.7)
        line(3,4,15,12,8,16,10,25,3)
    }
    mutating func tiles(){
        for x in [CGFloat(3),17.5] {for y in [CGFloat(3),17.5] {pill(x,y,11.5,11.5,3.5)}}
    }
    mutating func clock(){
        ring(16,16,12,3.6)
        line(3.2,16,8,16,16,22,19)
    }
    mutating func page(){
        pill(6,2,20,28,3.5)
    }
    mutating func chips(){
        pill(7,7,18,18,4)
        for v in [CGFloat(10),16,22] {
            line(2.8,v,3,v,7);line(2.8,v,25,v,29)
            line(2.8,3,v,7,v);line(2.8,25,v,29,v)
        }
    }
}

private struct Relief:Shape {
    let design:Page
    let inset:Bool
    func path(in rect:CGRect)->Path {
        var m=Mark()
        if inset {
            switch design {
            case .home:m.line(2.4,10,11,21,9);m.line(2.6,15,11,16,18,20,16)
            case .safety,.guarded:m.line(3,10,15,14,19,22,11)
            case .gaps:m.line(3.2,16,10,16,17);m.dot(16,22,1.7)
            case .media,.folder:m.pill(18,21,8,2.4,1.2)
            case .lens,.types:m.line(2.8,16,3,16,16,28,16);m.line(2.8,16,16,6,23)
            case .activity:m.line(3,16,8,16,16,22,19)
            case .processes:m.pill(12,12,8,8,1.7)
            case .bin:m.line(2,13,14,13,23);m.line(2,19,14,19,23)
            case .big:m.line(3,16,8,16,23);m.line(3,11,13,16,8,21,13)
            case .containers,.remnants:m.pill(12,14,8,3,1.5)
            case .renders:m.line(2.5,14,12,20,16,14,20,14,12)
            case .localFiles:m.line(2.8,16,11,16,21);m.line(2.8,11,17,16,22,21,17)
            case .online:m.line(2.8,16,22,16,12);m.line(2.8,11,16,16,11,21,16)
            case .ai:m.line(2.5,8,12,13,16,8,20);m.line(2.5,16,21,23,21)
            case .cloudRoots:m.line(2.3,9,18,13,18,15,14,18,21,20,18,24,18)
            case .hidden:m.dot(16,16,4)
            case .map:m.ring(14,14,6.6,2.9);m.line(3.3,19,19,24,24)
            case .review:m.line(2.6,11,13,15,17,21,11)
            default:break
            }
        }else{
            switch design {
            case .home:m.pill(1,4,30,19,3.5);m.pill(12,22,8,5,1);m.pill(8,26,16,2.5,1.2)
            case .clean:m.star(13,17,15);m.star(24,7,7);m.star(25,24,5)
            case .safety,.guarded,.gaps:m.shield()
            case .growth,.changes:m.chart()
            case .apps,.installed,.dashboard:m.tiles()
            case .media,.folder:m.folder()
            case .lens,.types,.activity:m.dot(16,16,13.5)
            case .cloud,.online,.localFiles,.cloudRoots:m.cloud()
            case .tools:
                m.line(3.7,3,17,16,24,29,17);m.line(3.7,3,23,16,30,29,23)
                m.line(4,4,10,16,3.5,28,10,16,16.5,4,10);m.pill(10,7,12,6,2.5)
            case .recent,.temp:m.clock()
            case .copies:m.pill(10,2,18,22,4);m.line(3.5,5,9,5,27,20,27)
            case .processes:m.chips()
            case .dev:m.line(4,8,10,2,16,8,22);m.line(4,24,10,30,16,24,22);m.line(3,19,5,13,27)
            case .big,.review:m.page()
            case .renders:m.pill(3,10,26,18,3);m.line(4,4,7,27,3)
            case .ideas:m.dot(16,12,10);m.pill(11,19,10,5,2);m.pill(12,26,8,3,1.5)
            case .ai:m.pill(2,5,28,22,4)
            case .bin:m.pill(7,10,18,19,3.5);m.pill(4,5,24,3.4,1.7);m.pill(12,2,8,4,2)
            case .containers,.remnants:m.pill(3,5,26,5,2);m.pill(5,11,22,16,3)
            case .users,.shared:m.dot(12,10,5.7);m.dot(23,12,4.3);m.pill(2,18,20,10,5);m.pill(19,19,11,8,4)
            case .sync:m.line(3.6,5,13,5,9,25,9,20,4);m.line(3.6,27,19,27,23,7,23,12,28)
            case .hidden:m.ring(16,16,10,4);m.line(3,3,16,6,16);m.line(3,26,16,29,16)
            case .map:m.pill(3,3,26,26,8)
            case .snapshots:m.clock();m.line(3,3,4,3,11,10,11)
            case .memory:
                m.pill(3,8,26,16,4)
                for x in [CGFloat(7),13,19,25] {
                    m.line(2.5,x,5,x,8)
                    m.line(2.5,x,24,x,27)
                }
            case .networkSpeed:
                m.line(3,3,11,9,7,16,6,23,7,29,11)
                m.line(3,7,16,12,13,16,12,20,13,25,16)
                m.line(3,12,21,16,19,20,21)
                m.pill(14,24,4,4,2)
            case .monitor:m.line(3.5,2,17,9,17,13,5,19,27,23,17,30,17)
            }
        }
        return m.path.applying(CGAffineTransform(translationX:rect.minX,y:rect.minY).scaledBy(x:rect.width/32,y:rect.height/32))
    }
}

struct CarvedMark:View {
    let page:Page
    let edge:CGFloat
    let accent:Color
    let base:Color
    var body:some View {
        let front=Relief(design:page,inset:false)
        ZStack{
            front.fill(base.opacity(0.75)).offset(y:edge*0.08)
            front.fill(LinearGradient(colors:[.white,accent],startPoint:.top,endPoint:.bottom))
            Relief(design:page,inset:true).fill(base)
        }.frame(width:edge,height:edge)
            .shadow(color:.black.opacity(0.23),radius:edge*0.05,y:edge*0.06)
            .accessibilityHidden(true)
    }
}

// Soft-edged silhouettes echo the glass bases of the full-size artwork.
private struct BadgePlate:Shape {
    let hub:Hub
    func path(in rect:CGRect)->Path {
        let vertices:[CGPoint]
        switch hub {
        case .clean,.activity:return Path(ellipseIn:rect)
        case .protect,.apps:
            let n=hub == .protect ? 8:6
            let phase=hub == .protect ? Double.pi/8:Double.pi/2
            let scale=hub == .protect ? 0.54:0.525
            vertices=(0..<n).map{ i in
                let a=2*Double.pi*Double(i)/Double(n)+phase
                return CGPoint(x:0.5+scale*cos(a),y:0.5+scale*sin(a))
            }
        case .growth:vertices=[vertex(0.5,0),vertex(0.97,0.24),vertex(0.98,1),vertex(0.5,0.79),vertex(0.02,1),vertex(0.03,0.24)]
        case .files,.cloud:
            var p=Path()
            for i in 0...64 {
                let a=Double(i)*Double.pi/32
                let radius=hub == .files ? 0.5-0.068*cos(a*4):0.455+0.041*cos(a*4)
                let v=CGPoint(x:rect.midX+rect.width*radius*cos(a),y:rect.midY+rect.height*radius*sin(a))
                if i==0 {p.move(to:v)}else{p.addLine(to:v)}
            }
            p.closeSubpath()
            return p
        default:return Path(roundedRect:rect,cornerRadius:rect.width*0.29,style:.continuous)
        }
        func between(_ i:Int,_ j:Int)->CGPoint{
            let a=vertices[i],b=vertices[(j+vertices.count)%vertices.count]
            return CGPoint(x:rect.minX+rect.width*(a.x*0.79+b.x*0.21),y:rect.minY+rect.height*(a.y*0.79+b.y*0.21))
        }
        var p=Path()
        for i in vertices.indices{
            let start=between(i,i-1)
            if i==0 {p.move(to:start)}else{p.addLine(to:start)}
            p.addQuadCurve(to:between(i,i+1),control:between(i,i))
        }
        p.closeSubpath()
        return p
    }
    private func vertex(_ x:CGFloat,_ y:CGFloat)->CGPoint {CGPoint(x:x,y:y)}
}

struct TaskBadge:View {
    let page:Page
    let theme:Hub
    let edge:CGFloat
    var group:String?=nil
    var body:some View{
        let c=theme.colors
        let plate=BadgePlate(hub:theme)
        let symbol:Page=group=="Apps" ? .installed:group=="Temp patterns" ? .temp:page
        ZStack{
            plate.fill(c[2]).offset(y:edge*0.042)
            plate.fill(LinearGradient(colors:[c[4],c[3],c[5],c[2]],startPoint:.topLeading,endPoint:.bottomTrailing))
            plate.fill(LinearGradient(colors:[.white.opacity(0.30),.clear,.black.opacity(0.16)],startPoint:.top,endPoint:.bottom))
            plate.stroke(LinearGradient(colors:[.white.opacity(0.65),.clear,c[4].opacity(0.53)],startPoint:.topLeading,endPoint:.bottomTrailing),lineWidth:0.7)
            CarvedMark(page:symbol,edge:edge*0.61,accent:c[4],base:c[2])
        }.frame(width:edge,height:edge)
            .shadow(color:c[2].opacity(0.32),radius:edge*0.08,y:edge*0.08)
            .accessibilityHidden(true)
    }
}
