// 从本机用户提供的内屏截图提取“点击后继续”字形，不写入整图、通知、台词或 UID。
import Foundation
@_spi(Replay) import TouchCore
guard CommandLine.arguments.count == 3 else { exit(2) }
let input = URL(fileURLWithPath: CommandLine.arguments[1])
let image = try Detector.decode(Data(contentsOf: input))
guard image.width == 2853 && image.height == 2007 else { throw TouchError.invalidGeometry }
let area = try Detector.measure(image, x: 284, y: 358, radius: 23)
let values = Array(area[(17 * 46)..<(29 * 46)])
let parameters: [String: Any] = [
    "prompt": values, "width": 46, "centerY": 358, "minScore": 0.74,
    "darkMax": 12, "minBlack": 0.5, "maxBlack": 0.98999, "continuePoint": [0.50, 0.895]
]
try JSONSerialization.data(withJSONObject: parameters, options: .sortedKeys)
    .write(to: URL(fileURLWithPath: CommandLine.arguments[2]), options: .atomic)
