import Foundation

/// The UI automation session has its own verification. An installed image or a saved record
/// never substitutes for a confirmed native session.
public enum RecoveryPlan: Equatable, Sendable {
    case verifyDirectly, unsupported, needImage, needPairing, restore

    public init(frameworksAvailable: Bool, supportsPairing: Bool, imageReady: Bool, hasRecord: Bool) {
        if frameworksAvailable { self = .verifyDirectly }
        else if !supportsPairing { self = .unsupported }
        else if !imageReady { self = .needImage }
        else if !hasRecord { self = .needPairing }
        else { self = .restore }
    }
}

/// Mirrors the return codes of Vendor/DeviceRecovery/src/lib.rs. No raw device errors, paths,
/// network responses, or pairing information are interpolated in user-facing error messages.
public enum RecoveryIssue: Int32, CaseIterable, Error, Sendable {
    case cancelled = 1, timeout, bonjour, pairing, keychain, record, route, handshake, rejected
    case tunnel, developer, image, refused, proxy, internet, disconnected, mount, internalError
    case unavailable, locked, frameworks, importFailed

    public var message: String {
        switch self {
        case .cancelled: "已结束本次操作。"
        case .timeout: "等待超时。请解锁手机，检查 Wi-Fi 和本地回环后重试。"
        case .bonjour: "无法在设置中显示助手。请连接 Wi-Fi，在「设置 → 隐私与安全性 → 本地网络」允许 BGI 手机版。"
        case .pairing: "配对没有完成。重新发起后，请在系统设置里输入本次显示的配对码。"
        case .keychain: "无法访问本机钥匙串。请解锁手机，回到助手重试。"
        case .record: "本机没有可用的配对记录。请先与这台 iPhone 配对。"
        case .route: "本机回环未接通。请连接 Wi-Fi，开启 LocalDevVPN，或确认 Shadowrocket 的包含路由已加入 10.7.0.1/32。"
        case .handshake: "回环地址有响应，但没有收到本机开发者服务的应答。请检查回环配置和开发者模式。"
        case .rejected: "本机未接受配对。请先重试连接，仍失败时重新配对。"
        case .tunnel: "已联系本机，但未连上开发者服务。请保持 Wi-Fi 和本地回环连接，再试一次。"
        case .developer: "开发者服务不可用。请确认开发者模式已开启、手机已解锁，必要时用 Xcode 重新准备。"
        case .image: "镜像缺失或校验失败。请重新导入匹配的 Xcode 开发者镜像文件夹。"
        case .refused: "Apple 不再接受这个镜像版本。请使用兼容的 Xcode 准备设备，或更新助手和镜像。"
        case .proxy: "Apple 验证服务的响应异常。请检查网络登录页和代理规则，保持本机回环后重试。"
        case .internet: "无法完成 Apple 在线验证。请确认手机可以上网，再试一次。"
        case .disconnected: "挂载时连接中断。请保持本机回环和联网状态，重新检查后再试。"
        case .mount: "iOS 未确认挂载成功。请先重新检查开发者服务，必要时用 Xcode 准备设备。"
        case .internalError: "暂时无法启动恢复组件，请重新打开助手。"
        case .unavailable: "手机配对需要 iOS 27 或更高版本的真机。当前可用 Xcode 准备设备。"
        case .locked: "请解锁 iPhone，回到助手前台后再操作。"
        case .frameworks: "开发者框架暂时无法载入。请重新打开助手检查，仍失败时用 Xcode 准备设备。"
        case .importFailed: "没有导入镜像。请选择 Xcode 的 Restore 文件夹，并确保这些文件已下载到本机。"
        }
    }
}

/// Ports must be in iOS's dynamic range and advertised by this device. Only the fixed
/// loopback address is used. Bonjour peers never supply the destination address.
public struct LocalPairingPorts: Sendable {
    public static let standard: UInt16 = 49152
    public private(set) var discovered = [UInt16]()
    public init() {}
    public mutating func add(_ port: Int, local: Bool) {
        guard local, let value = UInt16(exactly: port), value >= Self.standard,
              !discovered.contains(value) else { return }
        discovered.append(value)
    }
    public var preferred: UInt16 { discovered.first ?? Self.standard }
}

public struct DeveloperImage: Decodable, Sendable {
    public struct FileInfo: Decodable, Sendable {
        public let path: String
        public let size: Int
        public let sha384: String
    }
    public let build: String
    public let manifest: FileInfo
    public let components: [String: FileInfo]
    public var files: [FileInfo] { [manifest] + components.values.sorted { $0.path < $1.path } }
    public var directoryName: String { "BGI-DeveloperImage-\(build)" }

    /// Only this signed app resource provides paths. Never take a filename from an imported plist.
    public static func bundled() throws -> Self {
        guard let url = Bundle.module.url(forResource: "DeveloperImage", withExtension: "json") else {
            throw RecoveryIssue.image
        }
        let result = try JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
        guard !result.build.isEmpty, result.build.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }),
              result.manifest.path == "BuildManifest.plist", result.components.count == 4,
              Set(result.files.map(\.path)).count == 5, result.files.allSatisfy({
                  $0.size > 0 && $0.size < 64 * 1024 * 1024 && $0.sha384.count == 96 &&
                  $0.sha384.allSatisfy(\.isHexDigit) &&
                  $0.path.split(separator: "/", omittingEmptySubsequences: false).allSatisfy {
                      !$0.isEmpty && $0 != "." && $0 != ".."
                  }
              }) else { throw RecoveryIssue.image }
        return result
    }
}
