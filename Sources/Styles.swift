import SwiftUI
import AppKit

extension Color {
    init(rgb:Int) { self.init(.sRGB,red:Double((rgb>>16)&255)/255,green:Double((rgb>>8)&255)/255,blue:Double(rgb&255)/255,opacity:1) }
}
private func tone(_ dark:Int,_ light:Int,alpha:CGFloat=1)->Color {
    Color(nsColor:NSColor(name:nil){appearance in
        let isDark=appearance.bestMatch(from:[.darkAqua,.aqua]) == .darkAqua
        let n=isDark ? dark:light
        return NSColor(srgbRed:CGFloat((n>>16)&255)/255,green:CGFloat((n>>8)&255)/255,blue:CGFloat(n&255)/255,alpha:isDark ? alpha:1)
    })
}
let ink=Color(rgb:0x201E42),mint=tone(0x65E5BD,0x006A58),sea=mint
let accent=tone(0x83C2FF,0xB71592),salmon=tone(0xFF8496,0xA32246),amber=tone(0xFFB46B,0x934900),lilac=tone(0xB6A3FF,0x633AAA)
let muted=tone(0xFFFFFF,0x615D68,alpha:0.78),bg=Color(rgb:0x111123),card=Color.white.opacity(0.077)
let berry=Color(rgb:0xB71592),paper=Color(rgb:0xFCFBFD),graphite=Color(rgb:0x18161F)
let lavender=LinearGradient(colors:[Color(rgb:0xD8CEF5),Color(rgb:0xE8D2F7)],startPoint:.leading,endPoint:.trailing)
let palette:[Color]=[accent,sea,amber,lilac,Color(rgb:0xCF94FF),salmon,Color(rgb:0x62DBF7),Color(rgb:0xFFD987)]
let violet=Color(rgb:0x7953E8)

struct TintGlyph:View {
    let icon:String
    let color:Color
    var edge:CGFloat=34
    var body:some View {
        Image(systemName:icon).font(.system(size:edge*0.49,weight:.semibold)).symbolRenderingMode(.hierarchical)
            .foregroundStyle(color).frame(width:edge,height:edge)
            .background(LinearGradient(colors:[color.opacity(0.28),color.opacity(0.08)],startPoint:.topLeading,endPoint:.bottomTrailing),in:RoundedRectangle(cornerRadius:edge*0.30))
            .overlay(RoundedRectangle(cornerRadius:edge*0.30).stroke(color.opacity(0.26),lineWidth:0.7))
    }
}
struct Press:ButtonStyle {
    var hover:Bool=false
    @Environment(\.accessibilityReduceMotion) private var reduced
    func makeBody(configuration:Configuration)->some View {
        configuration.label.opacity(configuration.isPressed ? 0.8:1)
            .scaleEffect(configuration.isPressed && !reduced ? 0.975:1)
            .animation(reduced ? nil:.easeOut(duration:0.13),value:configuration.isPressed)
    }
}
