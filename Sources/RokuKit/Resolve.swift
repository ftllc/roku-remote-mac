import Foundation
#if canImport(Darwin)
import Darwin
#endif

public enum Resolve {
    #if canImport(Darwin)
    /// The first IPv4 address for a host name ("roku-tv.local"), so requests carry an IP in the Host header.
    public static func ipv4(_ host: String) -> String? {
        if ECP.isIPv4(host) { return host }
        var hints = addrinfo(ai_flags: 0, ai_family: AF_INET, ai_socktype: SOCK_STREAM, ai_protocol: 0, ai_addrlen: 0, ai_canonname: nil, ai_addr: nil, ai_next: nil)
        var res: UnsafeMutablePointer<addrinfo>?
        guard getaddrinfo(host, nil, &hints, &res) == 0, let first = res else { return nil }
        defer { freeaddrinfo(res) }
        var buf = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
        guard let sa = first.pointee.ai_addr else { return nil }
        let ok = sa.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { p -> Bool in
            var a = p.pointee.sin_addr
            return inet_ntop(AF_INET, &a, &buf, socklen_t(INET_ADDRSTRLEN)) != nil
        }
        return ok ? String(cString: buf) : nil
    }
    #endif
}
