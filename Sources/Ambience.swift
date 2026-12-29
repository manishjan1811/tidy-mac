import SwiftUI
import AppKit
import QuartzCore

// Decoration lives entirely in the compositor. It never updates the scan model.
struct Ambience:NSViewRepresentable {
    enum Kind:Equatable {case sky,halo(Hub)}
    let kind:Kind
    let paused:Bool
    @AppStorage("motionAllowed") private var motion=true
    @AppStorage("ambientLight") private var ambient=true
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.colorSchemeContrast) private var contrast
    func makeNSView(context:Context)->Atmosphere{
        let v=Atmosphere()
        v.wantsLayer=true
        return v
    }
    func updateNSView(_ view:Atmosphere,context:Context){
        view.configure(kind,enabled:ambient && motion && !reduced && !opaque && contrast != .increased && !paused)
    }
    static func dismantleNSView(_ view:Atmosphere,coordinator:()){view.disconnect()}
}

final class Atmosphere:NSView {
    private var kind:Ambience.Kind?
    private var enabled=false
    private(set) var animating=false
    private var geometry=CGSize.zero
    override var isFlipped:Bool {true}
    override func hitTest(_ point:NSPoint)->NSView? {nil}
    override var intrinsicContentSize:NSSize {NSSize(width:NSView.noIntrinsicMetric,height:NSView.noIntrinsicMetric)}

