import SwiftUI
import AppKit

// Only the button crosses the resize edge. The owning window ends at the
// coloured surface. Its title bar, shadow and resize handles stay native.
private final class ActionPanel:NSPanel {
    override var canBecomeKey:Bool {false}
    override var canBecomeMain:Bool {false}
    override func constrainFrameRect(_ frameRect:NSRect,to screen:NSScreen?)->NSRect {frameRect}
}

private struct ActionFace:View {
    @ObservedObject var model:StateModel
    var body:some View {
        HaloAction(hub:model.activeHub,title:model.primaryTitle,diameter:96,act:model.performPrimary)
            .overlay {if model.scanning {WorkArc(m:model,edge:104)}}
            .disabled(!model.scanning && model.running)
            .frame(width:108,height:108)
            .preferredColorScheme(.dark)
    }
}

final class ActionAnchor:NSView {
    private var panel:ActionPanel?
    private weak var owner:NSWindow?
    private weak var model:StateModel?
    private var inset:Binding<Bool>?
    private var lastInset:Bool?
    private var paused=false
    private var generation=0
    var buttonFrame:NSRect? {panel?.frame}
    override func hitTest(_ point:NSPoint)->NSView? {nil}
    override var intrinsicContentSize:NSSize {NSSize(width:NSView.noIntrinsicMetric,height:NSView.noIntrinsicMetric)}

    static func frame(for parent:NSRect,sidebar:CGFloat)->NSRect {
        NSRect(x:(parent.midX+sidebar/2-54).rounded(),y:parent.minY-38,width:108,height:108)
    }
    static func needsInset(frame:NSRect,visible:NSRect,fullScreen:Bool)->Bool {
        fullScreen || frame.minY<visible.minY
    }
    func configure(_ m:StateModel,inset:Binding<Bool>,paused:Bool){
        self.model=m
        self.inset=inset
        self.paused=paused
        sync()
    }
    override func viewDidMoveToWindow(){
        super.viewDidMoveToWindow()
        detach()
        guard let window else{return}
        owner=window
        for name in [NSWindow.didResizeNotification,NSWindow.didMoveNotification,
                     NSWindow.didChangeScreenNotification,NSWindow.didChangeOcclusionStateNotification,
                     NSWindow.didDeminiaturizeNotification,NSWindow.didBecomeKeyNotification,
                     NSWindow.didEnterFullScreenNotification,NSWindow.didExitFullScreenNotification,
                     NSWindow.willBeginSheetNotification,NSWindow.didEndSheetNotification,
                     NSWindow.willCloseNotification,NSWindow.willMiniaturizeNotification] {
            NotificationCenter.default.addObserver(self,selector:#selector(changed(_:)),name:name,object:window)
        }
        sync()
    }
    override func layout(){super.layout();sync()}
    @objc private func changed(_ note:Notification){
        if [NSWindow.willCloseNotification,NSWindow.willMiniaturizeNotification,NSWindow.willBeginSheetNotification].contains(note.name){
            hide()
        }else{
            sync()
        }
    }
    private func hide(){
        guard let panel else{return}
        panel.parent?.removeChildWindow(panel)
        panel.orderOut(nil)
        self.panel=nil
    }
    func detach(){
        generation+=1
        lastInset=nil
        NotificationCenter.default.removeObserver(self)
        hide()
        owner=nil
    }
    private func sync(){
        guard let owner,let model,let content=owner.contentView else{return}
        let parent=owner.convertToScreen(content.convert(content.bounds,to:nil))
        let layout=SceneLayout(size:parent.size,collapsed:model.compactRail)
        let rect=Self.frame(for:parent,sidebar:layout.sidebar)
        let screen=owner.screen?.visibleFrame ?? .zero
        let inside=layout.compact || Self.needsInset(frame:rect,visible:screen,fullScreen:owner.styleMask.contains(.fullScreen))
        if lastInset != inside {
            lastInset=inside
            let id=generation
            DispatchQueue.main.async{[weak self] in
                guard let self,self.generation==id,self.lastInset==inside else{return}
                if self.inset?.wrappedValue != inside {self.inset?.wrappedValue=inside}
            }
        }
        guard !inside,!paused,owner.isVisible,!owner.isMiniaturized,owner.attachedSheet==nil,
              !model.summaryVisible,model.req.page.isHero || model.scanning else{hide();return}
        if let panel {
            if panel.frame != rect {panel.setFrame(rect,display:true)}
            if panel.parent !== owner {owner.addChildWindow(panel,ordered:.above)}
            return
        }
        let child=ActionPanel(contentRect:rect,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        child.isReleasedWhenClosed=false
        child.isOpaque=false
        child.backgroundColor = .clear
        child.hasShadow=false
        child.isMovable=false
        child.hidesOnDeactivate=false
        child.isFloatingPanel=false
        child.level=owner.level
        child.collectionBehavior=[.fullScreenAuxiliary,.ignoresCycle]
        let host=NSHostingView(rootView:ActionFace(model:model))
        host.sizingOptions=[]
        child.contentView=host
        child.setFrame(rect,display:false)
        panel=child
        owner.addChildWindow(child,ordered:.above)
    }
}

struct EdgeAnchor:NSViewRepresentable {
    let model:StateModel
    @Binding var inset:Bool
    let paused:Bool
    func makeNSView(context:Context)->ActionAnchor {ActionAnchor()}
    func updateNSView(_ v:ActionAnchor,context:Context){v.configure(model,inset:$inset,paused:paused)}
    static func dismantleNSView(_ v:ActionAnchor,coordinator:()){v.detach()}
}

extension StateModel {
    var primaryTitle:String {
        if scanning {return "Stop"}
        if restoring {return "Opening"}
        if storage==nil {return "Scan"}
        if summaryVisible {return "Review"}
        return activeHub == .home ? "Results":"Explore"
    }
    func performPrimary(){
        guard !accessPresented,selected==nil,message==nil else{return}
        if scanning {setPaused(true);confirmStop=true;return}
        guard !running,req.page.isHero else{return}
        let page=destination(activeHub)
        if storage==nil {start(disk.path)}
        else if !summaryVisible {summary(activeHub)}
        else if page == .growth {growth("All")}
        else {go(page)}
    }
}
