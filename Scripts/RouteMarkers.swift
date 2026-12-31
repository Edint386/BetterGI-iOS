import CoreGraphics
// Converts the three upstream AutoSkip recognition references into scaled monochrome matching data.
import Foundation
import ImageIO

let args = CommandLine.arguments
guard args.count == 3 else {
    print("用法 route-markers <上游 AutoSkip/Assets/1920x1080 文件夹> <输出.json>")
    exit(2)
}
struct Icon: Encodable {
    let width: Int
    let pixels: [UInt8]
}
var features = [String: [Icon]]()
for name in ["selected", "unselected", "skip"] {
    let file = URL(fileURLWithPath: args[1]).appendingPathComponent("hangout_" + name + ".png")
    guard let src = CGImageSourceCreateWithURL(file as CFURL, nil),
        let image = CGImageSourceCreateImageAtIndex(src, 0, nil)
    else { throw CocoaError(.fileReadCorruptFile) }
    for width in (name == "skip" ? [9, 12, 15] : [13, 16, 19, 22]) {
        let height = Int(round(Double(image.height) * Double(width) / Double(image.width)))
        var pixels = [UInt8](repeating: 0, count: width * height)
        try pixels.withUnsafeMutableBytes { ptr in
            guard
                let g = CGContext(
                    data: ptr.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                    space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
            else { throw CocoaError(.fileReadUnknown) }
            g.interpolationQuality = .high
            g.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        features[name, default: []].append(Icon(width: width, pixels: pixels))
    }
}
let encoder = JSONEncoder()
encoder.outputFormatting = .sortedKeys
var json = try encoder.encode(features)
json.append(10)
try json.write(to: URL(fileURLWithPath: args[2]), options: .withoutOverwriting)
