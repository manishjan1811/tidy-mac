import AppKit
import Foundation
let out=URL(fileURLWithPath:CommandLine.arguments[1])
for n in [16,32,128,256,512] {
    for scale in [1,2] {
        let px=n*scale
        let img=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:px,pixelsHigh:px,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current=NSGraphicsContext(bitmapImageRep:img)
        let ctx=NSGraphicsContext.current!.cgContext
        ctx.scaleBy(x:CGFloat(px)/1024,y:CGFloat(px)/1024)
        func color(_ rgb:Int,_ opacity:CGFloat=1)->NSColor{
            NSColor(srgbRed:CGFloat(rgb>>16)/255,green:CGFloat((rgb>>8)&255)/255,blue:CGFloat(rgb&255)/255,alpha:opacity)
        }
        let tile=NSBezierPath(roundedRect:NSRect(x:76,y:76,width:872,height:872),xRadius:197,yRadius:197)
        let iris=color(0x5527CC)
        NSGradient(colors:[color(0x35C6FF),color(0x4554E6),iris,color(0xEE56BA)])!.draw(in:tile,angle:59)
        ctx.saveGState()
        tile.addClip()
        func bloom(_ rgb:Int,_ x:CGFloat,_ y:CGFloat,_ radius:CGFloat,_ alpha:CGFloat) {
            let center=CGPoint(x:x,y:y)
            let gradient=CGGradient(colorsSpace:CGColorSpace(name:CGColorSpace.sRGB),
                colors:[color(rgb,alpha).cgColor,color(rgb,0).cgColor] as CFArray,locations:nil)!
            ctx.drawRadialGradient(gradient,startCenter:center,startRadius:0,endCenter:center,endRadius:radius,options:[])
        }
        bloom(0x33DAF7,140,184,540,0.64)
        bloom(0xFC65BD,752,900,557,0.64)
        bloom(0xAD9BFF,135,845,515,0.43)
        bloom(0x370999,819,210,444,0.48)
        ctx.restoreGState()
        if px>=64 {
            color(0xFFFFFF,0.35).setStroke()
            tile.lineWidth=8
            tile.stroke()
        }
        let frame=CGRect(x:162,y:146,width:700,height:700)
        for part in TidyMark.Piece.allCases {
            let path=TidyMark.path(part,inside:frame,flipped:false,small:px<64)
            if path.isEmpty {continue}
            let aqua=part == .blade || part == .bubble
            let box=path.boundingBoxOfPath
            ctx.saveGState()
            ctx.setShadow(offset:CGSize(width:0,height:-18),blur:30,color:color(0x1D005F,0.42).cgColor)
            ctx.translateBy(x:0,y:px<64 ? 0:-8)
            ctx.addPath(path)
            ctx.setFillColor(color(aqua ? 0x37A2E5:0xADA0F9).cgColor)
            ctx.fillPath()
            ctx.restoreGState()
            ctx.saveGState()
            ctx.addPath(path)
            ctx.clip()
            let colors=aqua ? [color(0x60E7FF),color(0xC0FCFF)]:[color(0xDBD6FF),color(0xFFFFFF)]
            NSGradient(colors:colors)!.draw(in:box,angle:106)
            if part == .bubble {bloom(0xFFFFFF,box.midX-10,box.midY+12,25,0.86)}
            if px>=64 {
                ctx.addPath(path)
                ctx.setLineWidth(6)
                ctx.setStrokeColor(color(0xFFFFFF,0.65).cgColor)
                ctx.strokePath()
            }
            ctx.restoreGState()
        }
        NSGraphicsContext.restoreGraphicsState()
        let file="icon_\(n)x\(n)"+(scale==2 ? "@2x":"")+".png"
        try img.representation(using:.png,properties:[:])!.write(to:out.appendingPathComponent(file))
    }
}

func chunk(_ id:String,_ payload:Data)->Data {
    var count=UInt32(payload.count+8).bigEndian
    return Data(id.utf8)+withUnsafeBytes(of:&count){Data($0)}+payload
}
var chunks=Data()
for (n,a,b) in [(16,"icp4","ic11"),(32,"icp5","ic12"),(128,"ic07","ic13"),(256,"ic08","ic14"),(512,"ic09","ic10")] {
    for (key,tag) in [(a,""),(b,"@2x")]{
        let name="icon_\(n)x\(n)\(tag).png"
        chunks.append(chunk(key,try Data(contentsOf:out.appendingPathComponent(name))))
    }
}
try chunk("icns",chunks).write(to:URL(fileURLWithPath:CommandLine.arguments[2]))
