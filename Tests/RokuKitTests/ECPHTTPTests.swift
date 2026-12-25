import XCTest
@testable import RokuKit

final class ECPHTTPTests: XCTestCase {
    func testKeypressBytesMatchCurl() {
        // curl -v -d '' http://192.168.1.20:8060/keypress/Home sends exactly these headers (with its own User-Agent; we use ours)
        let d = ECPHTTP.requestBytes(method: "POST", url: URL(string: "http://192.168.1.20:8060/keypress/Home")!)!
        XCTAssertEqual(String(data: d, encoding: .utf8),
                       "POST /keypress/Home HTTP/1.1\r\nHost: 192.168.1.20:8060\r\nUser-Agent: RokuRemoteMac/0.1.1\r\nAccept: */*\r\nContent-Length: 0\r\nContent-Type: application/x-www-form-urlencoded\r\nConnection: close\r\n\r\n")
    }

    func testLiteralStaysPercentEncoded() {
        let base = ECP.baseURL(host: "10.0.0.5")!
        let d = ECPHTTP.requestBytes(method: "POST", url: ECP.literalURL(base: base, character: " "))!
        XCTAssertTrue(String(data: d, encoding: .utf8)!.hasPrefix("POST /keypress/Lit_%20 HTTP/1.1\r\nHost: 10.0.0.5:8060\r\n"))
        let e = ECPHTTP.requestBytes(method: "POST", url: ECP.literalURL(base: base, character: "é"))!
        XCTAssertTrue(String(data: e, encoding: .utf8)!.hasPrefix("POST /keypress/Lit_%C3%A9 HTTP/1.1"))
    }

    func testGetHasNoContentLength() {
        let d = String(data: ECPHTTP.requestBytes(method: "GET", url: URL(string: "http://10.0.0.5:8060/query/device-info")!)!, encoding: .utf8)!
        XCTAssertTrue(d.hasPrefix("GET /query/device-info HTTP/1.1\r\n"))
        XCTAssertFalse(d.contains("Content-Length"))
        XCTAssertFalse(d.contains("Origin"))
        XCTAssertFalse(d.contains("Referer"))
        XCTAssertFalse(d.contains("Content-Type"))
    }

    func testParseResponses() {
        let ok = ECPHTTP.parse(Data("HTTP/1.1 200 OK\r\nContent-Length: 5\r\n\r\nhello".utf8))
        XCTAssertEqual(ok?.status, 200); XCTAssertEqual(ok?.body, Data("hello".utf8))
        let f = ECPHTTP.parse(Data("HTTP/1.1 403 Forbidden\r\nContent-Length: 0\r\n\r\n".utf8))
        XCTAssertEqual(f?.status, 403); XCTAssertEqual(f?.statusLine, "HTTP/1.1 403 Forbidden")
        let ch = ECPHTTP.parse(Data("HTTP/1.1 200 OK\r\nTransfer-Encoding: chunked\r\n\r\n5\r\nhello\r\n6\r\n world\r\n0\r\n\r\n".utf8))
        XCTAssertEqual(ch?.body, Data("hello world".utf8))
        XCTAssertNil(ECPHTTP.parse(Data("garbage".utf8)))
    }

    func testIPv4AndSSDPRejectsIPv6() {
        XCTAssertTrue(ECP.isIPv4("192.168.1.20"))
        XCTAssertFalse(ECP.isIPv4("roku.local"))
        XCTAssertFalse(ECP.isIPv4("fe80::1"))
        XCTAssertFalse(ECP.isIPv4("1.2.3"))
        XCTAssertNil(SSDP.parseResponse("HTTP/1.1 200 OK\r\nST: roku:ecp\r\nLocation: http://[fe80::1c2b:3cff:fe4d:5e6f]:8060/\r\n\r\n"))
    }

    func testErrorDiagnostics() {
        XCTAssertEqual(RokuError.forbidden(body: "nope").diagnostic, "HTTP 403 Forbidden: nope")
        XCTAssertEqual(RokuError.http(status: 404, body: "").diagnostic, "HTTP 404")
        XCTAssertTrue(RokuError.network(code: "EHOSTUNREACH", message: "x").looksLikeLocalNetworkDenied)
        XCTAssertFalse(RokuError.network(code: "timeout", message: "x").looksLikeLocalNetworkDenied)
    }
}
