import SwiftUI
import AppKit
import QuartzCore

// Decoration lives entirely in the compositor. It never updates the scan model.
struct Ambience:NSViewRepresentable {
    enum Kind:Equatable {case sky,halo(Hub),field(Hub)}
    let kind:Kind
    let paused:Bool
    @AppStorage("motionAllowed") private var motion=true
    @AppStorage("motionBalance70") private var balance="Automatic"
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
        view.configure(kind,enabled:ambient && motion && !reduced && !opaque && contrast != .increased && !paused,balance:balance)
    }
    static func dismantleNSView(_ view:Atmosphere,coordinator:()){view.disconnect()}
}

final class Atmosphere:NSView {
    private var kind:Ambience.Kind?
    private var enabled=false
    private(set) var animating=false
    private var geometry=CGSize.zero
    private var balance="Automatic"
    private var quiet:DispatchWorkItem?
    private var lastActivity:TimeInterval=0
    private(set) var resting=false
    private var economy:Bool {balance=="Economy" || (balance=="Automatic" && MotionBudget.unplugged)}
    private var quietDelay:Double {economy ? 3:9}
    @objc private func activity(_ note:Notification){
        guard animating,let layer else{return}
        lastActivity=CACurrentMediaTime()
        if resting {
            let paused=layer.timeOffset
            layer.speed=1;layer.timeOffset=0;layer.beginTime=0
            layer.beginTime=layer.convertTime(lastActivity,from:nil)-paused
            resting=false
        }
        if quiet==nil {scheduleRest(quietDelay)}
    }
    private func scheduleRest(_ delay:Double){
        let item=DispatchWorkItem{[weak self] in
            guard let self,self.animating else{return}
            self.quiet=nil
            let remaining=self.quietDelay-(CACurrentMediaTime()-self.lastActivity)
            if remaining>0.05 {self.scheduleRest(remaining)}
            else {self.settle()}
        }
        quiet=item
        DispatchQueue.main.asyncAfter(deadline:.now()+delay,execute:item)
    }
    func settle(){
        guard let layer,animating,!resting else{return}
        quiet?.cancel();quiet=nil
        let position=layer.convertTime(CACurrentMediaTime(),from:nil)
        layer.speed=0;layer.timeOffset=position;resting=true
    }
    private func resetClock(){
        quiet?.cancel();quiet=nil;resting=false
        layer?.speed=1;layer?.timeOffset=0;layer?.beginTime=0
    }
    override var isFlipped:Bool {true}
    override func hitTest(_ point:NSPoint)->NSView? {nil}
    override var intrinsicContentSize:NSSize {NSSize(width:NSView.noIntrinsicMetric,height:NSView.noIntrinsicMetric)}

    func configure(_ kind:Ambience.Kind,enabled:Bool,balance:String="Automatic"){
        guard self.kind != kind || self.enabled != enabled || self.balance != balance else{return}
        self.balance=balance
        self.kind=kind
        self.enabled=enabled
        refresh(force:true)
    }
    func disconnect(){
        resetClock()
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
        center.addObserver(self,selector:#selector(activity(_:)),name:MotionBudget.activity,object:window)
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
        resetClock()
        animating=play
        if play {lastActivity=CACurrentMediaTime();scheduleRest(quietDelay)}
        geometry=bounds.size
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        layer.sublayers=nil
        layer.masksToBounds=true
        let w=bounds.width,h=bounds.height
        let rate:Float=economy ? 15:24
        func move(_ object:CALayer,_ points:[CGPoint],_ duration:Double,_ phase:Double=0){
            guard play else{return}
            let drift=CAKeyframeAnimation(keyPath:"position")
            drift.values=points.map{NSValue(point:$0)}
            drift.duration=duration
            drift.calculationMode = .cubic
            drift.timeOffset=duration*phase
            drift.repeatCount = .infinity
            drift.preferredFrameRateRange=CAFrameRateRange(minimum:12,maximum:rate,preferred:rate)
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
            light(fill,0.38,0.89,0.52,-0.34,5.7,[at(0.47,0.59),at(0.59,0.56),at(0.52,0.48),at(0.39,0.56)])
            light(warm,0.36,0.38,0.54,-0.91,5.2,[at(0.60,0.46),at(0.53,0.37),at(0.38,0.46),at(0.32,0.63),at(0.62,0.59)])
            light(edge,0.42,0.55,0.57,0.74,6.8,[at(0.37,0.52),at(0.51,0.44),at(0.64,0.52),at(0.53,0.61)])
            light(tint,0.24,0.29,0.44,0.79,4.8,[at(0.49,0.43),at(0.59,0.52),at(0.50,0.44),at(0.41,0.53)])
            let mask=CAGradientLayer()
            mask.frame=bounds
            mask.colors=[NSColor.clear.cgColor,NSColor.white.cgColor,NSColor.white.cgColor,NSColor.clear.cgColor]
            mask.locations=[0,0.24,0.67,0.96]
            layer.mask=mask
        case .field(let hub):
            layer.mask=nil
            guard play else{return}
            let tone=NSColor(hub.colors[3]).usingColorSpace(.sRGB) ?? .purple
            let fill=NSColor(hub.colors[1]).usingColorSpace(.sRGB) ?? .blue
            light(tone,0.30,0.92,1.22,0.23,14.8,[at(0.32,0.44),at(0.5,0.58),at(0.35,0.16),at(0.2,0.66)])
            light(fill,0.34,1.14,1.42,-0.17,18.6,[at(0.87,0.17),at(0.71,0.96),at(0.3,0.79),at(0.61,0.29)])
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
            for i in 0..<(economy ? 6:12) {
                let flake=CALayer()
                let r=CGFloat([2,3,4,2,5,3][i%6])
                flake.bounds=CGRect(x:0,y:0,width:r,height:r*1.12)
                flake.cornerRadius=r*(i%3==0 ? 0.24:0.5)
                flake.backgroundColor=NSColor.white.cgColor
                flake.setAffineTransform(CGAffineTransform(rotationAngle:CGFloat(i)*0.73))
                let x=0.24+CGFloat((i*29)%97)/300
                let duration=Double(h)*0.85/Double(55+(i*7)%31)
                let phase=Double((i*37)%101)/101
                flake.position=at(x,0.11+0.74*phase)
                flake.opacity=0.55
                layer.addSublayer(flake)
                let drift:CGFloat=i%2==0 ? 0.04:-0.047
                move(flake,[at(x,0.10),at(x+drift,0.27),at(x-drift*0.42,0.51),at(x+drift*0.64,0.71),at(x,0.95)],duration,phase)
                let fade=CAKeyframeAnimation(keyPath:"opacity")
                fade.values=[0,0.72,0.46,0.22,0]
                fade.keyTimes=[0,0.12,0.4,0.74,1]
                fade.duration=duration
                fade.timeOffset=phase*duration
                fade.repeatCount = .infinity
                fade.preferredFrameRateRange=CAFrameRateRange(minimum:12,maximum:rate,preferred:rate)
                flake.add(fade,forKey:"soften")
            }
        }
    }
}
