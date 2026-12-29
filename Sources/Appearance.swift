import SwiftUI

struct AppearanceSettings:View {
    @ObservedObject var m:StateModel
    @AppStorage("motionAllowed") private var motion=true
    @AppStorage("motionBalance70") private var balance="Automatic"
    @AppStorage("ambientLight") private var ambience=true
    private func sample(_ classic:Bool)->some View {
        let active=m.classic==classic
        return Button{m.classic=classic}label:{
            VStack(alignment:.leading,spacing:11) {
                HStack(spacing:6){
                    VStack(spacing:8){
                        ForEach(0..<6,id:\.self){i in
                            HStack(spacing:4){
                                Circle().fill(i==1 ? .white:Color.white.opacity(0.55)).frame(width:7,height:7)
                                if classic {Capsule().fill(.white.opacity(0.5)).frame(width:30,height:4)}
                            }
                        }
                    }.frame(width:classic ? 45:13)
                    VStack(spacing:7){
                        HStack{
                            Capsule().fill(classic ? .white:graphite).frame(width:50,height:6)
                            Spacer()
                            Capsule().fill(classic ? .white.opacity(0.4):berry.opacity(0.5)).frame(width:24,height:6)
                        }
                        HStack(spacing:6){
                            if !classic {RoundedRectangle(cornerRadius:4).fill(lavender).frame(width:42)}
                            VStack(spacing:5){
                                ForEach(0..<4,id:\.self){_ in
                                    RoundedRectangle(cornerRadius:4).fill(classic ? Color.white.opacity(0.2):Color(rgb:0xEAE7EE))
                                }
                            }
                        }
                    }.padding(9).background(classic ? Color.clear:paper,in:RoundedRectangle(cornerRadius:8))
                }.padding(7).frame(height:120)
                    .background(LinearGradient(colors:[Color(rgb:0x73297C),Color(rgb:0x24134D)],startPoint:.topLeading,endPoint:.bottomTrailing),in:RoundedRectangle(cornerRadius:12))
                Label(classic ? "Classic (6.0)":"Light review (6.1)",systemImage:active ? "checkmark.circle.fill":"circle")
                    .font(.system(size:14,weight:.semibold)).foregroundStyle(active ? Color.accentColor:Color.primary)
                Text(classic ? "Wide sidebar and dark reports":"Compact rail and split panes").font(.callout).foregroundStyle(.secondary)
            }.padding(11).background(.primary.opacity(0.04),in:RoundedRectangle(cornerRadius:15))
                .overlay(RoundedRectangle(cornerRadius:15).stroke(active ? Color.accentColor:Color.clear,lineWidth:2))
        }.buttonStyle(.plain).accessibilityAddTraits(active ? .isSelected:[])
    }
    var body:some View {
        VStack(alignment:.leading,spacing:18){
            Label("Appearance",systemImage:"paintpalette.fill").font(.title2.bold())
            HStack(spacing:16){sample(true);sample(false)}
            Text("Changes apply immediately to all review tools. Your scans, selected items and protection rules stay in place.").foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            Divider()
            Picker("Pointer motion",selection:$balance){
                ForEach(["Automatic","Economy","Smooth"],id:\.self){Text($0)}
            }.pickerStyle(.segmented).disabled(!motion)
            Text(balance=="Automatic" ? "Up to 120 Hz on power and 60 Hz on battery. Background effects settle when idle.":balance=="Economy" ? "Up to 60 Hz with a shorter glow and fewer particles.":"Up to 120 Hz where supported, including on battery. Low Power Mode still pauses decorative motion.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            Toggle("Animate artwork and follow the pointer",isOn:$motion)
            Toggle("Animate background lighting, snow and button glow",isOn:$ambience).disabled(!motion)
        }.padding(24).frame(width:560).fixedSize(horizontal:false,vertical:true)
    }
}

struct ClassicActions:View {
    @ObservedObject var m:StateModel
    var body:some View {
        HStack(spacing:12){
            if m.req.page.hasRows || m.req.page == .copies || [.review,.guarded].contains(m.req.page) {
                TextField("Search…",text:Manager(m:m).search).textFieldStyle(.roundedBorder).frame(maxWidth:235)
                Manager(m:m).sortMenu
            }
            Spacer()
            if m.checked.isEmpty {Text("Select with checkboxes or ⌘ click").foregroundStyle(muted).font(.callout)}
            else {
                Text("\(m.checked.count) · "+size(m.checkedBytes)).lineLimit(1)
                Button("Clear"){m.checked=[];m.onlyChecked=false}
                Button("Review selection…"){m.presentSelection()}.disabled(m.running)
            }
            SettingsLink{Image(systemName:"gearshape")}.help("Appearance").accessibilityLabel("Appearance settings")
        }.padding(.horizontal,28).frame(height:42)
    }
}
