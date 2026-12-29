import SwiftUI
import AppKit

extension Color {
    init(rgb:Int) { self.init(.sRGB,red:Double((rgb>>16)&255)/255,green:Double((rgb>>8)&255)/255,blue:Double(rgb&255)/255,opacity:1) }
}
let ink=Color(rgb:0x201E42),mint=Color(rgb:0x65E5BD),sea=mint
let accent=Color(rgb:0x83C2FF),salmon=Color(rgb:0xFF8496),amber=Color(rgb:0xFFB46B),lilac=Color(rgb:0xB6A3FF)
let muted=Color.white.opacity(0.78), bg=Color(rgb:0x111123),card=Color.white.opacity(0.077)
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
