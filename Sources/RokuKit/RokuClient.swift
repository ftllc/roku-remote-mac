import Foundation
#if canImport(Network)
import Network
#endif

public enum RokuError: Error, Equatable, Sendable {
    /// HTTP 403 from the TV. Only this one means "Control by mobile apps" may be blocking us.
    case forbidden(body: String)
    case http(status: Int, body: String)
    /// A network-level failure with its real code (POSIX, DNS, TLS, timeout…), for the diagnostics line.
    case network(code: String, message: String)

    /// macOS Local Network privacy denies the app: connections fail with "no route to host" (EHOSTUNREACH / ENETUNREACH).
    public var looksLikeLocalNetworkDenied: Bool {
        if case .network(let code, _) = self { return ["EHOSTUNREACH", "ENETUNREACH", "posix-65", "posix-51"].contains(code) }
        return false
    }

    public var diagnostic: String {
        switch self {
        case .forbidden(let b): "HTTP 403 Forbidden\(b.isEmpty ? "" : ": " + b)"
        case .http(let s, let b): "HTTP \(s)\(b.isEmpty ? "" : ": " + b)"
        case .network(let c, let m): "\(c): \(m)"
        }
    }

    #if canImport(Network)
    static func from(_ e: Error, host: String) -> RokuError {
        if let nw = e as? NWError {
            switch nw {
            case .posix(let p):
                let name: String = {
                    switch p {
                    case .EHOSTUNREACH: return "EHOSTUNREACH"
                    case .ENETUNREACH: return "ENETUNREACH"
                    case .ECONNREFUSED: return "ECONNREFUSED"
                    case .ETIMEDOUT: return "ETIMEDOUT"
                    case .ECONNRESET: return "ECONNRESET"
                    default: return "posix-\(p.rawValue)"
                    }
                }()
                return .network(code: name, message: "\(p) talking to \(host)")
            case .dns(let d): return .network(code: "dns-\(d)", message: "Couldn't look up \(host)")
            default: return .network(code: "nw", message: "\(nw.localizedDescription) (\(host))")
            }
        }
        return .network(code: "error", message: e.localizedDescription)
    }
    #endif
}

/// Talks ECP to one Roku. Every call has a short timeout so the UI never hangs on a sleeping TV.
public struct RokuClient: Sendable {
    public let base: URL

    public init(base: URL) { self.base = base }

    /// One exchange: what we sent and what came back, for the diagnostics line.
    public struct Exchange: Sendable {
        public var request: String
        public var result: String
        public var ok: Bool
    }

    /// Called after every request (on any thread) with the exchange, so the app can show the real result.
    public static let observers = ObserverList()

    public final class ObserverList: @unchecked Sendable {
        private let lock = NSLock()
        private var fns: [@Sendable (Exchange) -> Void] = []
        public func add(_ f: @escaping @Sendable (Exchange) -> Void) { lock.lock(); fns.append(f); lock.unlock() }
        func emit(_ x: Exchange) { lock.lock(); let f = fns; lock.unlock(); f.forEach { $0(x) } }
    }

    /// Seconds to wait before each PowerOn try. They sum to 10: the network stack wakes before ECP answers.
    public static let powerOnRetryDelays: [TimeInterval] = [0, 2, 2, 3, 3]

    @discardableResult
    func run(_ method: String, _ url: URL, timeout: TimeInterval = 4) async throws -> Data {
        let line = "\(method) \(url.absoluteString)"
        do {
            let r = try await ECPHTTP.send(method: method, url: url, timeout: timeout)
            let body = String(data: r.body.prefix(300), encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if r.status == 403 { Self.observers.emit(Exchange(request: line, result: r.statusLine + (body.isEmpty ? "" : " · " + body), ok: false)); throw RokuError.forbidden(body: body) }
            guard (200..<300).contains(r.status) else {
                Self.observers.emit(Exchange(request: line, result: r.statusLine + (body.isEmpty ? "" : " · " + body), ok: false))
                throw RokuError.http(status: r.status, body: body)
            }
            Self.observers.emit(Exchange(request: line, result: r.statusLine, ok: true))
            return r.body
        } catch let e as RokuError {
            if case .network = e { Self.observers.emit(Exchange(request: line, result: e.diagnostic, ok: false)) }
            throw e
        } catch {
            let e = RokuError.network(code: "error", message: error.localizedDescription)
            Self.observers.emit(Exchange(request: line, result: e.diagnostic, ok: false))
            throw e
        }
    }

    public func press(_ key: ECPKey, timeout: TimeInterval = 4) async throws {
        try await run("POST", ECP.keypressURL(base: base, key: key), timeout: timeout)
    }

    /// Power button. Looks at the TV *before* any wake packet: WoL can turn the screen on, and that must not be read as "already on, so power off".
    /// Reachable and on (or no power-mode, which is what this button used to assume) → PowerOff.
    /// Asleep, or ECP up but the screen off: WoL to both MACs, then PowerOn. Power and PowerOff are ignored while it is asleep.
    /// PowerOn is retried for about 10 seconds — the network stack answers before ECP does.
    public func togglePower(macs: [String]) async throws {
        if let info = try? await deviceInfo(timeout: 1.5) {
            if info.isPoweredOn || info.powerMode == nil {
                try await press(.powerOff)
                return
            }
            await WakeOnLAN.send(macs)
            do {
                try await press(.powerOn, timeout: 2)
                return
            } catch let e as RokuError {
                if case .network = e { /* ECP dropped mid-wake; the retry loop below covers it */ }
                else { throw e }
            }
        }
        try await retryPowerOn(macs: macs)
    }

    /// WoL to every MAC, then PowerOn until the TV answers or ~10 s passes. HTTP errors (the TV is awake) are not retried.
    public func retryPowerOn(macs: [String]) async throws {
        var last: Error?
        for (i, delay) in Self.powerOnRetryDelays.enumerated() {
            if delay > 0 { try await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000)) }
            if i == 0 || i == 2 { await WakeOnLAN.send(macs) }
            do {
                try await press(.powerOn, timeout: 2)
                return
            } catch let e as RokuError {
                if case .network = e { last = e; continue }
                throw e
            } catch {
                last = error
            }
        }
        throw last ?? RokuError.network(code: "timeout", message: "PowerOn got no answer")
    }

    public func type(_ ch: Character) async throws {
        try await run("POST", ECP.literalURL(base: base, character: ch))
    }

    /// Types a string one character at a time, in order (Roku drops characters sent in parallel).
    public func type(_ text: String) async throws {
        for ch in text {
            if ch == "\n" || ch == "\r" { continue }
            try await type(ch)
        }
    }

    public func launch(_ appID: String) async throws {
        try await run("POST", ECP.launchURL(base: base, appID: appID))
    }

    public func deviceInfo(timeout: TimeInterval = 4) async throws -> DeviceInfo {
        let d = try await run("GET", ECP.deviceInfoURL(base: base), timeout: timeout)
        guard let info = DeviceInfo.parse(d) else { throw RokuError.http(status: 200, body: "device-info wasn't readable XML") }
        return info
    }

    public func apps() async throws -> [RokuApp] {
        RokuApp.parseList(try await run("GET", ECP.appsURL(base: base)))
    }

    public func iconURL(_ appID: String) -> URL { ECP.iconURL(base: base, appID: appID) }
}
