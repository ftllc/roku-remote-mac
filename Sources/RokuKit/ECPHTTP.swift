import Foundation
#if canImport(Network)
import Network
#endif

/// A tiny HTTP/1.1 client for ECP over a raw TCP connection.
///
/// Why not URLSession: it adds headers of its own (a CFNetwork User-Agent, Accept-Language, Accept-Encoding, a form
/// Content-Type on POST, keep-alive), and some Roku firmware answers those requests with 403 while it accepts curl's.
/// So we send exactly what `curl -d "" http://IP:8060/keypress/Home` sends, and nothing else.
public enum ECPHTTP {
    public struct Response: Equatable, Sendable {
        public var status: Int
        public var body: Data
        public var statusLine: String
    }

    /// The exact request bytes (pure, unit-tested).
    public static func requestBytes(method: String, url: URL, userAgent: String = "RokuRemoteMac/0.1.1") -> Data? {
        guard let host = url.host else { return nil }
        let port = url.port ?? 80
        var path = url.path.isEmpty ? "/" : url.path
        if let enc = URLComponents(url: url, resolvingAgainstBaseURL: true)?.percentEncodedPath, !enc.isEmpty { path = enc }
        if let q = url.query, !q.isEmpty { path += "?" + q }
        let hostHeader = host.contains(":") ? "[\(host)]:\(port)" : "\(host):\(port)"
        var s = "\(method) \(path) HTTP/1.1\r\nHost: \(hostHeader)\r\nUser-Agent: \(userAgent)\r\nAccept: */*\r\n"
        if method == "POST" { s += "Content-Length: 0\r\nContent-Type: application/x-www-form-urlencoded\r\n" }   // as curl -d '' sends it
        s += "Connection: close\r\n\r\n"
        return s.data(using: .utf8)
    }

    /// Parses a full HTTP/1.1 response (Content-Length, chunked, or read-to-close).
    public static func parse(_ raw: Data) -> Response? {
        guard let sep = raw.range(of: Data("\r\n\r\n".utf8)) else { return nil }
        guard let head = String(data: raw[raw.startIndex..<sep.lowerBound], encoding: .utf8) else { return nil }
        let lines = head.components(separatedBy: "\r\n")
        guard let statusLine = lines.first else { return nil }
        let parts = statusLine.split(separator: " ")
        guard parts.count >= 2, parts[0].hasPrefix("HTTP/"), let code = Int(parts[1]) else { return nil }
        var headers: [String: String] = [:]
        for l in lines.dropFirst() {
            if let i = l.firstIndex(of: ":") { headers[l[..<i].lowercased()] = l[l.index(after: i)...].trimmingCharacters(in: .whitespaces) }
        }
        var body = Data(raw[sep.upperBound...])
        if headers["transfer-encoding"]?.lowercased().contains("chunked") == true {
            body = dechunk(body)
        } else if let n = headers["content-length"].flatMap(Int.init), n <= body.count {
            body = body.prefix(n)
        }
        return Response(status: code, body: body, statusLine: statusLine)
    }

    static func dechunk(_ d: Data) -> Data {
        var out = Data(), i = d.startIndex
        while i < d.endIndex {
            guard let crlf = d[i...].range(of: Data("\r\n".utf8)),
                  let sizeStr = String(data: d[i..<crlf.lowerBound], encoding: .utf8)?.split(separator: ";").first,
                  let size = Int(sizeStr.trimmingCharacters(in: .whitespaces), radix: 16) else { break }
            if size == 0 { break }
            let start = crlf.upperBound, end = d.index(start, offsetBy: size, limitedBy: d.endIndex) ?? d.endIndex
            out.append(d[start..<end])
            i = d.index(end, offsetBy: 2, limitedBy: d.endIndex) ?? d.endIndex
        }
        return out
    }

    #if canImport(Network)
    /// Sends one request and reads the whole response. Throws RokuError.network with the real error code.
    public static func send(method: String, url: URL, timeout: TimeInterval = 4) async throws -> Response {
        guard let host = url.host, let bytes = requestBytes(method: method, url: url),
              let port = NWEndpoint.Port(rawValue: UInt16(url.port ?? 80)) else {
            throw RokuError.network(code: "bad-url", message: "Not a usable address: \(url.absoluteString)")
        }
        let conn = NWConnection(host: NWEndpoint.Host(host), port: port, using: .tcp)
        let box = ResultBox()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Response, Error>) in
                box.cont = cont
                let q = DispatchQueue(label: "ecp.http")
                q.asyncAfter(deadline: .now() + timeout) {
                    box.finish(conn, .failure(RokuError.network(code: "timeout", message: "No answer from \(host) within \(Int(timeout)) s")))
                }
                conn.stateUpdateHandler = { state in
                    switch state {
                    case .ready:
                        conn.send(content: bytes, completion: .contentProcessed { err in
                            if let err { box.finish(conn, .failure(RokuError.from(err, host: host))) }
                        })
                        readAll(conn, box: box)
                    case .waiting(let err), .failed(let err):
                        box.finish(conn, .failure(RokuError.from(err, host: host)))
                    default:
                        break
                    }
                }
                conn.start(queue: q)
            }
        } onCancel: {
            conn.cancel()
        }
    }

    private static func readAll(_ conn: NWConnection, box: ResultBox) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { data, _, done, err in
            if let data { box.buffer.append(data) }
            if let err { box.finish(conn, .failure(RokuError.from(err, host: conn.endpoint.debugDescription))); return }
            if done {
                if let r = parse(box.buffer) { box.finish(conn, .success(r)) }
                else { box.finish(conn, .failure(RokuError.network(code: "bad-response", message: "The TV closed the connection without a valid HTTP answer (\(box.buffer.count) bytes)"))) }
                return
            }
            // Content-Length responses may finish before the TV closes: stop as soon as the body is complete
            if let r = parse(box.buffer), let n = contentLength(box.buffer), r.body.count >= n { box.finish(conn, .success(r)); return }
            readAll(conn, box: box)
        }
    }

    private static func contentLength(_ raw: Data) -> Int? {
        guard let sep = raw.range(of: Data("\r\n\r\n".utf8)), let head = String(data: raw[raw.startIndex..<sep.lowerBound], encoding: .utf8) else { return nil }
        for l in head.components(separatedBy: "\r\n") where l.lowercased().hasPrefix("content-length:") {
            return Int(l.split(separator: ":")[1].trimmingCharacters(in: .whitespaces))
        }
        return nil
    }

    private final class ResultBox: @unchecked Sendable {
        var cont: CheckedContinuation<Response, Error>?
        var buffer = Data()
        private let lock = NSLock()
        func finish(_ conn: NWConnection, _ r: Result<Response, Error>) {
            lock.lock(); let c = cont; cont = nil; lock.unlock()
            guard let c else { return }
            conn.cancel()
            c.resume(with: r)
        }
    }
    #endif
}
