import AppKit
import SwiftUI
import UserNotifications
import Darwin

// macOS doesn't expose the Full Disk Access toggle as a public status API.
// Test directory handles only. Never enumerate personal data during setup.
enum DirectoryAccess:Equatable {
    case readable,limited,unknown
    static func probe(_ paths:[String])->Self {
        var success=false
        for path in paths {
            let fd=Darwin.open(path,O_RDONLY|O_DIRECTORY|O_NOFOLLOW|O_CLOEXEC)
            if fd>=0 {Darwin.close(fd);success=true}
            else if errno==EPERM || errno==EACCES {return .limited}
            else if errno != ENOENT {return .unknown}
        }
        return success ? .readable:.unknown
    }
    static func protectedFolders()->Self {
        probe([home+"/Library/Mail",home+"/Library/Messages"])
    }
    var label:String {
        switch self {
        case .readable:return "Checked locations readable"
        case .limited:return "Access limited"
        case .unknown:return "Access unconfirmed"
        }
    }
}

final class AccessStatus:ObservableObject {
    @Published var disk:DirectoryAccess?
    @Published var folders:DirectoryAccess?
    @Published var notifications:UNAuthorizationStatus?
    @Published var waiting=false
    @Published var returned=false
    @Published var checkedFolders=false
    @Published var folderResults=[String:DirectoryAccess]()
    @Published var showNotice=false
    @Published var needsReview=false
    static let seenKey="accessIntroSeen"
    static let foldersKey="accessCheckedFolders"
    static let folderNames=["Desktop","Documents","Downloads"]
    @Published var requesting=false
    @Published var restarting=false
    @Published var error=""
    @Published var alertError=""
    func updateNotifications(_ status:UNAuthorizationStatus){
        notifications=status
        if status != .notDetermined {alertError=""}
    }
    @Published private(set) var lastChecked:Date?
    @Published private(set) var checkingDisk=false
    private var checkID=0
    static let visitedKey="accessSetupBuild"
    static let pendingKey="accessSettingsPending"
    static var fixture:Bool {ProcessInfo.processInfo.environment["TIDY_FIXTURES"]=="1"}
    enum Presentation:Equatable {case intro,review,success,quiet}
    static func presentation(seen:Bool,pending:Bool,disk:DirectoryAccess)->Presentation {
        if disk == .readable {return pending ? .success:.quiet}
        if pending || seen {return .review}
        return .intro
    }
    func start(_ completion:@escaping (Presentation)->Void){
        guard !Self.fixture else{return}
        let prefs=UserDefaults.standard
        let pending=prefs.bool(forKey:Self.pendingKey) || CommandLine.arguments.contains("--access-reopened")
        let seen=prefs.bool(forKey:Self.seenKey) || prefs.string(forKey:Self.visitedKey) != nil
        // Consume the return marker once, including if macOS did the relaunch.
        prefs.removeObject(forKey:Self.pendingKey)
        prefs.set(true,forKey:Self.seenKey)
        returned=pending
        checkedFolders=prefs.bool(forKey:Self.foldersKey)
        check { disk in
            let decision=Self.presentation(seen:seen,pending:pending,disk:disk)
            self.needsReview=decision == .review
            self.showNotice=pending
            completion(decision)
        }
    }
    func check(completion:((DirectoryAccess)->Void)?=nil){
        guard !Self.fixture else{return}
        checkID+=1
        let token=checkID
        checkingDisk=true
        if disk != .readable {disk=nil}
        DispatchQueue.global(qos:.utility).async{
            var result=DirectoryAccess.protectedFolders()
            if result != .readable {
                // The OS can settle a new grant after the first launch probe.
                Thread.sleep(forTimeInterval:0.4)
                result=DirectoryAccess.protectedFolders()
            }
            let verified=result
            DispatchQueue.main.async{
                guard self.checkID==token else{return}
                self.disk=verified
                self.lastChecked=Date();self.checkingDisk=false
                if verified != .readable {self.needsReview=true}
                if verified == .readable {
                    self.needsReview=false
                    if !self.waiting {UserDefaults.standard.removeObject(forKey:Self.pendingKey)}
                }
                completion?(verified)
            }
        }
        UNUserNotificationCenter.current().getNotificationSettings{ settings in
            DispatchQueue.main.async {
                guard self.checkID==token else{return}
                self.updateNotifications(settings.authorizationStatus)
            }
        }
    }
    func checkFolders(){
        guard !Self.fixture,!requesting else{return}
        requesting=true
        DispatchQueue.global(qos:.userInitiated).async {
            // Attempt all three even when the first has been denied.
            let results=Self.folderNames.map{DirectoryAccess.probe([home+"/"+$0])}
            DispatchQueue.main.async {
                self.folderResults=Dictionary(uniqueKeysWithValues:zip(Self.folderNames,results))
                self.checkedFolders=true
                UserDefaults.standard.set(true,forKey:Self.foldersKey)
                self.folders=results.contains(.limited) ? .limited:results.contains(.unknown) ? .unknown:.readable
                self.requesting=false
            }
        }
    }
    func openSettings(_ preference:String){
        guard !Self.fixture else{return}
        error=""
        if preference=="Privacy_AllFiles" {
            waiting=true
            UserDefaults.standard.set(true,forKey:Self.pendingKey)
        }
        let address=preference=="notifications" ? "com.apple.Notifications-Settings.extension?id="+(Bundle.main.bundleIdentifier ?? ""):"com.apple.preference.security?"+preference
        if let u=URL(string:"x-apple.systempreferences:"+address),NSWorkspace.shared.open(u){return}
        error="Open System Settings manually and choose Privacy & Security or Notifications."
    }
    func finish(){
        guard !Self.fixture else{return}
        UserDefaults.standard.set(true,forKey:Self.seenKey)
        needsReview=disk != .readable
        showNotice=false
        UserDefaults.standard.removeObject(forKey:Self.pendingKey)
        waiting=false
        returned=false
        error=""
        alertError=""
    }
    func requestReopen(_ model:StateModel){
        guard !Self.fixture,!restarting,!requesting,waiting,!model.running,!model.enriching else{return}
        restarting=true
        model.accessPresented=false
    }
    func afterDismiss(_ model:StateModel){
        guard restarting else{finish();return}
        guard !Self.fixture,!model.running,!model.enriching else{
            restarting=false
            model.message="Finish the current task before restarting Tidy."
            return
        }
        let url=Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/TidyReopen")
        let helper=Process()
        helper.executableURL=url
        helper.arguments=[String(getpid())]
        let prefs=UserDefaults.standard
        prefs.set(true,forKey:Self.seenKey)
        prefs.set(true,forKey:Self.pendingKey)
        do {
            try helper.run()
            DispatchQueue.main.async {
                if NSApp.windows.contains(where:{$0.attachedSheet != nil}){
                    helper.terminate()
                    self.restarting=false
                    model.message="Close the other sheet, then quit and reopen Tidy."
                    return
                }
                NSApp.terminate(nil)
            }
        }catch{
            restarting=false
            model.message="Could not restart automatically. Quit Tidy and open it from Applications."
        }
    }
}

