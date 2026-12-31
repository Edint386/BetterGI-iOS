import Foundation
import Security
import TouchCore

/// Only the app can use this item on this unlocked device. Never sync or export it.
enum LocalPairingRecord {
    private static var query: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: (Bundle.main.bundleIdentifier ?? "com.edint.BetterGITouch") + ".recovery",
            kSecAttrAccount as String: "local-host-v1",
            kSecAttrSynchronizable as String: false
        ]
    }

    static func exists() throws -> Bool {
        let status = SecItemCopyMatching(query as CFDictionary, nil)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw RecoveryIssue.keychain }
        return status == errSecSuccess
    }

    static func read() throws -> Data {
        var request = query
        request[kSecReturnData as String] = true
        var value: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &value)
        if status == errSecItemNotFound { return Data() }
        guard status == errSecSuccess, let bytes = value as? Data else { throw RecoveryIssue.keychain }
        return bytes
    }

    static func save(_ data: Data) -> Bool {
        guard (17...32768).contains(data.count) else { return false }
        let fields: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        ]
        let result = SecItemAdd(query.merging(fields) { _, new in new } as CFDictionary, nil)
        if result == errSecDuplicateItem {
            return SecItemUpdate(query as CFDictionary, fields as CFDictionary) == errSecSuccess
        }
        return result == errSecSuccess
    }

    static func forget() throws {
        let result = SecItemDelete(query as CFDictionary)
        guard result == errSecSuccess || result == errSecItemNotFound else { throw RecoveryIssue.keychain }
    }
}

/// Directory provisioned once from Xcode or selected in Files. Only the five pinned files are read.
enum RecoveryStorage {
    static func directory(_ spec: DeveloperImage) -> URL {
        URL.libraryDirectory.appendingPathComponent(spec.directoryName, isDirectory: true)
    }

    private static func protect(_ root: URL, image: DeveloperImage) throws {
        var url = root
        var flags = URLResourceValues()
        flags.isExcludedFromBackup = true
        try url.setResourceValues(flags)
        for file in image.files {
            let target = root.appendingPathComponent(file.path)
            try FileManager.default.setAttributes([.protectionKey: FileProtectionType.complete], ofItemAtPath: target.path)
        }
    }

    static func inspect() throws -> String? {
        let image = try DeveloperImage.bundled()
        let root = directory(image)
        guard FileManager.default.fileExists(atPath: root.path) else { return nil }
        guard bgi_recovery_image_valid(root.path) else { throw RecoveryIssue.image }
        try protect(root, image: image)
        return image.build
    }

    /// Verify the temporary copy first. Import failure never removes the last usable cache.
    static func importFolder(_ source: URL) throws -> String {
        let access = source.startAccessingSecurityScopedResource()
        defer { if access { source.stopAccessingSecurityScopedResource() } }
        let image = try DeveloperImage.bundled()
        let target = directory(image)
        let stage = URL.libraryDirectory.appendingPathComponent(".bgi-image-" + UUID().uuidString, isDirectory: true)
        let files = FileManager.default
        try files.createDirectory(at: stage, withIntermediateDirectories: false)
        defer { try? files.removeItem(at: stage) }
        let sourceRoot = source.resolvingSymlinksInPath().standardizedFileURL.path + "/"
        for entry in image.files {
            let origin = source.appendingPathComponent(entry.path)
            let info = try origin.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey, .isSymbolicLinkKey])
            guard info.isRegularFile == true, info.isSymbolicLink != true, info.fileSize == entry.size,
                  origin.resolvingSymlinksInPath().standardizedFileURL.path.hasPrefix(sourceRoot) else {
                throw RecoveryIssue.image
            }
            let to = stage.appendingPathComponent(entry.path)
            try files.createDirectory(at: to.deletingLastPathComponent(), withIntermediateDirectories: true)
            try files.copyItem(at: origin, to: to)
        }
        guard bgi_recovery_image_valid(stage.path) else { throw RecoveryIssue.image }
        try protect(stage, image: image)
        if files.fileExists(atPath: target.path) {
            _ = try files.replaceItemAt(target, withItemAt: stage, options: .usingNewMetadataOnly)
        } else {
            try files.moveItem(at: stage, to: target)
        }
        return image.build
    }
}
