import CoreGraphics
import CoreText
import Foundation
import ImageIO
import TouchCore
import UniformTypeIdentifiers

/// Draw fresh labels at different sizes. No player images are used. Exercises
/// manual HUD calibration, full JPEG decoding and the real two-frame policy.
func makeRow(_ name: String, width: Int, height: Int, icon: Bool) -> CGImage {
    let c = CGContext(data:nil,width:width,height:height,bitsPerComponent:8,bytesPerRow:0,
                      space: CGColorSpaceCreateDeviceRGB(),bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    let w = CGFloat(width), h = CGFloat(height)
    c.setFillColor(red:0.18,green:0.26,blue:0.33,alpha:1)
    c.fill(CGRect(x:0,y:0,width:w,height:h))
    c.setFillColor(gray:0.98,alpha:1)
    c.fillEllipse(in:CGRect(x:w*0.067-h*0.018,y:h*0.90,width:h*0.036,height:h*0.04))
    c.setFillColor(gray:0.1,alpha:1)
    c.fill(CGRect(x:w*0.067-h*0.004,y:h*0.90,width:h*0.008,height:h*0.04))
    let box = CGRect(x:w*0.575,y:h*0.466,width:w*0.21,height:h*0.068)
    c.addPath(CGPath(roundedRect:box,cornerWidth:h*0.030,cornerHeight:h*0.030,transform:nil))
    c.fillPath()
    c.setFillColor(gray:0.98,alpha:1)
    if icon { c.fillEllipse(in:CGRect(x:w*0.602-h*0.013,y:h*0.487,width:h*0.026,height:h*0.026)) }
    let font = CTFontCreateWithName("PingFangSC-Medium" as CFString, h*0.032, nil)
    let line = CTLineCreateWithAttributedString(NSAttributedString(string:name, attributes:[
        NSAttributedString.Key(kCTFontAttributeName as String):font,
        NSAttributedString.Key(kCTForegroundColorAttributeName as String):CGColor(gray:1,alpha:1)
    ]))
    let bounds=CTLineGetBoundsWithOptions(line,.useGlyphPathBounds)
    c.textPosition = CGPoint(x: w*(icon ? 0.632 : 0.606)-bounds.minX,y:h*0.50-bounds.midY)
    CTLineDraw(line,c)
    return c.makeImage()!
}

func jpeg(_ image: CGImage, quality: Double) -> Data {
    let buffer=NSMutableData()
    let dest=CGImageDestinationCreateWithData(buffer, UTType.jpeg.identifier as CFString,1,nil)!
    CGImageDestinationAddImage(dest,image,[kCGImageDestinationLossyCompressionQuality:quality] as CFDictionary)
    precondition(CGImageDestinationFinalize(dest))
    return buffer as Data
}

let cases: [(String,Bool,ActionKind?)] = [
    ("普通的宝箱",false,.chest), ("精致的宝箱",false,.chest), ("珍贵的宝箱",false,.chest),
    ("华丽的宝箱",false,.chest), ("奇馈宝箱",false,.chest), ("薄荷",true,.pickup),
    ("调查",false,.investigate),("精致的宝籍",false,nil),("精致宝簯",false,nil),("精致的宝相",false,nil),
    ("调查机关",false,nil),("领取",false,nil),("购买薄荷",false,nil),("开启宝箱",false,nil),
]
var wanted=0, hits=0, controls=0, wrong=0
for (w,h) in [(2034,1398),(2853,2007),(2622,1206)] {
    let size = CGSize(width:w,height:h)
    let space = try TouchSpace(pixels:size,points:size,revision:1)
    var settings=Settings()
    settings.region = .chinaCloud
    settings.dialogueEnabled = false
    settings.basics.chests = true
    settings.basics.investigate = true
    let marker=makeRow("",width:w,height:h,icon:false)
    settings.saveAnchor(try Anchor(role:.world,center:CGPoint(x:0.067,y:0.08),image:marker))
    let active=settings.active(armed:true,screen:size)
    for (text,icon,kind) in cases {
        let pic=makeRow(text,width:w,height:h,icon:icon)
        for quality in [0.5,0.85] {
            try autoreleasepool {
                let d=jpeg(pic, quality:quality)
                let result=try Detector.analyzeScreen(d,settings:active).analysis
                var p=SessionPolicy(settings:active,armed:true)
                var click: Suggestion?
                for time in [1.0,1.4] {
                    let frame=FrameStamp(target:active.region.rawValue,space:space,generation:1,capturedAt:time)
                    if case .tap(let a)=p.consider(result,stamp:frame,now:time+0.05) {
                        if time < 1.4 || click != nil { wrong += 1 }
                        click=a
                    }
                }
                let correct = click?.kind == kind && (click == nil || (abs(click!.point.y - 0.50) < 0.022 &&
                    (0.59...0.76).contains(click!.point.x) && click!.label.replacingOccurrences(of:"的",with:"") == text.replacingOccurrences(of:"的",with:"")))
                if kind != nil { wanted += 1; if correct { hits += 1 } } else { controls += 1 }
                if !correct {
                    if click != nil { wrong += 1 }
                    print(click == nil ? "MISS" : "WRONG",w,quality,text,result.observation.items.map { "\($0.text)(\(Int($0.confidence*100)))" })
                    fflush(stdout)
                }
            }
        }
    }
}
print("RESULT rows \(hits)/\(wanted), controls \(controls), wrong \(wrong)")
if wrong > 0 || hits != wanted { exit(1) }
