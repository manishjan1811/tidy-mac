import AppKit
import Metal
import SwiftUI
import QuartzCore
import ImageIO
import IOKit.ps

// Sample only on demand, never poll the battery on an idle Mac.
enum MotionBudget {
    private static var checked:TimeInterval = -10
    private static var battery=false
    static var unplugged:Bool {
        let now=CACurrentMediaTime()
        if now-checked>3 {
            checked=now
            if let info=IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
               let type=IOPSGetProvidingPowerSourceType(info)?.takeUnretainedValue(){
                battery=(type as String) != "AC Power"
            }
        }
        return battery
    }
    static func limit(_ maximum:Int,onBattery:Bool,mode:String)->Float {
        let cap=mode=="Economy" || (mode=="Automatic" && onBattery) ? 60:120
        return Float(min(cap,max(1,maximum)))
    }
    static var economical:Bool {
        let mode=UserDefaults.standard.string(forKey:"motionBalance70") ?? "Automatic"
        return mode=="Economy" || (mode=="Automatic" && unplugged)
    }
    static let activity=Notification.Name("TidyPoseActivity")
}


// Coordinates are in grid steps, with +y facing the top of the window.
// A grid step is 2.5° horizontally or 2° vertically (half that for the Mac).
struct Viewpoint:Hashable {
    let x:Int
    let y:Int
    static let center=Viewpoint(x:0,y:0)
    static let grid=(-3...3).flatMap{y in (-4...4).map{x in Viewpoint(x:x,y:y)}}
    static func supports(_ hub:Hub)->Bool { hub.page.isHero }

    func filename(_ hub:Hub)->String {
        self == .center ? hub.rawValue : "\(hub.rawValue)-p\(x+4)\(y+3)"
    }
    func image(_ hub:Hub)->CGImage? {
        guard let file=Atelier.dir?.appendingPathComponent(filename(hub)+".webp"),
              let src=CGImageSourceCreateWithURL(file as CFURL,nil) else{return nil}
        return CGImageSourceCreateImageAtIndex(src,0,[kCGImageSourceShouldCacheImmediately:true] as CFDictionary)
    }

    // Hysteresis around each cell prevents repeated decodes at its boundary.
    func nearest(to point:CGPoint)->Viewpoint {
        func axis(_ v:CGFloat,_ i:Int,_ limit:Int)->Int {
            abs(v-CGFloat(i))<0.57 ? i:min(limit,max(-limit,Int(v.rounded())))
        }
        return Viewpoint(x:axis(point.x,x,4),y:axis(point.y,y,3))
    }
}

struct PoseTrack {
    private(set) var target=CGPoint.zero
    private(set) var origin=CGPoint.zero
    private(set) var start:TimeInterval=0
    private(set) var duration:TimeInterval=0
    private(set) var lastPoint:CGPoint?
    static let entrance:TimeInterval=0.48
    static let frame:TimeInterval=1.0/60
    var end:TimeInterval { start+duration }
    static func project(_ p:CGPoint,art:CGRect)->CGPoint {
        func unit(_ v:CGFloat)->CGFloat {max(-1,min(1,v))}
        return CGPoint(x:4*unit((p.x-art.midX)/max(1,art.width*0.83)),
                       y:3*unit((p.y-art.midY)/max(1,art.height*0.68)))
    }
    mutating func enter(at now:TimeInterval){
        self=PoseTrack()
        // Start at the exact angle of the launch poster. The entrance moves
        // the whole layer, not the underlying camera behind the user's back.
        origin = .zero
        start=now
        duration=Self.entrance
    }
    func sample(_ now:TimeInterval)->CGPoint {
        guard duration>0,now<end else{return target}
        let t=max(0,(now-start)/duration)
        let a=duration==Self.entrance ? t*t*(3-2*t):1-(1-t)*(1-t)
        return CGPoint(x:origin.x+(target.x-origin.x)*a,y:origin.y+(target.y-origin.y)*a)
    }
    @discardableResult mutating func move(_ point:CGPoint?,art:CGRect,at now:TimeInterval)->Bool {
        if let p=point,let last=lastPoint,hypot(last.x-p.x,last.y-p.y)<0.65 {return false}
        lastPoint=point
        let next=point.map{Self.project($0,art:art)} ?? .zero
        guard next != target else{return false}
        // During entry retarget its tail. All subsequent motion starts at the
        // current interpolated position, even on a mid-flight reversal.
        origin=sample(now)
        target=next
        start=now
        duration=point==nil ? 0.16:0.086
        return true
    }
}

