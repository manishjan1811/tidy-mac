import Metal
import QuartzCore
import CoreGraphics
import Foundation
import Accelerate
import Compression

// Continuous coordinates within a cell of Blender's real camera viewpoints.
// At cell boundaries both neighbours agree on the shared edge.
struct PoseCell {
    let samples:[Viewpoint]
    let fraction:SIMD2<Float>
    init(_ point:CGPoint){
        let x=max(-4,min(4,point.x)),y=max(-3,min(3,point.y))
        let left=Int(floor(x)),bottom=Int(floor(y))
        let right=Int(ceil(x)),top=Int(ceil(y))
        fraction=SIMD2(Float(x-CGFloat(left)),Float(y-CGFloat(bottom)))
        samples=[Viewpoint(x:left,y:bottom),Viewpoint(x:right,y:bottom),
                 Viewpoint(x:left,y:top),Viewpoint(x:right,y:top)]
    }
}

// One tiny, on-demand GPU pass. Textures are premultiplied, so transparent
// rims keep their colour. The app never opens a display link or a Metal loop.
final class PoseBlend {
    static let shared=PoseBlend()
    private let device:MTLDevice
    private let queue:MTLCommandQueue
    private let pipeline:MTLRenderPipelineState
    private let slots=DispatchSemaphore(value:2)
    private init?(){
        guard let gpu=MTLCreateSystemDefaultDevice(),let commands=gpu.makeCommandQueue() else{return nil}
        device=gpu
        queue=commands
        let source="""
        #include <metal_stdlib>
        using namespace metal;
        struct Vertex {float4 p [[position]]; float2 uv;};
        vertex Vertex plane(uint i [[vertex_id]]) {
            float2 xy = float2(i == 1 ? 2.0 : 0.0, i == 2 ? 2.0 : 0.0);
            return {float4(xy * float2(2,-2) + float2(-1,1),0,1),xy};
        }
        fragment half4 shade(Vertex v [[stage_in]], constant float2& f [[buffer(0)]],
            texture2d<half> a [[texture(0)]], texture2d<half> b [[texture(1)]],
            texture2d<half> c [[texture(2)]], texture2d<half> d [[texture(3)]]) {
            constexpr sampler s(coord::normalized, address::clamp_to_edge, filter::linear);
            return mix(mix(a.sample(s,v.uv),b.sample(s,v.uv),half(f.x)),
                       mix(c.sample(s,v.uv),d.sample(s,v.uv),half(f.x)),half(f.y));
        }
        """
        guard let library=try? gpu.makeLibrary(source:source,options:nil) else{return nil}
        let desc=MTLRenderPipelineDescriptor()
        desc.vertexFunction=library.makeFunction(name:"plane")
        desc.fragmentFunction=library.makeFunction(name:"shade")
        desc.colorAttachments[0].pixelFormat = .bgra8Unorm
        guard let state=try? gpu.makeRenderPipelineState(descriptor:desc) else{return nil}
        pipeline=state
    }
    /// Expand prepared, premultiplied scanlines into the Metal buffer itself.
    /// A failed read falls back to the signed WebP source for the same angle.
    func prepared(_ pose:Viewpoint,hub:Hub,edge:Int)->MTLTexture? {
        let count=edge*edge*4
        guard let input=Atelier.dir?.appendingPathComponent(pose.filename(hub)+".tfx"),
              let data=try? Data(contentsOf:input,options:.mappedIfSafe),!data.isEmpty,
              data.count<=count+count/128+4096,
              let buffer=device.makeBuffer(length:count,options:.storageModeShared) else{return nil}
        let pixels=buffer.contents()
        let n=data.withUnsafeBytes{src in
            compression_decode_buffer(pixels.assumingMemoryBound(to:UInt8.self),count,
                src.baseAddress!.assumingMemoryBound(to:UInt8.self),src.count,nil,COMPRESSION_LZ4_RAW)
        }
        guard n==count else{return nil}
        tidy_restore_rgba(pixels,UInt32(edge))
        let descriptor=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rgba8Unorm,width:edge,height:edge,mipmapped:false)
        descriptor.storageMode = .shared
        descriptor.usage = .shaderRead
        if let texture=buffer.makeTexture(descriptor:descriptor,offset:0,bytesPerRow:edge*4) {return texture}
        guard let texture=device.makeTexture(descriptor:descriptor) else{return nil}
        texture.replace(region:MTLRegionMake2D(0,0,edge,edge),mipmapLevel:0,withBytes:pixels,bytesPerRow:edge*4)
        return texture
    }
    func upload(_ image:CGImage,edge:Int)->MTLTexture? {
        let descriptor=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rgba8Unorm,width:edge,height:edge,mipmapped:false)
        descriptor.storageMode = .shared
        descriptor.usage = .shaderRead
        guard let texture=device.makeTexture(descriptor:descriptor) else{return nil}
        // ImageIO decodes the angle assets as straight sRGB RGBA. Avoid a
        // colour-managed CGContext redraw when no resizing is needed.
        if image.width==edge,image.height==edge,image.bitsPerPixel==32,image.bitsPerComponent==8,
           image.bitmapInfo.rawValue==CGImageAlphaInfo.last.rawValue,
           image.colorSpace?.name==CGColorSpace.sRGB,
           let data=image.dataProvider?.data,let bytes=CFDataGetBytePtr(data),
           CFDataGetLength(data)>=edge*image.bytesPerRow {
            let n=vImagePixelCount(edge)
            var src=vImage_Buffer(data:UnsafeMutableRawPointer(mutating:bytes),height:n,width:n,rowBytes:image.bytesPerRow)
            var dst=vImage_Buffer()
            if vImageBuffer_Init(&dst,n,n,32,vImage_Flags(kvImageNoFlags))==kvImageNoError {
                defer{free(dst.data)}
                if vImagePremultiplyData_RGBA8888(&src,&dst,vImage_Flags(kvImageDoNotTile))==kvImageNoError {
                    texture.replace(region:MTLRegionMake2D(0,0,edge,edge),mipmapLevel:0,withBytes:dst.data,bytesPerRow:dst.rowBytes)
                    return texture
                }
            }
        }
        guard let cs=CGColorSpace(name:CGColorSpace.sRGB),
              let context=CGContext(data:nil,width:edge,height:edge,bitsPerComponent:8,bytesPerRow:edge*4,space:cs,
                  bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue|CGBitmapInfo.byteOrder32Big.rawValue),
              let data=context.data else{return nil}
        context.setBlendMode(.copy)
        context.draw(image,in:CGRect(x:0,y:0,width:edge,height:edge))
        texture.replace(region:MTLRegionMake2D(0,0,edge,edge),mipmapLevel:0,withBytes:data,bytesPerRow:edge*4)
        return texture
    }
    func makeLayer(edge:Int)->CAMetalLayer {
        let layer=CAMetalLayer()
        layer.device=device
        layer.pixelFormat = .bgra8Unorm
        layer.colorspace=CGColorSpace(name:CGColorSpace.sRGB)
        layer.isOpaque=false
        layer.drawableSize=CGSize(width:edge,height:edge)
        return layer
    }
    func draw(_ textures:[MTLTexture],fraction:SIMD2<Float>,in surface:CAMetalLayer)->Bool {
        guard slots.wait(timeout:.now()) == .success else{return false}
        var submitted=false
        defer{if !submitted {slots.signal()}}
        guard let target=surface.nextDrawable(),let command=queue.makeCommandBuffer() else{return false}
        let pass=MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture=target.texture
        pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = .store
        guard let encoder=command.makeRenderCommandEncoder(descriptor:pass) else{return false}
        encoder.setRenderPipelineState(pipeline)
        for (i,texture) in textures.enumerated(){encoder.setFragmentTexture(texture,index:i)}
        var xy=fraction
        encoder.setFragmentBytes(&xy,length:MemoryLayout.size(ofValue:xy),index:0)
        encoder.drawPrimitives(type:.triangle,vertexStart:0,vertexCount:3)
        encoder.endEncoding()
        command.addCompletedHandler{[slots] _ in slots.signal()}
        command.present(target)
        command.commit()
        submitted=true
        return true
    }
}
