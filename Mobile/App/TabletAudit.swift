#if targetEnvironment(simulator)
import UIKit
import SwiftUI

// Exercise the real navigation and layout with local, disposable fixtures only.
@MainActor enum TabletAudit {
    static var started = false

    static func run(files:Library, media:Library, page:Binding<Page>) async {
        guard !started, UIDevice.current.userInterfaceIdiom == .pad else { return }
        started = true
        try? await Task.sleep(for:.seconds(1))
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first,
              let window = scene.windows.first(where:\.isKeyWindow),
              let root = window.rootViewController else { return }
        let out = URL.documentsDirectory
        var log = ""
        let small = min(window.bounds.width,window.bounds.height)
        let big = max(window.bounds.width,window.bounds.height)
        precondition(RailStyle(width:430,height:900,large:false) == .bottom)
        precondition(RailStyle(width:768,height:1024,large:false) == .compact)
        precondition(RailStyle(width:1024,height:768,large:false) == .full)
        precondition(RailStyle(width:1024,height:768,large:true) == .bottom)

        func capture(_ name:String, _ target:Page, size:CGSize, force:Bool = false) async {
            let actual = !force && (window.bounds.width > window.bounds.height) == (size.width > size.height)
            var child: UIViewController?
            let view:UIView
            if actual {
                page.wrappedValue = target
                view = window
            } else {
                // Multitasking can deny a rotation request. Render a fixed-size native
                // host in that case and disclose this in the attached audit log.
                let host = UIHostingController(rootView:Shell(testPage:target,folders:files,photos:media)
                    .preferredColorScheme(.dark).tint(.white).frame(width:size.width,height:size.height))
                root.addChild(host)
                host.view.frame = CGRect(origin:.zero,size:size)
                root.view.addSubview(host.view)
                host.didMove(toParent:root)
                view = host.view
                child = host
            }
            try? await Task.sleep(for:.milliseconds(850))
            view.layoutIfNeeded()
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let image = UIGraphicsImageRenderer(bounds:view.bounds,format:format).image { _ in
                view.drawHierarchy(in:view.bounds,afterScreenUpdates:true)
            }
            let data = image.pngData()!
            precondition(data.count > 10000)
            try! data.write(to:out.appendingPathComponent("iPad-"+name+".png"))
            log += "\(name) \(actual ? "window" : "sized host") \(view.bounds.size)\n"
            child?.willMove(toParent:nil)
            child?.view.removeFromSuperview()
            child?.removeFromParent()
        }
        func populate(_ model:Library) {
            let kinds:[Kind] = model.photos ? [.video,.photo] : [.video,.archive,.photo,.sound,.document,.other]
            var data = Report()
            for i in 0..<18 {
                let kind = kinds[i % kinds.count]
                let name = ["Walkthrough.mov","Shooting schedule and production deliverables.zip","Preview.png","Session.wav","Outline.pdf","Sample.bin"][i%6]
                let title = model.photos ? (i%2 == 0 ? "Clip \(i).mov" : "Capture \(i).jpg") : name
                let path = model.photos ? "Camera · 1920 × 1080" : "Projects/Editorial/Exports/\(i)/"+title
                data.rows.append(Entry(id:"demo\(i)",name:title,detail:path,kind:kind,bytes:Int64(104_000_000-i*4_300_000),date:nil,url:out.appendingPathComponent(title)))
            }
            model.report = data
            model.scope = model.photos ? "Selected photos" : "Editing projects"
            model.measured = true
            model.selected = ["demo1","demo2"]
            model.history = (0..<4).map { i in
                Snapshot(id:UUID(),scope:model.scope,name:model.scope,date:Date().addingTimeInterval(Double(-86400*i)),size:data.size-Int64(i*100_000_000),count:18,partial:false)
            }
        }
        for landscape in [false,true] {
            files.report = nil; media.report = nil
            files.history = []; media.history = []
            files.selected = []; media.selected = []
            page.wrappedValue = .home
            let orientation = landscape ? "Landscape":"Portrait"
            let targetSize = CGSize(width:landscape ? big:small,height:landscape ? small:big)
            scene.requestGeometryUpdate(.iOS(interfaceOrientations:landscape ? .landscapeRight:.portrait)) { error in
                print("Rotation unavailable",error.localizedDescription)
            }
            try? await Task.sleep(for:.seconds(2))
            await capture(orientation,.home,size:targetSize)
            await capture(orientation+"-Files",.files,size:targetSize)
            await capture(orientation+"-Photos",.media,size:targetSize)
            await capture(orientation+"-Growth",.history,size:targetSize)
            populate(files); populate(media)
            await capture(orientation+"-FileResults",.files,size:targetSize)
            await capture(orientation+"-PhotoResults",.media,size:targetSize)
            await capture(orientation+"-History",.history,size:targetSize)
            await capture(orientation+"-Recent",.home,size:targetSize)
        }
        await capture("Narrow",.files,size:CGSize(width:390,height:844),force:true)
        for landscape in [false,true] {
            let orientation = landscape ? "Landscape":"Portrait"
            let targetSize = CGSize(width:landscape ? big:small,height:landscape ? small:big)
            let row = Entry(id:"preview-fixture",name:"TidyMark.png",detail:"Design/Brand/Icons/TidyMark.png",kind:.photo,bytes:nil,date:nil)
            let preview = UIHostingController(rootView:Detail(row:row,model:files)
                .preferredColorScheme(.dark).frame(width:targetSize.width,height:targetSize.height))
            root.addChild(preview)
            preview.view.frame = CGRect(origin:.zero,size:targetSize)
            root.view.addSubview(preview.view)
            preview.didMove(toParent:root)
            try? await Task.sleep(for:.seconds(2))
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            let capture = UIGraphicsImageRenderer(bounds:preview.view.bounds,format:format).image { _ in
                preview.view.drawHierarchy(in:preview.view.bounds,afterScreenUpdates:true)
            }
            try! capture.pngData()!.write(to:out.appendingPathComponent("iPad-"+orientation+"-Preview.png"))
            log += orientation + "-Preview sized host\n"
            preview.willMove(toParent:nil)
            preview.view.removeFromSuperview()
            preview.removeFromParent()
        }
        try! Data(log.utf8).write(to:out.appendingPathComponent("iPad-audit.txt"))
    }
}
#endif
