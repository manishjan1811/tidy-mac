import SwiftUI

enum RailStyle {
    case bottom, compact, full
    init(width:CGFloat, height:CGFloat, large:Bool) {
        if width < 650 || height < 460 || large { self = .bottom }
        else if width < 980 || width <= height { self = .compact }
        else { self = .full }
    }
}

struct TabletRail: View {
    let style:RailStyle
    @Binding var page:Page
    var body: some View {
        if style == .bottom {
            HStack(spacing:0) { links }
                .padding(.vertical,5).background(.ultraThinMaterial)
        } else {
            VStack(alignment:.leading,spacing:12) {
                HStack(spacing:9) {
                    if let logo = UIImage(named:"TidyMark.png") {
                        Image(uiImage:logo).resizable().frame(width:38,height:38).clipShape(RoundedRectangle(cornerRadius:10))
                    }
                    if style == .full { Text("Tidy").font(.title.bold()) }
                }.frame(maxWidth:.infinity,alignment:style == .compact ? .center:.leading)
                    .padding(.leading,style == .compact ? 0:12).padding(.bottom,20)
                links
                Spacer(minLength:0)
                if style == .full {
                    Label("On device",systemImage:"lock.fill").font(.footnote).padding(.leading,14).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal,style == .compact ? 9:14).padding(.vertical,24)
            .frame(width:style == .compact ? 106:202)
            .background(.black.opacity(0.16))
            .overlay(alignment:.trailing) { Divider().opacity(0.5) }
        }
    }
    private var links: some View {
        ForEach(Page.allCases) { target in
            Button { page = target } label: {
                let active = page == target
                Group {
                    if style == .full {
                        Label(target.rawValue,systemImage:target.symbol)
                            .font(.headline).padding(15).frame(maxWidth:.infinity,alignment:.leading)
                    } else {
                        VStack(spacing:5) {
                            Image(systemName:target.symbol).font(.title3)
                            Text(target.rawValue).font(.caption.weight(.medium)).lineLimit(1).minimumScaleFactor(0.72)
                        }.dynamicTypeSize(...DynamicTypeSize.xLarge)
                            .padding(.vertical,style == .bottom ? 6:12).frame(maxWidth:.infinity)
                    }
                }
                .foregroundStyle(active ? page.tint : .white)
                .background(.white.opacity(active ? 0.13:0),in:RoundedRectangle(cornerRadius:17))
                .overlay(RoundedRectangle(cornerRadius:17).stroke(.white.opacity(active ? 0.18:0)))
                .contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityAddTraits(page == target ? .isSelected:[])
        }
    }
}
