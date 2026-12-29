import Foundation
import ImageIO
import CoreGraphics
import Compression

// Offline only. Store premultiplied sRGB rows in the exact GPU upload format.
// The previous-row XOR is reversible, including alpha. Never resize at runtime.
let fm=FileManager.default
let root=URL(fileURLWithPath:CommandLine.arguments[1])
let arm=[String](CommandLine.arguments.dropFirst(2))
let files=try fm.contentsOfDirectory(atPath:root.path).filter{$0.hasSuffix(".webp")}.sorted()
var total=0
for file in files {
    let stem=String(file.dropLast(5)),module=String(stem.split(separator:"-")[0])
    if ["tools","activity"].contains(module) || (!arm.isEmpty && !arm.contains(module)){continue}
    try autoreleasepool {
        let size=module=="home" ? 832:704
        let stride=size*4,n=stride*size
        guard let provider=CGImageSourceCreateWithURL(root.appendingPathComponent(file) as CFURL,nil),
              let image=CGImageSourceCreateImageAtIndex(provider,0,nil),
              let cs=CGColorSpace(name:CGColorSpace.sRGB),
              let ctx=CGContext(data:nil,width:size,height:size,bitsPerComponent:8,bytesPerRow:stride,space:cs,
                                bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue),
              let pixels=ctx.data else {throw CocoaError(.fileReadCorruptFile)}
        ctx.interpolationQuality = .high
        ctx.setBlendMode(.copy)
        ctx.draw(image,in:CGRect(x:0,y:0,width:size,height:size))
        let words=pixels.assumingMemoryBound(to:UInt64.self)
        for j in Swift.stride(from:n/8-1,through:stride/8,by:-1){words[j] ^= words[j-stride/8]}
        var packed=Data(count:n+n/128+4096)
        let count=packed.withUnsafeMutableBytes{ out in
            compression_encode_buffer(out.baseAddress!.assumingMemoryBound(to:UInt8.self),out.count,
                pixels.assumingMemoryBound(to:UInt8.self),n,nil,COMPRESSION_LZ4_RAW)
        }
        guard count>0 else{throw CocoaError(.fileWriteUnknown)}
        packed.count=count
        var verified=Data(count:n)
        let read=verified.withUnsafeMutableBytes{out in
            packed.withUnsafeBytes{input in
                compression_decode_buffer(out.baseAddress!.assumingMemoryBound(to:UInt8.self),out.count,
                    input.baseAddress!.assumingMemoryBound(to:UInt8.self),input.count,nil,COMPRESSION_LZ4_RAW)
            }
        }
        guard read==n,verified.withUnsafeBytes({memcmp($0.baseAddress!,pixels,n)==0}) else{throw CocoaError(.fileReadCorruptFile)}
        try packed.write(to:root.appendingPathComponent(stem+".tfx"),options:.atomic)
        total+=count
    }
}
print("Prepared and verified \(total) bytes of predecoded motion data")