    func configure(_ kind:Ambience.Kind,enabled:Bool){
        guard self.kind != kind || self.enabled != enabled else{return}
        self.kind=kind
        self.enabled=enabled
        refresh(force:true)
    }
    func disconnect(){
        NotificationCenter.default.removeObserver(self)
        layer?.sublayers=nil
        animating=false
        geometry = .zero
    }
    override func viewDidMoveToWindow(){
        super.viewDidMoveToWindow()
        disconnect()
        guard let window else{return}
        let center=NotificationCenter.default
        for name in [NSWindow.didBecomeKeyNotification,NSWindow.didResignKeyNotification,
                     NSWindow.didChangeOcclusionStateNotification,NSWindow.didMiniaturizeNotification,
                     NSWindow.didDeminiaturizeNotification,NSWindow.willBeginSheetNotification,NSWindow.didEndSheetNotification] {
            center.addObserver(self,selector:#selector(changed(_:)),name:name,object:window)
        }
        for name in [Notification.Name.NSProcessInfoPowerStateDidChange, ProcessInfo.thermalStateDidChangeNotification] {
            center.addObserver(self,selector:#selector(changed(_:)),name:name,object:nil)
        }
        refresh(force:true)
    }
    @objc private func changed(_ note:Notification){
        refresh(suspend:note.name==NSWindow.willBeginSheetNotification || note.name==NSWindow.didResignKeyNotification)
    }
    override func layout(){
        super.layout()
        refresh()
    }
    private func refresh(force:Bool=false,suspend:Bool=false){
        guard let kind,let window,let layer,!bounds.isEmpty else{return}
        let power=ProcessInfo.processInfo
        let play=enabled && !suspend && window.isKeyWindow && window.occlusionState.contains(.visible)
            && !window.isMiniaturized && window.attachedSheet==nil && !power.isLowPowerModeEnabled
            && power.thermalState.rawValue < ProcessInfo.ThermalState.serious.rawValue
        guard force || play != animating || bounds.size != geometry else{return}
        animating=play
        geometry=bounds.size
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        layer.sublayers=nil
        layer.masksToBounds=true
        let w=bounds.width,h=bounds.height
        func move(_ object:CALayer,_ points:[CGPoint],_ duration:Double,_ phase:Double=0){
            guard play else{return}
            let drift=CAKeyframeAnimation(keyPath:"position")
            drift.values=points.map{NSValue(point:$0)}
            drift.duration=duration
            drift.calculationMode = .cubic
            drift.timeOffset=duration*phase
            drift.repeatCount = .infinity
            drift.preferredFrameRateRange=CAFrameRateRange(minimum:12,maximum:24,preferred:20)
            object.add(drift,forKey:"drift")
        }
        func light(_ color:NSColor,_ alpha:CGFloat,_ width:CGFloat,_ height:CGFloat,
                   _ angle:CGFloat,_ seconds:Double,_ route:[CGPoint]){
            let glow=CAGradientLayer()
            glow.type = .radial
            glow.bounds=CGRect(x:0,y:0,width:width*w,height:height*h)
            glow.position=route[0]
            glow.setAffineTransform(CGAffineTransform(rotationAngle:angle))
            glow.startPoint=CGPoint(x:0.5,y:0.5)
            glow.endPoint=CGPoint(x:1,y:1)
            glow.colors=[alpha,alpha*0.65,alpha*0.17,0].map{color.withAlphaComponent($0).cgColor}
            glow.locations=[0,0.3,0.7,1]
            layer.addSublayer(glow)
            move(glow,route+[route[0]],seconds)
        }
        func at(_ x:CGFloat,_ y:CGFloat)->CGPoint {CGPoint(x:x*w,y:y*h)}
        switch kind {
        case .halo(let hub):
            let c=hub.colors
            let tint=NSColor(c[4]).usingColorSpace(.sRGB) ?? .white
            let fill=NSColor(c[3]).usingColorSpace(.sRGB) ?? .magenta
            let edge=hub == .home ? NSColor(srgbRed:0.38,green:0.43,blue:1,alpha:1):tint
            let warm=hub == .home ? NSColor(srgbRed:1,green:0.51,blue:0.31,alpha:1):tint
            light(fill,0.43,0.83,0.62,-0.28,5.7,[at(0.47,0.59),at(0.59,0.56),at(0.52,0.48),at(0.39,0.56)])
            light(warm,0.31,0.34,0.61,-0.76,5.2,[at(0.60,0.46),at(0.53,0.37),at(0.38,0.46),at(0.32,0.63),at(0.62,0.59)])
            light(edge,0.38,0.43,0.68,0.59,6.8,[at(0.37,0.52),at(0.51,0.44),at(0.64,0.52),at(0.53,0.61)])
            light(tint,0.27,0.23,0.50,0.78,4.8,[at(0.49,0.43),at(0.59,0.52),at(0.50,0.44),at(0.41,0.53)])
            let mask=CAGradientLayer()
            mask.frame=bounds
            mask.colors=[NSColor.clear.cgColor,NSColor.white.cgColor,NSColor.white.cgColor,NSColor.clear.cgColor]
            mask.locations=[0,0.17,0.64,0.91]
            layer.mask=mask
        case .sky:
            layer.mask=nil
            guard play else{return}
            let veil=CALayer()
            veil.frame=bounds
            veil.backgroundColor=NSColor(srgbRed:0.045,green:0,blue:0.245,alpha:0.80).cgColor
            layer.addSublayer(veil)
            light(NSColor(srgbRed:0.86,green:0.064,blue:0.68,alpha:1),0.54,1.27,1.38,-0.30,16,
                  [at(0.34,0.40),at(0.64,0.14),at(0.87,0.53),at(0.64,0.92),at(0.14,0.68)])
            light(NSColor(srgbRed:0.45,green:0.16,blue:1,alpha:1),0.53,1.32,1.46,0.28,19,
                  [at(0.88,0.74),at(0.33,0.71),at(0.04,0.36),at(0.48,0.05),at(0.77,0.31)])
            light(NSColor(srgbRed:0.92,green:0.06,blue:0.62,alpha:1),0.30,0.60,0.88,-0.10,12,
                  [at(0.37,0.47),at(0.45,0.41),at(0.44,0.55)])
            // Sparse flakes behind the workstation, clear of the toolbar and labels.
            for i in 0..<12 {
                let flake=CALayer()
                let r=CGFloat([2,3,4,2,5,3][i%6])
                flake.bounds=CGRect(x:0,y:0,width:r,height:r*1.12)
                flake.cornerRadius=r*(i%3==0 ? 0.24:0.5)
                flake.backgroundColor=NSColor.white.cgColor
                flake.setAffineTransform(CGAffineTransform(rotationAngle:CGFloat(i)*0.73))
                let x=0.24+CGFloat((i*29)%97)/300
                let duration=Double(11+(i*7)%12)
                let phase=Double((i*37)%101)/101
                flake.position=at(x,0.11+0.74*phase)
                flake.opacity=0.55
                layer.addSublayer(flake)
                move(flake,[at(x,0.10),at(x+0.022,0.27),at(x-0.017,0.51),at(x+0.013,0.71),at(x,0.95)],duration,phase)
                let fade=CAKeyframeAnimation(keyPath:"opacity")
                fade.values=[0,0.72,0.46,0.22,0]
                fade.keyTimes=[0,0.12,0.4,0.74,1]
                fade.duration=duration
                fade.timeOffset=phase*duration
                fade.repeatCount = .infinity
                fade.preferredFrameRateRange=CAFrameRateRange(minimum:12,maximum:24,preferred:20)
                flake.add(fade,forKey:"soften")
            }
        }
    }
}
