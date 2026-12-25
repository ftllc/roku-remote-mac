import Foundation
#if canImport(Darwin)
import Darwin
#endif

/// Wake-on-LAN for a sleeping Roku TV (Fast TV start / network standby).
///
/// The magic packet is 6 bytes of 0xFF followed by the MAC 16 times, sent as a UDP broadcast to ports 9 and 7.
/// A TV answers on whichever interface it last used, so both `<wifi-mac>` and `<ethernet-mac>` get a packet.
public enum WakeOnLAN {
    public static let ports: [UInt16] = [9, 7]

    /// Six octets from "aa:bb:cc:dd:ee:ff", "aa-bb-cc-dd-ee-ff", or "aabbccddeeff".
    public static func octets(_ raw: String) -> [UInt8]? {
        let hexDigits = Set("0123456789abcdefABCDEF")
        let hex = raw.filter { hexDigits.contains($0) }
        guard hex.count == 12 else { return nil }
        var out: [UInt8] = []
        var i = hex.startIndex
        for _ in 0..<6 {
            let n = hex.index(i, offsetBy: 2)
            guard let b = UInt8(hex[i..<n], radix: 16) else { return nil }
            out.append(b)
            i = n
        }
        return out
    }

    /// Lowercase colon form, or nil when `raw` isn't a MAC.
    public static func normalize(_ raw: String?) -> String? {
        guard let raw, let o = octets(raw) else { return nil }
        return o.map { String(format: "%02x", Int($0)) }.joined(separator: ":")
    }

    /// All-zero isn't a real interface. Roku sometimes leaves the unused one as 00:00:00:00:00:00.
    public static func isUseful(_ mac: String) -> Bool {
        guard let o = octets(mac) else { return false }
        return o.contains { $0 != 0 }
    }

    /// Distinct, normalized, non-zero MACs, in the order given.
    public static func uniqueMACs(_ macs: [String]) -> [String] {
        var out: [String] = []
        for m in macs {
            guard let n = normalize(m), isUseful(n), !out.contains(n) else { continue }
            out.append(n)
        }
        return out
    }

    /// 6 × 0xFF, then the MAC 16 times (102 bytes). Nil when `mac` isn't six octets.
    public static func magicPacket(mac: String) -> Data? {
        guard let o = octets(mac), o.count == 6 else { return nil }
        var d = Data(repeating: 0xFF, count: 6)
        for _ in 0..<16 { d.append(contentsOf: o) }
        return d
    }

    /// Broadcasts one magic packet per MAC to UDP ports 9 and 7. Does not block for long (UDP send); still call it off the main thread.
    public static func broadcast(macs: [String]) {
        let packets = uniqueMACs(macs).compactMap { magicPacket(mac: $0) }
        guard !packets.isEmpty else { return }
        #if canImport(Darwin)
        let fd = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
        guard fd >= 0 else { return }
        defer { close(fd) }
        var yes: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_BROADCAST, &yes, socklen_t(MemoryLayout<Int32>.size))
        for port in ports {
            var addr = sockaddr_in()
            addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
            addr.sin_family = sa_family_t(AF_INET)
            addr.sin_port = port.bigEndian
            inet_pton(AF_INET, "255.255.255.255", &addr.sin_addr)
            for _ in 0..<2 {   // UDP is lossy: send twice
                for packet in packets {
                    let bytes = [UInt8](packet)
                    _ = withUnsafePointer(to: &addr) {
                        $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                            sendto(fd, bytes, bytes.count, 0, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
                        }
                    }
                }
            }
        }
        #endif
    }

    /// `broadcast` off the main thread. No-op when there is no usable MAC.
    public static func send(_ macs: [String]) async {
        let useful = uniqueMACs(macs)
        guard !useful.isEmpty else { return }
        await Task.detached(priority: .userInitiated) { Self.broadcast(macs: useful) }.value
    }
}

/// Last IP and MACs seen while the TV was awake. SSDP gets no answer from a sleeping TV, so wake uses this.
public struct CachedDevice: Codable, Equatable, Sendable {
    public var base: String
    public var host: String
    public var wifiMAC: String?
    public var ethernetMAC: String?
    public var name: String
    public var isTV: Bool

    public init(base: String, host: String, wifiMAC: String? = nil, ethernetMAC: String? = nil, name: String = "", isTV: Bool = false) {
        self.base = base
        self.host = host
        self.wifiMAC = wifiMAC
        self.ethernetMAC = ethernetMAC
        self.name = name
        self.isTV = isTV
    }

    public var macs: [String] { WakeOnLAN.uniqueMACs([wifiMAC, ethernetMAC].compactMap { $0 }) }
}

public enum DeviceCache {
    public static let key = "wakeDevices"

    public static func load(defaults: UserDefaults = .standard) -> [CachedDevice] {
        guard let data = defaults.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([CachedDevice].self, from: data)) ?? []
    }

    public static func save(_ devices: [CachedDevice], defaults: UserDefaults = .standard) {
        guard let data = try? JSONEncoder().encode(devices) else { return }
        defaults.set(data, forKey: key)
    }

    /// Inserts or replaces by `base`. A nil MAC does not wipe one we already stored. The updated device moves to the end (most recent).
    public static func upsert(_ device: CachedDevice, defaults: UserDefaults = .standard) {
        var all = load(defaults: defaults)
        var merged = device
        if let i = all.firstIndex(where: { $0.base == device.base }) {
            if merged.wifiMAC == nil { merged.wifiMAC = all[i].wifiMAC }
            if merged.ethernetMAC == nil { merged.ethernetMAC = all[i].ethernetMAC }
            if merged.name.isEmpty { merged.name = all[i].name }
            all.remove(at: i)
        }
        all.append(merged)
        save(all, defaults: defaults)
    }

    public static func find(_ base: String, defaults: UserDefaults = .standard) -> CachedDevice? {
        load(defaults: defaults).first { $0.base == base }
    }

    public static func remove(base: String, defaults: UserDefaults = .standard) {
        var all = load(defaults: defaults)
        all.removeAll { $0.base == base }
        save(all, defaults: defaults)
    }
}
