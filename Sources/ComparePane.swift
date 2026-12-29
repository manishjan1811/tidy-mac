import SwiftUI

extension StateModel {
    func visibleGroups(_ s:Storage)->[Copies] {
        guard let check=duplicateCheck else{return []}
        if duplicateSearch.isEmpty && duplicateShow=="All" && duplicateSort=="Size" && !req.reverse {
            // The scanner has already emitted groups in descending length order.
            return check.results
        }
        let matches=check.results.filter{group in
            group.ids.contains{i in
                if !duplicateSearch.isEmpty && !s.path(i).localizedCaseInsensitiveContains(duplicateSearch){return false}
                let ext=(s.name(i) as NSString).pathExtension.lowercased()
                switch duplicateShow{
                case "Selected":return checked.contains(i)
                case "Photos":return photoTypes.contains(ext)
                case "Videos":return videoTypes.contains(ext)
                case "Archives":return s.nodes[i].kind==14
                default:return true
                }
            }
        }
        let sorted=matches.sorted{a,b in
            switch duplicateSort {
            case "Name":return s.name(a.id).localizedStandardCompare(s.name(b.id)) == .orderedAscending
            case "Copies":return a.ids.count>b.ids.count
            case "Date":return s.nodes[a.id].modified>s.nodes[b.id].modified
            default:return a.length>b.length
            }
        }
        return req.reverse ? Array(sorted.reversed()):sorted
    }
    func groupShown(_ groups:[Copies])->Copies? {
        groups.prefix(duplicateLimit).first{$0.id==duplicateFocus} ?? groups.first
    }
    func selectCopies(_ group:Copies,_ rule:String,_ s:Storage){
        checked.subtract(group.ids)
        guard rule != "Deselect group" else{return}
        let extras=group.ids.filter{protectedCopy[$0] != $0 && blocked(s,$0)==nil}
        if rule=="Suggested extras" {checkItems(extras.filter{advice(s,$0,block:nil) == .candidate})}
        else if let id=rule=="Oldest extra" ? extras.first:extras.last {checkItems([id])}
    }
}

struct ComparePane:View {
    @ObservedObject var m:StateModel
    let s:Storage
    func thumb(_ i:Int,edge:CGFloat)->some View {
        Group{
            if let url=s.previewable(i),photoTypes.contains(url.pathExtension.lowercased()) || videoTypes.contains(url.pathExtension.lowercased()){
                FileThumb(url:url,edge:edge).id(url)
            }else{Image(systemName:"doc.on.doc.fill").font(.title2).foregroundStyle(berry)}
        }.frame(width:edge,height:edge)
    }
    func comparison(_ group:Copies)->some View {
        VStack(alignment:.leading,spacing:10){
            HStack{
                Label("\(group.ids.count) copies · "+size(group.length)+" each",systemImage:"checkmark.seal.fill").foregroundStyle(mint).font(.headline)
                Spacer()
                Menu("Select…"){
                    ForEach(["Suggested extras","Oldest extra","Newest extra","Deselect group"],id:\.self){rule in
                        Button(rule){m.selectCopies(group,rule,s)}
                    }
                }.fixedSize()
            }
            let images=group.ids.filter{photoTypes.contains((s.name($0) as NSString).pathExtension.lowercased())}
            if !images.isEmpty {
                let active=images.first{$0==m.focusRow} ?? images[0]
                HStack(spacing:12){
                    ScrollView {
                        LazyVStack(spacing:7){
                            ForEach(images,id:\.self){i in
                                Button{m.pickRow(i)}label:{
                                    thumb(i,edge:52).padding(3).overlay(RoundedRectangle(cornerRadius:8).stroke(i==active ? berry:Color.clear,lineWidth:1.5))
                                }.buttonStyle(.plain).help(s.path(i)).accessibilityLabel(s.name(i))
                            }
                        }.padding(2)
                    }.frame(width:64)
                    if let url=s.previewable(active){FileThumb(url:url,edge:210).id(url).frame(maxWidth:.infinity)}
                }.frame(height:216)
            }
            Text("Byte match at comparison. One reference stays locked. Check file paths and linked media before moving copies.").font(.callout).foregroundStyle(muted)
            LazyVStack(alignment:.leading,spacing:3){
                ForEach(group.ids,id:\.self){id in
                    if id != group.id {Divider()}
                    CopyRow(m:m,s:s,id:id,length:group.length)
                }
            }
        }
    }
    var body:some View {
        let groups=m.visibleGroups(s)
        let current=m.groupShown(groups)
        VStack(alignment:.leading,spacing:12){
            HStack{
                Picker("Show",selection:$m.duplicateShow){
                    ForEach(["All","Selected","Photos","Videos","Archives"],id:\.self){Text($0)}
                }.frame(width:153)
                Spacer()
                Text(groups.count==1 ? "1 matching group":"\(countText(groups.count)) matching groups").foregroundStyle(muted)
            }
            if let current {
                ScrollView{
                    LazyVStack(spacing:4){
                        ForEach(groups.prefix(m.duplicateLimit)){g in
                            Button{m.dismissPreview();m.duplicateFocus=g.id;m.focusRow=g.id;m.listWindow=NSApp.keyWindow}label:{
                                HStack(spacing:10){
                                    thumb(g.id,edge:36)
                                    Text(s.name(g.id)).lineLimit(1).truncationMode(.middle)
                                    Spacer()
                                    Text("\(g.ids.filter{m.checked.contains($0)}.count)/\(g.ids.count)").monospacedDigit()
                                    Text(size(g.length*Int64(g.ids.count))).monospacedDigit().fontWeight(.medium)
                                }.padding(9).background(m.classic ? Color.white.opacity(current.id==g.id ? 0.2:0.06):(current.id==g.id ? Color(rgb:0xE6E2ED):paper),in:RoundedRectangle(cornerRadius:10))
                            }.buttonStyle(.plain).accessibilityAddTraits(current.id==g.id ? .isSelected:[])
                        }
                        if groups.count>m.duplicateLimit {Button("Show more groups"){m.duplicateLimit+=25}}
                    }
                }.frame(height:groups.count>1 ? 126:58)
                comparison(current).id(current.id)
            }else{Text("No matching groups. Change Show or clear the search.").foregroundStyle(muted)}
        }.onChange(of:current?.id){_,group in
            m.dismissPreview()
            if let focus=m.focusRow,current?.ids.contains(focus) != true {m.focusRow=group}
        }
    }
}