struct AccessBanner:View {
    @ObservedObject var status:AccessStatus
    @ObservedObject var model:StateModel
    var body:some View{
        if status.needsReview || status.showNotice {
            HStack(spacing:8){
                Image(systemName:status.needsReview ? "lock.fill":"checkmark.circle.fill")
                    .foregroundStyle(status.needsReview ? amber:mint)
                Text(status.needsReview ? (status.disk == .unknown ? "Disk access unconfirmed":"Protected folders need review"):"Tidy reopened • Protected folders readable")
                    .font(.system(size:13,weight:.medium))
                if status.needsReview {
                    Button("Review access"){model.permissions()}.buttonStyle(.link)
                }else{
                    Button("Full scan"){model.start(dataRoot,then:.dashboard,force:true); status.showNotice=false}
                        .buttonStyle(.link).disabled(model.running || model.enriching)
                }
                Button{status.showNotice=false;status.needsReview=false}label:{Image(systemName:"xmark.circle.fill").foregroundStyle(muted)}
                    .buttonStyle(.plain).accessibilityLabel("Dismiss access notice")
            }.padding(.horizontal,12).padding(.vertical,7)
                .background(.black.opacity(0.23),in:Capsule()).frame(maxWidth:.infinity,alignment:.trailing).padding(.trailing,24)
        }
    }
}

