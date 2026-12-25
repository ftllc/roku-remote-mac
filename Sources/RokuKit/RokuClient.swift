import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public enum RokuError: Error, Equatable, Sendable {
    /// HTTP 403: the TV's "Control by mobile apps" setting blocks network control.
    case forbidden
    case http(Int)
    case unreachable(String)
}

/// Talks ECP to one Roku. Every call has a short timeout so the UI never hangs on a sleeping TV.
public struct RokuClient: Sendable {
    public let base: URL
    let session: URLSession

    public init(base: URL, session: URLSession = .shared) {
        self.base = base
        self.session = session
    }

    func request(_ url: URL, method: String) -> URLRequest {
        var r = URLRequest(url: url, timeoutInterval: 4)
        r.httpMethod = method
        if method == "POST" { r.httpBody = Data() }
        return r
    }

    @discardableResult
    func run(_ r: URLRequest) async throws -> Data {
        do {
            let (data, resp) = try await session.data(for: r)
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            if code == 403 { throw RokuError.forbidden }
            guard (200..<300).contains(code) else { throw RokuError.http(code) }
            return data
        } catch let e as RokuError {
            throw e
        } catch {
            throw RokuError.unreachable(error.localizedDescription)
        }
    }

    public func press(_ key: ECPKey) async throws {
        try await run(request(ECP.keypressURL(base: base, key: key), method: "POST"))
    }

    public func type(_ ch: Character) async throws {
        try await run(request(ECP.literalURL(base: base, character: ch), method: "POST"))
    }

    /// Types a string one character at a time, in order (Roku drops characters sent in parallel).
    public func type(_ text: String) async throws {
        for ch in text {
            if ch == "\n" || ch == "\r" { continue }
            try await type(ch)
        }
    }

    public func launch(_ appID: String) async throws {
        try await run(request(ECP.launchURL(base: base, appID: appID), method: "POST"))
    }

    public func deviceInfo() async throws -> DeviceInfo {
        let d = try await run(request(ECP.deviceInfoURL(base: base), method: "GET"))
        guard let info = DeviceInfo.parse(d) else { throw RokuError.http(0) }
        return info
    }

    public func apps() async throws -> [RokuApp] {
        RokuApp.parseList(try await run(request(ECP.appsURL(base: base), method: "GET")))
    }

    public func iconURL(_ appID: String) -> URL { ECP.iconURL(base: base, appID: appID) }
}