private enum PoseImage {
    case gpu(MTLTexture)
    case fallback(CGImage)
    var cost:Int {
        switch self {
        case .gpu(let t):return max(t.allocatedSize,t.width*t.height*4)
        case .fallback(let image):return image.bytesPerRow*image.height
        }
    }
}
private final class PoseCache {
    private var recent=[Viewpoint]()
    private var images=[Viewpoint:PoseImage]()
    private var bytes=0
    // Keep the active sweep warm. Only the last cell survives a 1.5 s rest.
    static let budget=28*1024*1024
    func get(_ pose:Viewpoint)->PoseImage? {
        guard let image=images[pose] else{return nil}
        recent.removeAll{$0==pose}
        recent.append(pose)
        return image
    }
    func insert(_ image:PoseImage,for pose:Viewpoint){
        guard images[pose]==nil else{return}
        images[pose]=image
        recent.append(pose)
        bytes+=image.cost
        trim(to:16)
    }
    func trim(to limit:Int){
        while bytes>Self.budget || recent.count>limit {
            let first=recent.removeFirst()
            if let old=images.removeValue(forKey:first){bytes-=old.cost}
        }
    }
}

// The view's display clock runs only while interpolating. Offscreen tests
// have no attached display and use a finite sequence of timer callbacks.
final class RenderSurface:NSView {
    private static let loader=DispatchQueue(label:"local.tidy.viewpoints",qos:.userInitiated)
    private let art=CALayer()
    private var key:Hub?
    private var enabled=false
    private var tracking:NSTrackingArea?
    private weak var trackedView:NSView?
    private var active=false
    private var entered=false
    private var generation=0
    private var decode:DispatchWorkItem?
    private var tick:DispatchWorkItem?
    private var displayClock:CADisplayLink?
    private var trim:DispatchWorkItem?
    private var cache=PoseCache()
    private var track=PoseTrack()
    private var lastActivity:TimeInterval = -1
    private var lastFrame:TimeInterval=0
    private var shown=Viewpoint.center
    private var requested=CGPoint.zero
    private var surface:CAMetalLayer?
    private var fallback=false
    private(set) var blendedFrames=0
    private(set) var lastBlend=CGPoint.zero
    private(set) var updates=0
    private(set) var loads=0
    var pending:Bool { tick != nil || displayClock != nil || decode != nil }
    var currentPose:Viewpoint {shown}
    var followsPointer:Bool { tracking != nil }
    override var intrinsicContentSize:NSSize{NSSize(width:NSView.noIntrinsicMetric,height:NSView.noIntrinsicMetric)}
    override func hitTest(_ point:NSPoint)->NSView? {nil}

