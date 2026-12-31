// Derive only small monochrome features from the owner's three or four reference frames.
// No screenshots, UID, screen overlays or background crops are written to disk.
import Foundation
import CoreGraphics
import ImageIO

let args = CommandLine.arguments
guard args.count == 5 || args.count == 7 else {
    print("用法 extract-interactions 凯瑟琳菜单.jpg IMG_9454.PNG IMG_9456.PNG 输出.json [IMG_9453.PNG 扩展输出.json]")
    exit(2)
}

struct Raster {
    static let width = 569, height = 400
    let pixels: [UInt8]

    init(_ file: String) throws {
        let url = URL(fileURLWithPath: file)
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: Self.width,
        ]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
              Int((Double(image.width) / Double(image.height) * Double(Self.height)).rounded()) == Self.width else {
            throw CocoaError(.fileReadCorruptFile)
        }
        var data = [UInt8](repeating: 0, count: Self.width * Self.height)
        try data.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(data: buffer.baseAddress, width: Self.width, height: Self.height,
                bitsPerComponent: 8, bytesPerRow: Self.width, space: CGColorSpaceCreateDeviceGray(),
                bitmapInfo: CGImageAlphaInfo.none.rawValue) else { throw CocoaError(.fileReadUnknown) }
            context.interpolationQuality = .high
            context.draw(image, in: CGRect(x: 0, y: 0, width: Self.width, height: Self.height))
        }
        pixels = data
    }

    func patch(_ x: Int, _ y: Int, _ width: Int, _ height: Int) -> [UInt8] {
        (0..<height).flatMap { line -> [UInt8] in
            let start = (y - height / 2 + line) * Self.width + x - width / 2
            return Array(pixels[start..<(start + width)])
        }
    }
}

let guild = try Raster(args[1]), loot = try Raster(args[2]), map = try Raster(args[3])
let features = [
    "marker": guild.patch(366, 182, 16, 16),
    "label": guild.patch(398, 182, 44, 12),
    "name": guild.patch(284, 322, 38, 12),
    "daily": guild.patch(366, 126, 17, 17),
    "goblet": loot.patch(341, 186, 15, 15),
    "gobletText": loot.patch(380, 186, 54, 12),
    "ore": loot.patch(341, 213, 15, 15),
    "oreText": loot.patch(380, 213, 54, 12),
    "statueIce": map.patch(406, 269, 60, 12),
]
let encoder = JSONEncoder()
encoder.outputFormatting = .sortedKeys
var data = try encoder.encode(features)
data.append(10)
try data.write(to: URL(fileURLWithPath: args[4]), options: .withoutOverwriting)

if args.count == 7 {
    let world = try Raster(args[5])
    let dailyFeatures = [
        "commission": guild.patch(426, 126, 100, 12),
        "pass": world.patch(429, 18, 20, 20),
        "bag": world.patch(515, 18, 20, 20),
        "chest": world.patch(247, 169, 14, 14),
        "oneMeter": world.patch(247, 181, 10, 8),
        "stick": world.patch(89, 323, 24, 24)
    ]
    var extra = try encoder.encode(dailyFeatures)
    extra.append(10)
    try extra.write(to: URL(fileURLWithPath: args[6]), options: .withoutOverwriting)
}
