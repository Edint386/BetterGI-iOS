// 从 mobile/ 执行 swift Scripts/Icon.swift，绘制原创图标。
import AppKit
import ImageIO
import UniformTypeIdentifiers

let space = CGColorSpaceCreateDeviceRGB()
let g = CGContext(data: nil, width: 1024, height: 1024, bitsPerComponent: 8, bytesPerRow: 4096,
                  space: space, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> CGColor {
    CGColor(red: r, green: g, blue: b, alpha: 1)
}
let bg = CGGradient(colorsSpace: space, colors: [rgb(0.03, 0.56, 0.49), rgb(0.008, 0.20, 0.21)] as CFArray, locations: [0, 1])!
g.drawLinearGradient(bg, start: CGPoint(x: 120, y: 980), end: CGPoint(x: 800, y: 0), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
g.translateBy(x: 512, y: 512)
g.setLineCap(.round)
g.setStrokeColor(rgb(0.80, 1.0, 0.92))
g.setLineWidth(53)
for _ in 0..<4 {
    g.move(to: CGPoint(x: 173, y: 332))
    g.addLine(to: CGPoint(x: 224, y: 332))
    g.addCurve(to: CGPoint(x: 332, y: 224), control1: CGPoint(x: 296, y: 332), control2: CGPoint(x: 332, y: 296))
    g.addLine(to: CGPoint(x: 332, y: 173))
    g.strokePath()
    g.rotate(by: .pi / 2)
}
g.setFillColor(rgb(0.99, 1, 0.93))
g.move(to: CGPoint(x: 0, y: 275))
for _ in 0..<4 {
    g.addCurve(to: CGPoint(x: 275, y: 0), control1: CGPoint(x: 70, y: 88), control2: CGPoint(x: 88, y: 70))
    g.rotate(by: -.pi / 2)
}
g.closePath()
g.addEllipse(in: CGRect(x: -63, y: -63, width: 126, height: 126))
g.drawPath(using: .eoFill)
let output = URL(fileURLWithPath: "App/Assets.xcassets/AppIcon.appiconset/Icon.png")
let dest = CGImageDestinationCreateWithURL(output as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dest, g.makeImage()!, nil)
precondition(CGImageDestinationFinalize(dest))