    override func layout(){
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        art.bounds=CGRect(origin:.zero,size:bounds.size)
        art.position=CGPoint(x:bounds.midX,y:bounds.midY)
        surface?.frame=art.bounds
        CATransaction.commit()
    }
    private var travel:CGFloat=0
    private var rapid=false
    private let outgoing=CALayer()
    func configure(hub:Hub,enabled:Bool,travel:CGFloat=0,rapid:Bool=false){
        guard key != hub || self.enabled != enabled else{return}
        let changed=key != hub
        let oldKey=key
        let transition=changed && enabled && active && oldKey != nil
        let previous=transition ? Atelier.still(oldKey!):nil
        self.travel=transition ? travel:0
        self.rapid=rapid
        stop()
        if changed {entered=false}
        key=hub
        self.enabled=enabled
        if !enabled {entered=true}
        if art.superlayer == nil {
            art.contentsGravity = .resizeAspect
            layer?.addSublayer(art)
            needsLayout=true
        }
        showStill()
        visibility()
        if active,let previous,let layer,self.travel != 0 {
            let id=generation
            let duration=rapid ? 0.115:0.205
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            outgoing.frame=art.frame
            outgoing.contentsGravity = .resizeAspect
            outgoing.contents=previous
            outgoing.opacity=0
            layer.insertSublayer(outgoing,below:art)
            let fade=CABasicAnimation(keyPath:"opacity")
            fade.fromValue=0.96;fade.toValue=0
            let shift=CABasicAnimation(keyPath:"transform.translation.y")
            shift.fromValue=0;shift.toValue=(isFlipped ? -1:1)*travel*min(133,bounds.height*0.35)
            let group=CAAnimationGroup()
            group.duration=duration;fade.duration=duration;shift.duration=duration
            group.animations=[fade,shift]
            group.timingFunction=CAMediaTimingFunction(name:.easeInEaseOut)
            CATransaction.setCompletionBlock{[weak self] in
                guard let self,self.generation==id else{return}
                self.outgoing.contents=nil;self.outgoing.removeFromSuperlayer()
            }
            outgoing.add(group,forKey:"exit")
            CATransaction.commit()
        }
    }
    override func viewDidMoveToWindow(){
        super.viewDidMoveToWindow()
        NotificationCenter.default.removeObserver(self)
        stop()
        guard let window else{return}
        for name in [NSWindow.didChangeOcclusionStateNotification,NSWindow.didBecomeKeyNotification,
                     NSWindow.didResignKeyNotification,NSWindow.willBeginSheetNotification,
                     NSWindow.didEndSheetNotification,NSWindow.didMiniaturizeNotification,
                     NSWindow.didDeminiaturizeNotification] {
            NotificationCenter.default.addObserver(self,selector:#selector(change(_:)),name:name,object:window)
        }
        for name in [Notification.Name.NSProcessInfoPowerStateDidChange, ProcessInfo.thermalStateDidChangeNotification] {
            NotificationCenter.default.addObserver(self,selector:#selector(change(_:)),name:name,object:nil)
        }
        showStill()
        visibility()
    }
    @objc private func change(_ event:Notification){
        if event.name==NSWindow.willBeginSheetNotification || event.name==NSWindow.didResignKeyNotification {
            stop()
            showStill()
        } else {visibility()}
    }
    private func visibility(){
        guard let key,Viewpoint.supports(key),enabled,let window,window.isKeyWindow,window.occlusionState.contains(.visible),
              !window.isMiniaturized,window.attachedSheet==nil,
              !ProcessInfo.processInfo.isLowPowerModeEnabled,
              ProcessInfo.processInfo.thermalState.rawValue < ProcessInfo.ThermalState.serious.rawValue else{
            if active {stop();showStill()}
            return
        }
        guard !active else{return}
        active=true
        if let view=window.contentView {
            let area=NSTrackingArea(rect:.zero,options:[.mouseEnteredAndExited,.mouseMoved,.inVisibleRect,.activeInKeyWindow],owner:self,userInfo:nil)
            trackedView=view
            tracking=area
            view.addTrackingArea(area)
        }
        guard !entered else{return}
        entered=true
        let now=CACurrentMediaTime()
        track.enter(at:now)
        let position=window.mouseLocationOutsideOfEventStream
        if !bounds.isEmpty && convert(bounds,to:nil).contains(position) {
            track.move(position,art:convert(bounds,to:nil),at:now)
        }
        entrance()
        // Never leave a moving pointer waiting behind a fixed start timer.
        // With the pointer resting on the rail, leave the centre poster alone.
        if track.target != .zero {schedule()}
    }
    private func entrance(){
        let duration=travel==0 ? 0.32:rapid ? 0.22:0.395
        let distance:CGFloat=travel==0 ? 18:travel*(rapid ? 66:145)
        let lift=CAKeyframeAnimation(keyPath:"transform.translation.y")
        lift.values=[(isFlipped ? 1:-1)*distance,(isFlipped ? -1:1)*distance*0.018,0]
        lift.keyTimes=[0,0.79,1]
        lift.timingFunctions=[CAMediaTimingFunction(controlPoints:0.19,0.78,0.28,1),CAMediaTimingFunction(name:.easeInEaseOut)]
        let scale=CAKeyframeAnimation(keyPath:"transform.scale")
        scale.values=[0.955,1.004,1];scale.keyTimes=[0,0.8,1]
        scale.timingFunctions=lift.timingFunctions
        let fade=CABasicAnimation(keyPath:"opacity")
        fade.fromValue=travel==0 ? 0.44:0
        fade.toValue=1
        fade.duration=duration*0.52
        lift.duration=duration;scale.duration=duration
        let group=CAAnimationGroup()
        group.duration=duration
        group.animations=[scale,lift,fade]
        art.add(group,forKey:"arrival")
    }
    private func showStill(){
        guard let key else{return}
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        art.contents=Atelier.still(key)
        art.contentsScale=window?.backingScaleFactor ?? 2
        art.transform=CATransform3DIdentity
        CATransaction.commit()
        shown = .center
        lastBlend = .zero
        surface?.removeFromSuperlayer()
        surface=nil
    }
    func stop(){
        generation+=1
        active=false
        if let tracking {trackedView?.removeTrackingArea(tracking)}
        tracking=nil
        trackedView=nil
        tick?.cancel()
        tick=nil
        finishClock()
        trim?.cancel()
        trim=nil
        decode?.cancel()
        decode=nil
        outgoing.removeAllAnimations();outgoing.contents=nil;outgoing.removeFromSuperlayer()
        art.removeAllAnimations()
        cache=PoseCache()
        track=PoseTrack()
        lastFrame=0
        requested = .zero
        surface?.removeFromSuperlayer()
        surface=nil
        fallback=false
    }
    override func mouseMoved(with event:NSEvent){pointer(event.locationInWindow)}
    override func mouseEntered(with event:NSEvent){pointer(event.locationInWindow)}
    override func mouseExited(with event:NSEvent){pointer(nil)}
    func pointer(_ p:CGPoint?){
        guard active,tracking != nil,!bounds.isEmpty,let window,window.isKeyWindow,window.attachedSheet==nil else{return}
        let now=CACurrentMediaTime()
        if p != nil && now-lastActivity>0.6 {
            lastActivity=now
            NotificationCenter.default.post(name:MotionBudget.activity,object:window)
        }
        if track.move(p,art:convert(bounds,to:nil),at:now){
            trim?.cancel()
            trim=nil
            schedule()
        }
    }
    private func schedule(){
        guard tick==nil,displayClock==nil,active else{return}
        if let screen=motionScreen {
            #if PROFILE_DISPLAY
            let clock=screen.displayLink(target:self,selector:#selector(onRefresh(_:)))
            #else
            let clock=displayLink(target:self,selector:#selector(onRefresh(_:)))
            #endif
            let maximum=MotionBudget.limit(screen.maximumFramesPerSecond,onBattery:MotionBudget.unplugged,
                mode:UserDefaults.standard.string(forKey:"motionBalance70") ?? "Automatic")
            clock.preferredFrameRateRange=CAFrameRateRange(minimum:min(60,maximum),maximum:maximum,preferred:maximum)
            displayClock=clock
            clock.add(to:.main,forMode:.common)
            return
        }
        let id=generation
        let item=DispatchWorkItem{[weak self] in
            guard let self,self.generation==id else{return}
            self.tick=nil
            self.updatePose()
        }
        tick=item
        DispatchQueue.main.asyncAfter(deadline:.now()+max(0,lastFrame+PoseTrack.frame-CACurrentMediaTime()),execute:item)
    }
    private var motionScreen:NSScreen? {
        #if PROFILE_DISPLAY
        return NSScreen.main
        #else
        guard let window,window.isVisible,!isHiddenOrHasHiddenAncestor else{return nil}
        return window.screen
        #endif
    }
    @objc private func onRefresh(_ sender:CADisplayLink){
        guard sender===displayClock else{return}
        updatePose(presentation:sender.targetTimestamp)
    }
    private func finishClock(){
        displayClock?.invalidate()
        displayClock=nil
    }
    private func updatePose(presentation:TimeInterval?=nil){
        guard active,let key else{return}
        let now=CACurrentMediaTime()
        lastFrame=now
        updates+=1
        let predicted=min(now+0.004,max(now,presentation ?? now))
        let point=track.sample(predicted)
        requested=point
        displayTarget(key)
        if predicted<track.end {schedule();return}
        finishClock()
        // Keep neighbouring angles for reversals during a sweep. Release them
        // after the pointer settles, without starting an idle rendering loop.
        let id=generation
        let item=DispatchWorkItem{[weak self] in
            guard let self,self.generation==id else{return}
            self.cache.trim(to:self.requested == .zero ? 0:4)
            self.trim=nil
        }
        trim=item
        DispatchQueue.main.asyncAfter(deadline:.now()+1.5,execute:item)
    }
    private func displayTarget(_ key:Hub) {
        guard requested != lastBlend else{return}
        if requested == .zero {showStill();return}
        let cell=PoseCell(requested)
        let poses=fallback ? [shown.nearest(to:requested)]:cell.samples
        let edge=key == .home ? 832:704
        var missing=[Viewpoint]()
        var textures=[MTLTexture]()
        for p in poses {
            switch cache.get(p){
            case .gpu(let texture):textures.append(texture)
            case .fallback(let image):
                present(image,pose:p)
                lastBlend=requested
                return
            case nil:if !missing.contains(p){missing.append(p)}
            }
        }
        if missing.isEmpty,let renderer=PoseBlend.shared,textures.count==4 {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            let layer:CAMetalLayer
            if let surface {layer=surface}
            else {
                layer=renderer.makeLayer(edge:edge)
                layer.frame=art.bounds
                art.addSublayer(layer)
                surface=layer
            }
            let drawn=renderer.draw(textures,fraction:cell.fraction,in:layer)
            if drawn {
                art.contents=nil
                shown=shown.nearest(to:requested)
                lastBlend=requested
                blendedFrames+=1
            }
            CATransaction.commit()
            if !drawn && tick==nil && CACurrentMediaTime()-track.end<0.12 {schedule()}
            return
        }
        guard decode==nil,!missing.isEmpty else{return}
        let id=generation,needed=missing,useGPU = !fallback
        loads+=needed.count
        let job=DispatchWorkItem{[weak self] in
            let results=autoreleasepool { () -> [(Viewpoint,PoseImage)] in
                var output=[(Viewpoint,PoseImage)]()
                for pose in needed {
                    if useGPU,let ready=PoseBlend.shared?.prepared(pose,hub:key,edge:edge) {
                        output.append((pose,.gpu(ready)))
                        continue
                    }
                    guard let cg=pose.image(key) else{return []}
                    if useGPU,let texture=PoseBlend.shared?.upload(cg,edge:edge) {
                        output.append((pose,.gpu(texture)))
                    }else{output.append((pose,.fallback(cg)))}
                }
                return output
            }
            DispatchQueue.main.async{[weak self] in
                guard let self,self.generation==id else{return}
                self.decode=nil
                if results.isEmpty {self.showStill();return}
                if useGPU && results.contains(where:{if case .fallback = $0.1{return true};return false}) {
                    self.fallback=true
                    self.cache=PoseCache()
                    self.showStill()
                }else{
                    for (p,frame) in results {self.cache.insert(frame,for:p)}
                }
                // A missing frame can now be submitted without waiting for another vsync.
                self.displayTarget(key)
            }
        }
        decode=job
        Self.loader.async(execute:job)
    }
    private func present(_ image:CGImage?,pose:Viewpoint){
        guard let image else{showStill();return}
        let blend=CABasicAnimation(keyPath:"contents")
        blend.fromValue=art.contents
        blend.toValue=image
        blend.duration=0.045
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        art.contents=image
        art.add(blend,forKey:"viewpoint")
        CATransaction.commit()
        shown=pose
    }
}
