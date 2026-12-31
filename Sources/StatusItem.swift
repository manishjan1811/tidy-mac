import AppKit
import SwiftUI
import Combine

struct MenuBridge:ViewModifier {
    let model:StateModel
    let status:TidyStatusItem
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    func body(content:Content)->some View {
        content.onAppear {
            status.attach(model,open:{
                if LoginWindow.shared.waiting {
                    LoginWindow.shared.reveal(model)
                } else {
                    openWindow(id:"main")
                    NSApp.activate(ignoringOtherApps:true)
                }
            },settings:{openSettings()})
        }
    }
}

// Keep updates out of the SwiftUI scene graph. A status item can be
// removed completely without rebuilding the main window or its commands.
@MainActor final class TidyStatusItem:NSObject,NSMenuDelegate {
    private var item:NSStatusItem?
    private let options=MeterPreferences.shared
    private var subscriptions=Set<AnyCancellable>()
    private weak var model:StateModel?
    private var open:(()->Void)?
    private var settings:(()->Void)?
    private var actions=[()->Void]()
    private var pending=false
    private var lastBadges=[MeterBadge]()
    func attach(_ m:StateModel,open:@escaping ()->Void,settings:@escaping ()->Void) {
        self.open=open;self.settings=settings
        guard model !== m else {return}
        model=m
        subscriptions.removeAll()
        options.objectWillChange.sink { [weak self] in self?.schedule() }.store(in:&subscriptions)
        MemoryMonitor.shared.$updated.sink { [weak self] _ in
            if self?.options.ram==true {self?.schedule()}
        }.store(in:&subscriptions)
        options.meter.$current.removeDuplicates().sink { [weak self] _ in
            if self?.options.network == true {self?.schedule()}
        }.store(in:&subscriptions)
        options.meter.$state.removeDuplicates().sink { [weak self] _ in
            if self?.options.network == true {self?.schedule()}
        }.store(in:&subscriptions)
        m.$free.removeDuplicates().sink { [weak self] _ in self?.schedule() }.store(in:&subscriptions)
        m.$warningGB.removeDuplicates().sink { [weak self] _ in self?.schedule() }.store(in:&subscriptions)
    }
    private func schedule() {
        guard !pending else {return}
        pending=true
        DispatchQueue.main.async { [weak self] in self?.pending=false;self?.refresh() }
    }
    private func refresh() {
        guard let m=model else {return}
        guard options.visible else {
            item?.isVisible=false
            actions=[]
            return
        }
        let needsShow=item == nil || item?.isVisible == false
        if item == nil {
            let status=NSStatusBar.system.statusItem(withLength:81)
            status.autosaveName="TidyMeters"
            let menu=NSMenu()
            menu.autoenablesItems=false
            menu.delegate=self
            status.menu=menu
            status.button?.imagePosition = .imageOnly
            status.button?.imageScaling = .scaleNone
            item=status
        }
        guard let button=item?.button else {return}
        var cells=[MeterBadge](), detail=[String]()
        if options.storage {
            cells.append(.storage(m.free,threshold:m.warningGB))
            detail.append(size(m.free)+" free on Mac")
        }
        if options.ram {
            let percent=MemoryMonitor.shared.stats?.percent
            cells.append(.ram(percent))
            if let percent,let stamp=MemoryMonitor.shared.updated {
                detail.append("RAM at "+stamp.formatted(date:.abbreviated,time:.standard)+" · \(percent)%")
            } else {detail.append("RAM · Select Scan RAM for a reading")}
        }
        let meter=options.meter
        if options.network {detail.append(meter.link?.label ?? meter.state)}
        if options.download {
            cells.append(.speed(meter.current?.down,down:true))
            detail.append("Download "+(meter.current.map{TrafficRate.format($0.down,bits:false)} ?? meter.state))
        }
        if options.upload {
            cells.append(.speed(meter.current?.up,down:false))
            detail.append("Upload "+(meter.current.map{TrafficRate.format($0.up,bits:false)} ?? meter.state))
        }
        let width=MeterBadge.width(cells)+8
        if item?.length != width {item?.length=width}
        if cells != lastBadges {
            button.image=MeterBadge.image(cells)
            lastBadges=cells
        }
        let hint=detail.joined(separator:"\n")
        if button.toolTip != hint {
            button.toolTip=hint
            button.setAccessibilityLabel("Tidy · "+hint)
        }
        if needsShow {item?.isVisible=true}
    }
    @objc private func invoke(_ sender:NSMenuItem) {
        guard actions.indices.contains(sender.tag) else {return}
        // Finish AppKit menu tracking before changing the scene or activating.
        let action=actions[sender.tag]
        DispatchQueue.main.async { action() }
    }
    func menuNeedsUpdate(_ menu:NSMenu) {
        guard let m=model else {return}
        actions=[]
        menu.removeAllItems()
        func add(_ name:String,enabled:Bool=true,checked:Bool?=nil,action:(()->Void)?=nil) {
            let entry=NSMenuItem(title:name,action:action == nil ? nil:#selector(invoke(_:)),keyEquivalent:"")
            entry.target=self
            entry.isEnabled=enabled && action != nil
            if let checked { entry.state=checked ? .on:.off }
            if let action {entry.tag=actions.count; actions.append(action)}
            menu.addItem(entry)
        }
        func route(_ name:String,_ page:Page) {
            add(name) { [weak self] in
                self?.open?()
                if !m.scanning && !m.accessPresented && m.selected == nil {m.go(page)}
            }
        }
        add(size(m.free)+" free on Mac")
        if m.free<Int64(m.warningGB)*1_000_000_000 { add("Low storage • below \(m.warningGB) GB") }
        if let row=m.comparison.lines.first(where:{($0.delta ?? 0)>0 && ["Apps","Projects","Temp","Codex"].contains($0.point.group)}) {
            add(sourceTitle(row.point)+"  "+signedSize(row.delta ?? 0))
        }
        if options.network,let link=options.meter.link {
            add(link.label+"  ·  "+[options.download ? "↓ Download":nil,options.upload ? "↑ Upload":nil].compactMap{$0}.joined(separator:"  "))
        }
        menu.addItem(.separator())
        route("Open Tidy",.home)
        route("Network speed",.networkSpeed)
        add("Scan RAM") { MemoryMonitor.shared.scan() }
        if let date=MemoryMonitor.shared.updated {add("RAM snapshot · "+date.formatted(date:.abbreviated,time:.standard))}
        route("RAM usage",.memory)
        route("Saved scans",.recent)
        route("Review list",.review)
        route("All tools",.tools)
        route("Review growth",.growth)
        route("Temp processes",.processes)
        route("Monitoring settings",.monitor)
        add(m.running ? "Working…":"Update Mac data",enabled:!m.running && !m.accessPresented && m.selected == nil) { [weak self] in
            self?.open?()
            if !m.running && !m.accessPresented && m.selected == nil {m.go(.home);m.start(dataRoot)}
        }
        menu.addItem(.separator())
        add("Show free space",checked:options.storage) { [weak self] in self?.options.storage.toggle() }
        add("Show last RAM scan",checked:options.ram) { [weak self] in self?.options.ram.toggle() }
        add("Show download",checked:options.download) { [weak self] in self?.options.download.toggle() }
        add("Show upload",checked:options.upload) { [weak self] in self?.options.upload.toggle() }
        add("Settings…") { [weak self] in NSApp.activate(ignoringOtherApps:true);self?.settings?() }
        menu.addItem(.separator())
        add("Quit Tidy") { NSApp.terminate(nil) }
    }
}
