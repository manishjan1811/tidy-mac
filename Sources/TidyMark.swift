import CoreGraphics

// Coordinates match the original Blender rig in Art/studio.py.
enum TidyMark {
    enum Piece:CaseIterable {case handle,bar,blade,bubble,drop}
    static func path(_ piece:Piece,inside rect:CGRect,flipped:Bool,small:Bool=false)->CGPath {
        let path=CGMutablePath()
        switch piece {
        case .handle:
            path.move(to:CGPoint(x:-0.205,y:0.48))
            path.addLine(to:CGPoint(x:-0.205,y:-0.295))
            path.addCurve(to:CGPoint(x:0.775,y:-0.47),control1:CGPoint(x:-0.205,y:-0.88),control2:CGPoint(x:0.325,y:-1.02))
            path.addCurve(to:CGPoint(x:0.611,y:-0.273),control1:CGPoint(x:0.905,y:-0.304),control2:CGPoint(x:0.742,y:-0.191))
            path.addCurve(to:CGPoint(x:0.185,y:-0.20),control1:CGPoint(x:0.348,y:-0.424),control2:CGPoint(x:0.185,y:-0.495))
            path.addLine(to:CGPoint(x:0.185,y:0.48))
            path.closeSubpath()
        case .bar:
            path.addRoundedRect(in:CGRect(x:-0.85,y:0.3425,width:1.70,height:0.315),cornerWidth:0.157,cornerHeight:0.157)
        case .blade:
            path.addRoundedRect(in:CGRect(x:-0.93,y:small ? 0.76:0.733,width:1.86,height:small ? 0.17:0.14),cornerWidth:0.07,cornerHeight:0.07)
        case .bubble:path.addEllipse(in:CGRect(x:-0.722,y:-0.369,width:0.252,height:0.252))
        case .drop:if !small {path.addEllipse(in:CGRect(x:-0.888,y:-0.556,width:0.136,height:0.136))}
        }
        let scale=min(rect.width,rect.height)/2.12
        var matrix=CGAffineTransform(translationX:rect.midX+0.04*scale,y:rect.midY)
            .scaledBy(x:scale,y:flipped ? -scale:scale).rotated(by:11 * .pi/180)
        return path.copy(using:&matrix)!
    }
}
