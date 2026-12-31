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
            status.attach(model,open:{openWindow(id:"main")},settings:{openSettings()})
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
    func attach(_ m:StateModel,open:@escaping ()->Void,settings:@escaping ()->Void) {
        self.open=open;self.settings=settings
        guard model !== m else {return}
        model=m
        subscriptions.removeAll()
        options.objectWillChange.sink { [weak self] in self?.schedule() }.store(in:&subscriptions)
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
            let status=NSStatusBar.system.statusItem(withLength:NSStatusItem.variableLength)
            status.autosaveName="TidyMeters"
            let menu=NSMenu()
            menu.autoenablesItems=false
            menu.delegate=self
            status.menu=menu
            status.button?.font = .monospacedDigitSystemFont(ofSize:12,weight:.medium)
            item=status
        }
        guard let button=item?.button else {return}
        var text=[String](), detail=[String]()
        if options.storage {
            let warning=m.free<Int64(m.warningGB)*1_000_000_000 ? "⚠ " : ""
            let compact=String(format:"%.1f GB",Double(m.free)/1e9)
            text.append(warning+(options.network && m.free>=1_000_000_000 ? compact : size(m.free)+" free"))
            detail.append(size(m.free)+" free on Mac")
        }
        if options.network {
            let meter=options.meter
            text.append(meter.current?.compact(bits:options.bits) ?? meter.state)
            if let rate=meter.current {
                detail.append((meter.link?.label ?? "Network")+" · Download "+TrafficRate.format(rate.down,bits:options.bits)+" · Upload "+TrafficRate.format(rate.up,bits:options.bits))
            } else {detail.append(meter.state)}
        }
        let title=text.joined(separator:"  ")
        if title != button.title {button.title=title}
        let hint=detail.joined(separator:"\n")
        button.toolTip=hint
        button.setAccessibilityLabel("Tidy · "+hint)
        if needsShow {item?.isVisible=true}
    }
    @objc private func invoke(_ sender:NSMenuItem) {
        if actions.indices.contains(sender.tag) {actions[sender.tag]()}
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
                NSApp.activate(ignoringOtherApps:true)
                self?.open?()
                if !m.scanning && !m.accessPresented && m.selected == nil {m.go(page)}
            }
        }
        add(size(m.free)+" free on Mac")
        if m.free<Int64(m.warningGB)*1_000_000_000 { add("Low storage • below \(m.warningGB) GB") }
        if let row=m.comparison.lines.first(where:{($0.delta ?? 0)>0 && ["Apps","Projects","Temp","Codex"].contains($0.point.group)}) {
            add(sourceTitle(row.point)+"  "+signedSize(row.delta ?? 0))
        }
        if options.network,let link=options.meter.link {add(link.label+"  ·  ↓ Download  ↑ Upload")}
        menu.addItem(.separator())
        route("Open Tidy",.home)
        route("Network speed",.networkSpeed)
        route("Saved scans",.recent)
        route("Review list",.review)
        route("All tools",.tools)
        route("Review growth",.growth)
        route("Temp processes",.processes)
        route("Monitoring settings",.monitor)
        add(m.running ? "Working…":"Update Mac data",enabled:!m.running && !m.accessPresented && m.selected == nil) { [weak self] in
            NSApp.activate(ignoringOtherApps:true);self?.open?()
            if !m.running && !m.accessPresented && m.selected == nil {m.go(.home);m.start(dataRoot)}
        }
        menu.addItem(.separator())
        add("Show free space",checked:options.storage) { [weak self] in self?.options.storage.toggle() }
        add("Show network speed",checked:options.network) { [weak self] in self?.options.network.toggle() }
        add("Settings…") { [weak self] in NSApp.activate(ignoringOtherApps:true);self?.settings?() }
        menu.addItem(.separator())
        add("Quit Tidy") { NSApp.terminate(nil) }
    }
}
