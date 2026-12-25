import XCTest
@testable import RokuKit

/// Runs against scripts/mock_ecp.py when MOCK_ECP is set (CI starts it). It records every request it receives.
final class MockECPTests: XCTestCase {
    func base() throws -> URL {
        guard let s = ProcessInfo.processInfo.environment["MOCK_ECP"], let u = URL(string: s) else {
            throw XCTSkip("MOCK_ECP not set; start scripts/mock_ecp.py to run these")
        }
        return u
    }

    func recorded(_ base: URL) async throws -> [String] {
        let (d, _) = try await URLSession.shared.data(from: URL(string: "__recorded", relativeTo: base)!)
        return (try JSONSerialization.jsonObject(with: d) as? [String]) ?? []
    }

    func testKeypressesAndTyping() async throws {
        let b = try base()
        _ = try await URLSession.shared.data(from: URL(string: "__reset", relativeTo: b)!)
        let c = RokuClient(base: b)
        try await c.press(.home)
        try await c.press(.up)
        try await c.type("a b&")
        try await c.launch("12")
        let info = try await c.deviceInfo()
        XCTAssertEqual(info.name, "Mock TV")
        let apps = try await c.apps()
        XCTAssertEqual(apps.map(\.name), ["Netflix"])
        let got = try await recorded(b)
        XCTAssertEqual(got, ["POST /keypress/Home", "POST /keypress/Up", "POST /keypress/Lit_a", "POST /keypress/Lit_%20",
                             "POST /keypress/Lit_b", "POST /keypress/Lit_%26", "POST /launch/12", "GET /query/device-info", "GET /query/apps"])
    }

    /// The strict mock rejects anything a picky Roku would (no Content-Length, a body, Origin/Referer, a non-IP Host,
    /// ). Every keypress above passed, so here we check the headers it actually received.
    func testKeypressHeadersAreCurlShaped() async throws {
        let b = try base()
        _ = try await URLSession.shared.data(from: URL(string: "__reset", relativeTo: b)!)
        try await RokuClient(base: b).press(.select)
        let (d, _) = try await URLSession.shared.data(from: URL(string: "__headers", relativeTo: b)!)
        let list = try JSONSerialization.jsonObject(with: d) as! [[String: Any]]
        let h = list.last!["headers"] as! [String: String]
        XCTAssertEqual(list.last!["path"] as? String, "/keypress/Select")
        XCTAssertEqual(h["content-length"], "0")
        XCTAssertEqual(h["host"], "\(b.host!):\(b.port!)")
        XCTAssertEqual(h["content-type"], "application/x-www-form-urlencoded"); XCTAssertNil(h["origin"]); XCTAssertNil(h["referer"]); XCTAssertNil(h["transfer-encoding"])
        XCTAssertEqual(Set(h.keys), ["host", "user-agent", "accept", "content-length", "content-type", "connection"])
    }

    func testForbiddenIsReported() async throws {
        let b = try base()
        let c = RokuClient(base: URL(string: "forbidden/", relativeTo: b)!.absoluteURL)
        do {
            try await c.press(.home)
            XCTFail("expected forbidden")
        } catch let e as RokuError {
            XCTAssertEqual(e, .forbidden(body: "ECP access denied"))
        }
    }
}
