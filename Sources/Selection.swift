import AppKit
import SwiftUI

struct ReviewPosition {
    let offset:Int, focus:Int?, expanded:Set<Int>, checkedOnly:Bool, filter:String
    let inspector:Bool, categories:Bool, copyID:Int?
    init(_ m:StateModel) {
        offset=m.offset;focus=m.focusRow;expanded=m.disclosure
        checkedOnly=m.onlyChecked;filter=m.managerSearch
        inspector=m.inspectorOpen;categories=m.categoriesOpen;copyID=m.duplicateFocus
    }
    func restore(_ m:StateModel) {
        m.offset=offset;m.focusRow=focus;m.disclosure=expanded
        m.onlyChecked=checkedOnly;m.managerSearch=filter
        m.inspectorOpen=inspector;m.categoriesOpen=categories;m.duplicateFocus=copyID
    }
}

extension StateModel {
    var managerVisible:Bool {!scanning && ToolCatalog.items.contains(req.page)}
    func clearReviewState(){
        checked=[];disclosure=[];trailCursor=[:];anchor=nil;focusRow=nil;trashRequest=nil
        batchOpen=false;batchIssues=[:];onlyChecked=false;duplicateFocus=nil
        duplicateSearch="";duplicateShow="All";managerSearch="";searchWork?.cancel()
    }
    func unprotect(_ path:String){
        guarded.removeAll{$0==path}
        saveLists()
    }
    func sortedPaths(_ paths:[String])->[String] {
        let results=paths.filter{managerSearch.isEmpty || $0.localizedCaseInsensitiveContains(managerSearch)}
        if savedSort=="Name" {return results.sorted{leaf($0).localizedStandardCompare(leaf($1)) == .orderedAscending}}
        if savedSort=="Path" {return results.sorted()}
        return Array(results.reversed())
    }
    func searchFiles(_ text:String){
        typed=text;searchWork?.cancel()
        let page=req
        let task=DispatchWorkItem{[weak self] in
            guard let self,self.req==page,self.typed==text,!self.scanning else{return}
            var query=page
            query.search=text.trimmingCharacters(in:.whitespacesAndNewlines)
            if query != page {self.navigate(query,remember:false)}
        }
        searchWork=task
        DispatchQueue.main.asyncAfter(deadline:.now()+0.24,execute:task)
    }
    func wasMoved(_ i:Int,_ s:Storage)->Bool {
        !moved.isEmpty && moved.contains{$0<=i && Int(s.nodes[$0].end)>i}
    }
    var checkedBytes:Int64 {
        guard let s=storage else{return 0}
        return checked.reduce(0){$0+s.nodes[$1].bytes}
    }
    func toggleItem(_ i:Int,range:Bool=false){
        guard let s=storage,s.nodes.indices.contains(i),!cacheBusy else{return}
        if range,let first=anchor {
            let ids=visibleSelectionRows
            if let a=ids.firstIndex(of:first),let b=ids.firstIndex(of:i) {
                checkItems(Array(ids[min(a,b)...max(a,b)]))
                return
            }
        }
        anchor=i
        if checked.contains(i){checked.remove(i)}
        else {checkItems([i])}
    }
    // The native index is preorder. A folder's subtree ends at its exclusive end.
    // Collapse overlaps before summing, reviewing, or handing URLs to Finder.
    func checkItems(_ ids:[Int]){
        guard let s=storage,!cacheBusy else{return}
        var next=Set<Int>(),end=0
        for id in checked.union(ids).sorted() where s.nodes.indices.contains(id) && id>=end {
            guard !wasMoved(id,s),!protectedPath(s.path(id)),protectedCopy[id] != id else{continue}
            next.insert(id);end=Int(s.nodes[id].end)
        }
        checked=next
    }
    var selectionRows:[Int] {
        guard onlyChecked else{return rows}
        guard !checked.isEmpty else{return []}
        // Stop once the last selected id is found instead of allocating
        // intermediate results for each displayed file.
        var filtered=[Int]()
        for id in rows where checked.contains(id) {
            filtered.append(id)
            if filtered.count==checked.count {break}
        }
        return filtered
    }
    var visibleSelectionRows:[Int] {
        guard let s=storage else{return []}
        if req.page == .copies || req.page == .dashboard || req.page == .map {return fileSequence}
        var result=[Int]()
        func append(_ i:Int){
            result.append(i)
            if !classic && disclosure.contains(i) {for child in s.children(i) {append(child)}}
        }
        for i in selectionRows.dropFirst(offset).prefix(pageSize){append(i)}
        return result
    }
    func presentSelection(){
        guard !checked.isEmpty,!running,let s=storage else{return}
        dismissPreview();batchOpen=true;batchIssues=[:]
        for i in checked {if let why=blocked(s,i){batchIssues[i]=why}}
        let snapshot=checked.subtracting(batchIssues.keys)
        checkingBatch=true
        DispatchQueue.global(qos:.utility).async {
            var problems=[Int:String]()
            for id in snapshot where s.nodes[id].dir {
                if s.cacheTarget(id)==nil && s.folderBlock(id) != nil {continue}
                if !s.verifyTree(id,cache:s.cacheTarget(id) != nil) {
                    problems[id]="Contents changed or include protected, hidden, linked, synced or unreadable items. Review this folder separately."
                }
            }
            let folders=snapshot.filter{s.nodes[$0].dir && problems[$0]==nil}
            let use=FolderUse.issues(folders.map(s.path))
            for id in folders {problems[id]=use[s.path(id)]}
            DispatchQueue.main.async{
                self.checkingBatch=false
                if self.storage===s && self.batchOpen {self.batchIssues.merge(problems){original,_ in original}}
            }
        }
    }
    // Run only from a confirmation button. Check all paths first and recheck
    // each immediately before its move. A failed move stops the batch.
    func moveConfirmed(_ ids:[Int],in s:Storage){
        guard !ids.isEmpty,storage===s,!running else{return}
        let ordered=ids.sorted()
        var end=0
        for i in ordered{
            guard s.nodes.indices.contains(i),i>=end else{message="Overlapping selection. Choose the parent or its contents.";return}
            end=Int(s.nodes[i].end)
            if let issue=blocked(s,i){batchOpen=false;message=issue;return}
        }
        dismissPreview();batchOpen=false;cacheBusy=true
        let refs=protectedCopy,versions=copyStamps
        var completed=0
        func finish(_ problem:String?) {
            cacheBusy=false
            if completed>0 {
                do {try TrashReceipt.save(receipts)}catch{autoError="The move succeeded but its receipt could not be saved."}
                saveLists()
            }
            let result="Moved \(completed) of \(ordered.count) to Trash."
            message=result+" "+(problem ?? "Use Put Back in Finder to restore items where available. Refresh to update totals. Trash was not emptied.")
        }
        func next(){
            if completed==ordered.count {finish(nil);return}
            let i=ordered[completed]
            DispatchQueue.global(qos:.userInitiated).async {
                let valid:Bool
                if s.nodes[i].dir {valid=s.verifyTree(i,cache:s.cacheTarget(i) != nil)}
                else if let ref=refs[i] {valid=(try? DuplicateCheck.equal(s,ref,i,ScanControl(),expected:versions))==true}
                else {valid=s.trashBlock(i)==nil}
                let use = valid && s.nodes[i].dir ? FolderUse.issues([s.path(i)])[s.path(i)]:nil
                DispatchQueue.main.async {
                    if let why=use {finish(why);return}
                    guard valid,self.storage===s,self.protectedCopy[i]==refs[i],self.blocked(s,i)==nil else{
                        finish(s.name(i)+" changed, is unavailable or contains protected data. Refresh and try again.");return
                    }
                    do {
                        let path=s.path(i)
                        var destination:NSURL?
                        try FileManager.default.trashItem(at:URL(fileURLWithPath:path),resultingItemURL:&destination)
                        self.receipts.insert(TrashReceipt(original:path,destination:destination?.path,bytes:s.nodes[i].bytes,time:Date()),at:0)
                        self.receipts=Array(self.receipts.prefix(200))
                        self.basket.removeAll{ $0==path || $0.hasPrefix(path+"/") }
                        self.moved.insert(i);self.checked.remove(i);completed+=1
                        next()
                    }catch{finish(error.localizedDescription)}
                }
            }
        }
        next()
    }
}

extension Storage {
    func children(_ i:Int,limit:Int=80)->[Int]{
        var ids=[Int](),j=i+1
        while j<Int(nodes[i].end),ids.count<limit {ids.append(j);j=Int(nodes[j].end)}
        return ids
    }
}
