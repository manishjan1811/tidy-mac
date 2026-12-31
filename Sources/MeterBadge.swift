import AppKit

// Values and unit labels have separate, right-aligned columns. Each enabled
// direction owns exactly one slot regardless of idle, offline or busy state.
struct MeterBadge: Equatable {
    enum Kind:CaseIterable { case disk, low, down, up, ram }
    let kind:Kind
    let number:String
    let unit:String
    static let height:CGFloat=20
    var width:CGFloat { kind == .disk || kind == .low ? 81:70 }
    static func width(_ cells:[Self])->CGFloat {
        cells.reduce(CGFloat.zero){$0+$1.width}+CGFloat(max(0,cells.count-1))*3
    }
    static func ram(_ percent:Int?)->Self {
        Self(kind:.ram,number:percent.map{String($0)} ?? "—",unit:"%")
    }
    static func storage(_ bytes:Int64,threshold:Int)->Self {
        let gb=Double(max(0,bytes))/1e9
        let value=gb>=1000 ? gb/1000:gb
        let formatted=gb>0 && gb<0.05 ? "<0.1":String(format:"%.1f",min(999.9,value))
        return Self(kind:gb<Double(threshold) ? .low:.disk,number:formatted,unit:gb>=1000 ? "TB":"GB")
    }
    static func speed(_ bytes:Double?,down:Bool)->Self {
        let kind:Kind=down ? .down:.up
        guard let bytes,bytes.isFinite,bytes>=0 else { return Self(kind:kind,number:"—",unit:"KB") }
        let unit = bytes < 1e6 ? "KB" : bytes < 1e10 ? "MB":"GB"
        let value=bytes/(unit=="KB" ? 1e3 : unit=="MB" ? 1e6:1e9)
        let n:String
        if value==0 {n="0"}
        else if value<0.1 {n="<0.1"}
        else if value<99.95 {n=String(format:"%.1f",value)}
        else if value>9999 {n="999+"}
        else {n=String(format:"%.0f",unit=="KB" ? min(999,value):value)}
        return Self(kind:kind,number:n,unit:unit)
    }
    private var tint:NSColor {
        switch kind {
        case .ram:return NSColor(srgbRed:1,green:0.75,blue:0.46,alpha:1)
        case .disk:return NSColor(srgbRed:0.79,green:0.72,blue:1,alpha:1)
        case .low:return NSColor(srgbRed:1,green:0.73,blue:0.35,alpha:1)
        case .down:return NSColor(srgbRed:0.42,green:1,blue:0.84,alpha:1)
        case .up:return NSColor(srgbRed:0.52,green:0.84,blue:1,alpha:1)
        }
    }
    static func image(_ cells:[Self])->NSImage {
        let image=NSImage(size:NSSize(width:width(cells),height:height),flipped:false) { _ in
            var x:CGFloat=0
            for cell in cells { cell.paint(x); x+=cell.width+3 }
            return true
        }
        image.isTemplate=false
        return image
    }
    // Cache only immutable decoration. Dynamic values are drawn from the latest sample.
    private static let backgrounds:[Kind:NSImage] = Dictionary(uniqueKeysWithValues:Kind.allCases.map { kind in
        let cell=MeterBadge(kind:kind,number:"",unit:"")
        let tile=NSImage(size:NSSize(width:cell.width,height:height),flipped:false) { _ in
            cell.paintBackground(0)
            return true
        }
        tile.cacheMode = .always
        return (kind,tile)
    })
    private func paintBackground(_ x:CGFloat) {
        let rect=NSRect(x:x+0.5,y:0.75,width:width-1,height:18.5)
        let pill=NSBezierPath(roundedRect:rect,xRadius:7,yRadius:7)
        let base=NSColor(srgbRed:0.07,green:0.065,blue:0.13,alpha:1)
        let top=base.blended(withFraction:0.26,of:tint)!.withAlphaComponent(0.94)
        let bottom=base.blended(withFraction:0.10,of:tint)!.withAlphaComponent(0.93)
        NSGradient(starting:top,ending:bottom)?.draw(in:pill,angle:-90)
        tint.withAlphaComponent(0.48).setStroke()
        pill.lineWidth=0.65; pill.stroke()
        let icon=NSBezierPath()
        icon.lineCapStyle = .round
        icon.lineJoinStyle = .round
        icon.lineWidth=1.45
        if kind == .ram {
            icon.appendRoundedRect(NSRect(x:x+6,y:6,width:10,height:8),xRadius:1.5,yRadius:1.5)
            for offset:CGFloat in [8,11,14] {
                for y:CGFloat in [5,14] {
                    icon.move(to:NSPoint(x:x+offset,y:y))
                    icon.line(to:NSPoint(x:x+offset,y:y+1))
                }
            }
        } else if kind == .disk || kind == .low {
            icon.appendRoundedRect(NSRect(x:x+6,y:5.5,width:12,height:9),xRadius:2,yRadius:2)
            icon.move(to:NSPoint(x:x+6,y:9.5));icon.line(to:NSPoint(x:x+18,y:9.5))
            icon.move(to:NSPoint(x:x+14,y:7.5));icon.line(to:NSPoint(x:x+15,y:7.5))
        } else {
            let d:CGFloat=kind == .up ? 1:-1
            icon.move(to:NSPoint(x:x+10,y:10-4.5*d));icon.line(to:NSPoint(x:x+10,y:10+4.5*d))
            icon.move(to:NSPoint(x:x+6.5,y:10+d));icon.line(to:NSPoint(x:x+10,y:10+4.5*d))
            icon.line(to:NSPoint(x:x+13.5,y:10+d))
        }
        tint.setStroke();icon.stroke()
    }
    private func paint(_ x:CGFloat) {
        Self.backgrounds[kind]?.draw(in:NSRect(x:x,y:0,width:width,height:Self.height))
        func draw(_ s:String,_ f:NSFont,_ color:NSColor,_ right:CGFloat) {
            let attributes:[NSAttributedString.Key:Any]=[.font:f,.foregroundColor:color]
            let w=(s as NSString).size(withAttributes:attributes)
            (s as NSString).draw(at:NSPoint(x:(right-w.width).rounded(.down),y:((20-w.height)/2).rounded()),withAttributes:attributes)
        }
        draw(number,.monospacedDigitSystemFont(ofSize:11.5,weight:.semibold),.white,x+width-24)
        draw(unit,.systemFont(ofSize:9.5,weight:.bold),tint,x+width-5)
    }
}
