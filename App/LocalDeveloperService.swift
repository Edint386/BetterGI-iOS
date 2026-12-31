// Based on Poki Loopback/RemotePairingPort.swift and Runtime/RustLauncher.swift.
// Bonjour is active only when the user starts pairing or requests a connection.
import Darwin
import Foundation
import TouchCore

struct LocalAdvertisement: Decodable {
    let name: String
    let port: UInt16
    let txt: [String: String]
}

@MainActor
final class PairingAdvertisement: NSObject, @preconcurrency NetServiceDelegate {
    private var service: NetService?
    var onStatus: ((Bool) -> Void)?

    func start(_ record: LocalAdvertisement) {
        stop()
        let host = NetService(domain: "local.", type: "_remotepairing-pairable-host._tcp.",
                              name: record.name, port: Int32(record.port))
        service = host
        host.delegate = self
        guard host.setTXTRecord(NetService.data(fromTXTRecord: record.txt.mapValues { Data($0.utf8) })) else {
            onStatus?(false)
            return
        }
        host.publish()
    }

    func netServiceDidPublish(_ sender: NetService) {
        if service === sender { onStatus?(true) }
    }

    func netService(_ sender: NetService, didNotPublish errorDict: [String: NSNumber]) {
        if service === sender { onStatus?(false) }
    }

    func stop() {
        service?.delegate = nil
        service?.stop()
        service = nil
    }
}

@MainActor
final class LocalDeveloperService: NSObject, @preconcurrency NetServiceBrowserDelegate, @preconcurrency NetServiceDelegate {
    private let browser = NetServiceBrowser()
    private var services = [NetService]()
    private var ports = LocalPairingPorts()
    private var finish: ((UInt16) -> Void)?
    private var addresses = Set<String>()

    private static func address(_ pointer: UnsafePointer<sockaddr>) -> String? {
        let address = pointer.pointee
        guard [AF_INET, AF_INET6].contains(Int32(address.sa_family)),
              address.sa_len > 0 else { return nil }
        var value = [CChar](repeating: 0, count: Int(NI_MAXHOST))
        guard getnameinfo(pointer, socklen_t(address.sa_len), &value, socklen_t(value.count),
                          nil, 0, NI_NUMERICHOST) == 0 else { return nil }
        return String(cString: value).split(separator: "%").first.map(String.init)
    }

    private static func localAddresses() -> Set<String> {
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0, let head else { return [] }
        defer { freeifaddrs(head) }
        var current: UnsafeMutablePointer<ifaddrs>? = head
        var local = Set<String>()
        while let item = current?.pointee {
            if let pointer = item.ifa_addr, let ip = address(pointer) { local.insert(ip) }
            current = item.ifa_next
        }
        return local
    }

    /// iOS may move this service away from 49152. Resolve only a port, never connect to a LAN peer.
    func resolve() async -> UInt16 {
        addresses = Self.localAddresses()
        return await withCheckedContinuation { continuation in
            finish = { continuation.resume(returning: $0) }
            browser.delegate = self
            browser.searchForServices(ofType: "_remotepairing._tcp.", inDomain: "local.")
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [weak self] in self?.stop() }
        }
    }

    func stop() {
        guard let done = finish else { return }
        finish = nil
        browser.delegate = nil
        browser.stop()
        for service in services { service.delegate = nil; service.stop() }
        services.removeAll()
        addresses.removeAll()
        done(ports.preferred)
    }

    func netServiceBrowser(_ browser: NetServiceBrowser, didFind service: NetService, moreComing: Bool) {
        guard finish != nil else { return }
        services.append(service)
        service.delegate = self
        service.resolve(withTimeout: 2)
    }

    func netServiceBrowser(_ browser: NetServiceBrowser, didNotSearch errorDict: [String: NSNumber]) {
        stop()
    }

    func netServiceDidResolveAddress(_ sender: NetService) {
        guard finish != nil else { return }
        let local = (sender.addresses ?? []).contains { data in
            var storage = sockaddr_storage()
            guard data.count >= MemoryLayout<sockaddr>.size, data.count <= MemoryLayout.size(ofValue: storage),
                  data.first == UInt8(exactly: data.count) else { return false }
            _ = withUnsafeMutableBytes(of: &storage) { data.copyBytes(to: $0) }
            return withUnsafePointer(to: &storage) { pointer in
                pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { ptr in
                    guard let ip = Self.address(ptr) else { return false }
                    return addresses.contains(ip)
                }
            }
        }
        ports.add(sender.port, local: local)
        if !ports.discovered.isEmpty { stop() }
    }
}
