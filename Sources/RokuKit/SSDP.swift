import Foundation
#if canImport(Darwin)
import Darwin
#endif

/// SSDP discovery of Roku devices (M-SEARCH, ST: roku:ecp).
public enum SSDP {
    public static let group = "239.255.255.250"
    public static let port: UInt16 = 1900

    public static let searchMessage =
        "M-SEARCH * HTTP/1.1\r\nHost: 239.255.255.250:1900\r\nMan: \"ssdp:discover\"\r\nST: roku:ecp\r\nMX: 2\r\n\r\n"

    /// Parses one SSDP response. Returns the device's ECP base URL (scheme://host:port/) when it is a Roku response.
    public static func parseResponse(_ text: String) -> (base: URL, usn: String?)? {
        var headers: [String: String] = [:]
        for line in text.components(separatedBy: "\n").dropFirst() {
            let l = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let i = l.firstIndex(of: ":") else { continue }
            headers[l[..<i].trimmingCharacters(in: .whitespaces).lowercased()] = l[l.index(after: i)...].trimmingCharacters(in: .whitespaces)
        }
        let st = headers["st"]?.lowercased() ?? ""
        let server = headers["server"]?.lowercased() ?? ""
        guard st == "roku:ecp" || server.contains("roku") else { return nil }
        // IPv4 only: a link-local IPv6 LOCATION can't be used as the Host header the TV expects
        guard let loc = headers["location"], var c = URLComponents(string: loc), let h = c.host, ECP.isIPv4(h) else { return nil }
        c.path = "/"
        c.query = nil
        guard let url = c.url else { return nil }
        return (url, headers["usn"])
    }

    #if canImport(Darwin)
    /// Sends M-SEARCH and collects responses for `timeout` seconds. Blocking: call it off the main thread.
    public static func search(timeout: TimeInterval = 3) -> [URL] {
        let fd = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
        guard fd >= 0 else { return [] }
        defer { close(fd) }
        var yes: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &yes, socklen_t(MemoryLayout<Int32>.size))
        var ttl: UInt8 = 2
        setsockopt(fd, IPPROTO_IP, IP_MULTICAST_TTL, &ttl, socklen_t(MemoryLayout<UInt8>.size))
        var tv = timeval(tv_sec: 0, tv_usec: 300_000)
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))

        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = port.bigEndian
        inet_pton(AF_INET, group, &addr.sin_addr)
        let msg = Array(searchMessage.utf8)
        for _ in 0..<2 {   // UDP is lossy: send twice
            _ = withUnsafePointer(to: &addr) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { sendto(fd, msg, msg.count, 0, $0, socklen_t(MemoryLayout<sockaddr_in>.size)) }
            }
        }
        var found: [URL] = []
        var seen = Set<String>()
        let end = Date().addingTimeInterval(timeout)
        var buf = [UInt8](repeating: 0, count: 4096)
        while Date() < end {
            let n = recv(fd, &buf, buf.count, 0)
            guard n > 0 else { continue }
            if let text = String(bytes: buf[0..<n], encoding: .utf8), let r = parseResponse(text), !seen.contains(r.base.absoluteString) {
                seen.insert(r.base.absoluteString)
                found.append(r.base)
            }
        }
        return found
    }
    #endif
}
