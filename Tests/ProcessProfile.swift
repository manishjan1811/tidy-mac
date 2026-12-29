import Foundation
@main struct ProcessProfile {
    static func main() {
        let folder=WorkspaceFolder(name:"tidy-profile",inode:80,birth:1)
        var fields=Data()
        for id in 71000..<71200 {
            let header="p\(id)\0R1\0crender\0\nftxt\0n/Applications/Editor\0\n"
            fields.append(contentsOf:header.utf8)
            for fd in 0..<200 {
                let file=fd==12 ? "/tmp/tidy-profile/frame.mov":"/unrelated/data/\(fd)"
                fields.append(contentsOf:"f\(fd)\0au\0n\(file)\0\n".utf8)
            }
        }
        for _ in 0..<3 {
            let start=tidy_sample(0)
            let result=LiveSample.decode(fields,[folder])
            let end=tidy_sample(0)
            precondition(result.valid && result.hits[folder.id]?.count==200)
            print(String(format:"%.3f,%.3f,%.3f",end.cpuMS-start.cpuMS,end.energyMJ-start.energyMJ,end.peakMiB))
        }
    }
}
