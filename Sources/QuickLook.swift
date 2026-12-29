import AppKit
import Quartz
import SwiftUI

// Restrict keystrokes to Tidy’s list or its own preview. Never install a global hook.
final class ListKeyboard {
    private var monitor:Any?
    weak var model:StateModel?
    func install(_ model:StateModel){
        self.model=model
        guard monitor==nil else{return}
        monitor=NSEvent.addLocalMonitorForEvents(matching:.keyDown){[weak self] e in
            guard let m=self?.model,m.selected==nil,m.message==nil,!m.askClear,!m.scanning,!m.batchOpen,m.trashRequest==nil,!m.accessPresented,
                  let window=e.window, window.isKeyWindow,window.attachedSheet==nil,
                  e.modifierFlags.intersection([.command,.option,.control,.shift]).isEmpty,
                  !(window.firstResponder is NSTextView),!(window.firstResponder is NSTextField) else{return e}
            let preview=window===m.viewer.panel
            guard preview || (window===m.listWindow && m.focusRow != nil) else{return e}
            switch e.keyCode{
            case 49:
                if !e.isARepeat {if preview {m.dismissPreview()}else{m.togglePreview()}}
            case 53:
                if preview {m.dismissPreview()}else{m.focusRow=nil}
            case 125,126:
                m.stepRow(e.keyCode==125 ? 1:-1,preview:preview)
            case 36,76:
                if let row=m.focusRow {m.dismissPreview();m.selected=row}
            default:return e
            }
            return nil
        }
    }
    deinit{if let monitor {NSEvent.removeMonitor(monitor)}}
}

final class QuickViewer:NSObject,NSWindowDelegate {
    private(set) var panel:NSPanel?
    private var preview:QLPreviewView?
    func show(_ url:URL,owner:NSWindow?){
        let window:NSPanel
        if let existing=panel {window=existing}
        else{
            let bounds=owner?.screen?.visibleFrame ?? NSRect(x:0,y:0,width:1100,height:780)
            let width=min(936,bounds.width*0.8),height=min(676,bounds.height*0.80)
            window=NSPanel(contentRect:NSRect(x:bounds.midX-width/2,y:bounds.midY-height/2,width:width,height:height),
                           styleMask:[.titled,.closable,.resizable,.utilityWindow],backing:.buffered,defer:false)
            window.minSize=NSSize(width:420,height:280)
            window.isReleasedWhenClosed=false;window.isFloatingPanel=true
            window.hidesOnDeactivate=true;window.becomesKeyOnlyIfNeeded=false
            window.delegate=self
            window.appearance=NSAppearance(named:.darkAqua)
            panel=window
        }
        let area=window.contentView?.bounds ?? .zero
        if preview==nil {
            let v=QLPreviewView(frame:area)!
            v.autoresizingMask=[.width,.height];v.shouldCloseWithWindow=false
            window.contentView?.addSubview(v)
            preview=v
        }
        window.title=url.lastPathComponent+"    ·    Quick Look    ·    ↑ ↓ Browse    ·    Space to close"
        preview?.previewItem=url as NSURL
        window.makeKeyAndOrderFront(nil)
    }
    func close(){panel?.close()}
    func windowWillClose(_ notification:Notification){
        preview?.previewItem=nil;preview?.close();preview=nil;panel=nil
    }
}

extension StateModel {
    func dismissPreview(){viewer.close()}
    func pickRow(_ i:Int){
        guard let s=storage,s.nodes.indices.contains(i) else{return}
        let modifiers=NSApp.currentEvent?.modifierFlags ?? []
        if modifiers.contains(.command) || modifiers.contains(.shift) {
            toggleItem(i,range:modifiers.contains(.shift));return
        }
        anchor=i
        let count=NSApp.currentEvent?.type == .leftMouseUp ? NSApp.currentEvent?.clickCount ?? 1:1
        let active=viewer.panel != nil
        listWindow=NSApp.keyWindow
        listWindow?.makeFirstResponder(nil)
        focusRow=i
        if count>1 {dismissPreview();open(i)}
        else if active && s.nodes[i].file {showPreview(i)}
        else if active {dismissPreview()}
    }
    func togglePreview(){
        if viewer.panel != nil {dismissPreview();return}
        if let row=focusRow,let s=storage {if s.nodes[row].dir{toggleDisclosure(row)}else{showPreview(row)}}
    }
    func showPreview(_ i:Int){
        guard let s=storage,s.nodes.indices.contains(i) else{return}
        guard !wasMoved(i,s),let u=s.previewable(i) else {
            dismissPreview()
            message="This file is offline, inaccessible, or has changed since the scan. Refresh the location or check it in Finder."
            return
        }
        viewer.show(u,owner:listWindow)
    }
    var fileSequence:[Int] {
        guard let s=storage else{return []}
        if req.page == .dashboard{return Array(s.top.prefix(6))}
        if req.page == .copies{return groupShown(visibleGroups(s))?.ids ?? []}
        if req.page == .map {
            var j=req.folder+1,ids=[Int]()
            while j<Int(s.nodes[req.folder].end){if s.nodes[j].bytes>0 {ids.append(j)};j=Int(s.nodes[j].end)}
            return Array(ids.sorted{s.nodes[$0].bytes>s.nodes[$1].bytes}.prefix(mapLimit))
        }
        return selectionRows
    }
    func toggleDisclosure(_ id:Int){
        if disclosure.contains(id){disclosure.remove(id)}else{disclosure.insert(id)}
    }
    func stepRow(_ direction:Int,preview:Bool){
        guard let s=storage,let current=focusRow else{return}
        let nested = !disclosure.isEmpty && req.page != .copies && req.page != .dashboard && req.page != .map
        let list=nested ? visibleSelectionRows:fileSequence
        guard let position=list.firstIndex(of:current) else{return}
        var next=position+direction
        while list.indices.contains(next) {
            let id=list[next]
            if (!preview || (s.nodes[id].file && !s.nodes[id].cloud)) && !wasMoved(id,s) {
                if !nested && req.page != .copies && req.page != .dashboard && req.page != .map {
                    let newOffset=(next/pageSize)*pageSize
                    if newOffset != offset {offset=newOffset}
                }
                focusRow=id
                if preview {showPreview(id)}
                return
            }
            next+=direction
        }
        NSSound.beep()
    }
}