struct AccessSetup:View {
    @ObservedObject var model:StateModel
    @ObservedObject var status:AccessStatus
    private var readable:Bool {status.disk == .readable}
    private var unavailable:Bool {status.requesting || status.restarting}
    private var folderText:String {
        if status.requesting{return "Checking folder access…"}
        if let folders=status.folders {
            if folders == .readable {return "Desktop, Documents and Downloads are readable."}
            return "Check in Settings · "+AccessStatus.folderNames.filter{status.folderResults[$0] != .readable}.joined(separator:", ")
        }
        if status.checkedFolders {return "Checked previously. Use Check to verify this session."}
        return "Desktop, Documents and Downloads. Drives may ask when opened."
    }
    private var alertText:String {
        switch status.notifications {
        case .authorized,.ephemeral,.provisional:
            return model.alerts ? "On · Warn below \(model.warningGB) GB free.":"Notifications allowed. Alerts are off."
        case .denied:return "Notifications are off in macOS."
        case .notDetermined:return "Optional warnings when your disk runs low."
        default:return "Checking notification settings…"
        }
    }
    private func row<Buttons:View>(_ title:String,_ note:String,_ page:Page,_ tint:Hub,@ViewBuilder buttons:()->Buttons)->some View{
        HStack(spacing:15){
            TaskBadge(page:page,theme:tint,edge:36)
            VStack(alignment:.leading,spacing:5){
                Text(title).font(.system(size:16,weight:.semibold))
                Text(note).foregroundStyle(muted).font(.system(size:13)).fixedSize(horizontal:false,vertical:true)
            }
            Spacer(minLength:6)
            buttons().buttonStyle(SetupButton())
        }.padding(.horizontal,17).frame(minHeight:79).padding(.vertical,3).glassCard(tint.colors[4])
    }
    private var diskText:String {
        if readable {return "Protected folders are readable. A scan can still encounter restricted items."}
        if status.disk==nil {return "Checking protected folders…"}
        if status.waiting {return "Enable this copy of Tidy in Privacy & Security. Choose Quit & Reopen if macOS offers it."}
        return "Allows access to private files, including mail and messages. Only grant access to the app you trust."
    }
    var body:some View{
        VStack(alignment:.leading,spacing:12){
            HStack(spacing:14){
                Jewel(hub:.protect,edge:92)
                    .shadow(color:.pink.opacity(0.32),radius:14,y:5)
                VStack(alignment:.leading,spacing:6){
                    Text(readable ? "Tidy access":"Set up Tidy").font(.system(size:33,weight:.regular))
                    Text("Choose what Tidy can check on this Mac.").font(.system(size:15)).foregroundStyle(muted)
                }
                Spacer()
                Button{status.check()}label:{Image(systemName:"arrow.clockwise").font(.system(size:15,weight:.medium)).frame(width:33,height:33).background(.white.opacity(0.12),in:Circle())}
                    .buttonStyle(Press()).help("Check access again").accessibilityLabel("Check access again").disabled(unavailable)
            }
            row("Full Disk Access",diskText,.guarded,.protect){
                if readable {
                    Label("Readable",systemImage:"checkmark.circle.fill").font(.system(size:13,weight:.semibold)).foregroundStyle(mint)
                }else{
                    Button("Open Settings"){status.openSettings("Privacy_AllFiles")}.disabled(status.disk==nil || unavailable)
                }
            }
            if !readable {
                HStack{
                    Text(Bundle.main.bundleURL.path).lineLimit(1).truncationMode(.middle).textSelection(.enabled)
                    Spacer()
                    Button("Show in Finder"){NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])}.buttonStyle(.link)
                }.foregroundStyle(muted).font(.system(size:12)).padding(.horizontal,8)
            }
            row("Files & Folders",folderText,.folder,.files){
                if status.folders == .limited {Button("Settings"){status.openSettings("Privacy_FilesAndFolders")}}
                Button(status.folders == .readable ? "Recheck":"Check"){status.checkFolders()}.disabled(unavailable)
            }
            row("Low-space alerts",alertText,.monitor,.activity){
                if status.notifications == .denied {
                    Button("Settings"){status.openSettings("notifications")}
                }else{
                    Button(model.alerts ? "Turn off":"Enable"){model.toggleAlerts()}.disabled(status.notifications==nil || unavailable)
                }
            }
            if status.waiting {
                Text("If you enabled access, restart Tidy once to apply the change.").font(.callout).foregroundStyle(muted)
            }
            if !status.error.isEmpty {Text(status.error).font(.callout).foregroundStyle(amber)}
            if !status.alertError.isEmpty && status.notifications == .notDetermined {Text(status.alertError).font(.callout).foregroundStyle(amber)}
            HStack(spacing:12){
                Label("Scans stay on this Mac",systemImage:"lock.fill").font(.system(size:12)).foregroundStyle(muted)
                Spacer()
                Button(readable ? "Done":"Continue for now"){
                    status.finish()
                    model.accessPresented=false
                }.buttonStyle(SetupButton(primary:!status.waiting)).keyboardShortcut(.cancelAction).disabled(unavailable)
                if status.waiting {
                    Button(status.restarting ? "Restarting…":"Quit & Reopen"){status.requestReopen(model)}
                        .buttonStyle(SetupButton(primary:true))
                        .disabled(model.running || model.enriching || unavailable)
                }
            }.padding(.top,7)
        }.padding(.horizontal,24).padding(.vertical,21).frame(width:618)
            .background {
                ZStack {
                    LinearGradient(colors:[Color(rgb:0x421364),Color(rgb:0x160843),Color(rgb:0x100633)],startPoint:.topLeading,endPoint:.bottomTrailing)
                    RadialGradient(colors:[Color(rgb:0xDC309B).opacity(0.43),.clear],center:UnitPoint(x:0.08,y:0.1),startRadius:4,endRadius:280)
                    RadialGradient(colors:[Color(rgb:0x494BE7).opacity(0.27),.clear],center:.bottomTrailing,startRadius:0,endRadius:290)
                }
            }
            .preferredColorScheme(.dark)
            .interactiveDismissDisabled(unavailable)
            .onAppear{status.check()}
            .onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)){_ in status.check()}
    }
}

private struct SetupButton:ButtonStyle {
    var primary=false
    @Environment(\.isEnabled) var enabled
    func makeBody(configuration:Configuration)->some View{
        let shape=RoundedRectangle(cornerRadius:11,style:.continuous)
        configuration.label.font(.system(size:13,weight:.semibold)).lineLimit(1)
            .foregroundStyle(primary ? Color(rgb:0x311357):Color.white)
            .padding(.horizontal,14).frame(height:34)
            .background(primary ? .white:.white.opacity(0.125),in:shape)
            .overlay(shape.strokeBorder(.white.opacity(0.21)))
            .opacity(!enabled ? 0.5:configuration.isPressed ? 0.72:1)
    }
}
