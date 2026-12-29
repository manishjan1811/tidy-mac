import CoreImage
import Foundation

// Fixed offline colour grade. Use the same grade on every camera pose.
// No frame-time bloom pass or CIContext in the Mac app.
let context=CIContext(options:[.workingColorSpace:NSNull(),.cacheIntermediates:false])
let srgb=CGColorSpace(name:CGColorSpace.sRGB)!
let out=URL(fileURLWithPath:CommandLine.arguments[1])
for source in CommandLine.arguments.dropFirst(2) {
    try autoreleasepool {
        let url=URL(fileURLWithPath:source)
        guard var frame=CIImage(contentsOf:url) else{throw CocoaError(.fileReadCorruptFile)}
        let home=url.lastPathComponent.hasPrefix("home")
        let rect=frame.extent
        frame=frame.applyingFilter("CIColorControls",parameters:[
            kCIInputSaturationKey:home ? 1.42:1.26,
            kCIInputBrightnessKey:home ? 0.049:0.017,
            kCIInputContrastKey:home ? 1.105:1.06])
        if home {
            let halo=frame.applyingFilter("CIColorControls",parameters:[kCIInputSaturationKey:0.52,kCIInputContrastKey:5,kCIInputBrightnessKey:-1.94])
                .applyingFilter("CIColorClamp",parameters:["inputMinComponents":CIVector(x:0,y:0,z:0,w:0),"inputMaxComponents":CIVector(x:1,y:1,z:1,w:1)])
                .applyingFilter("CIMaskToAlpha")
                .applyingFilter("CIColorMatrix",parameters:[
                  "inputRVector":CIVector(x:0,y:0,z:0,w:0.59),
                  "inputGVector":CIVector(x:0,y:0,z:0,w:0.40),
                  "inputBVector":CIVector(x:0,y:0,z:0,w:0.75),
                  "inputAVector":CIVector(x:0,y:0,z:0,w:0.75)])
                .applyingGaussianBlur(sigma:rect.width*0.011)
            frame=halo.applyingFilter("CIAdditionCompositing",parameters:[kCIInputBackgroundImageKey:frame]).cropped(to:rect)
        }
        try context.writePNGRepresentation(of:frame,to:out.appendingPathComponent(url.lastPathComponent),format:.RGBA8,colorSpace:srgb)
    }
}
