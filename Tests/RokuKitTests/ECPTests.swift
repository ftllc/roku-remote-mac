import XCTest
@testable import RokuKit

final class ECPTests: XCTestCase {
    let base = ECP.baseURL(host: "192.168.1.20")!

    func testBaseURL() {
        XCTAssertEqual(base.absoluteString, "http://192.168.1.20:8060/")
    }

    func testKeypressURLs() {
        XCTAssertEqual(ECP.keypressURL(base: base, key: .home).absoluteString, "http://192.168.1.20:8060/keypress/Home")
        XCTAssertEqual(ECP.keypressURL(base: base, key: .inputHDMI2).absoluteString, "http://192.168.1.20:8060/keypress/InputHDMI2")
        XCTAssertEqual(ECP.keypressURL(base: base, key: .volumeMute).absoluteString, "http://192.168.1.20:8060/keypress/VolumeMute")
    }

    func testLiteralEncoding() {
        XCTAssertEqual(ECP.literalPath("a"), "keypress/Lit_a")
        XCTAssertEqual(ECP.literalPath(" "), "keypress/Lit_%20")
        XCTAssertEqual(ECP.literalPath("&"), "keypress/Lit_%26")
        XCTAssertEqual(ECP.literalPath("/"), "keypress/Lit_%2F")
        XCTAssertEqual(ECP.literalPath("?"), "keypress/Lit_%3F")
        XCTAssertEqual(ECP.literalPath("#"), "keypress/Lit_%23")
        XCTAssertEqual(ECP.literalPath("+"), "keypress/Lit_%2B")
        XCTAssertEqual(ECP.literalPath("é"), "keypress/Lit_%C3%A9")
        XCTAssertEqual(ECP.literalURL(base: base, character: "@").absoluteString, "http://192.168.1.20:8060/keypress/Lit_%40")
    }

    func testLaunchAndIcon() {
        XCTAssertEqual(ECP.launchURL(base: base, appID: "12").absoluteString, "http://192.168.1.20:8060/launch/12")
        XCTAssertEqual(ECP.iconURL(base: base, appID: "dev").absoluteString, "http://192.168.1.20:8060/query/icon/dev")
    }

    func testManualAddress() {
        XCTAssertEqual(ECP.parseManualAddress("192.168.1.20")?.absoluteString, "http://192.168.1.20:8060/")
        XCTAssertEqual(ECP.parseManualAddress(" 10.0.0.5:8061 ")?.absoluteString, "http://10.0.0.5:8061/")
        XCTAssertEqual(ECP.parseManualAddress("http://roku-tv.local:8060/query")?.absoluteString, "http://roku-tv.local:8060/")
        XCTAssertNil(ECP.parseManualAddress(""))
        XCTAssertNil(ECP.parseManualAddress("not a host!"))
    }
}

final class SSDPTests: XCTestCase {
    func testParsesRokuResponse() {
        let r = "HTTP/1.1 200 OK\r\nCache-Control: max-age=3600\r\nST: roku:ecp\r\nLocation: http://192.168.1.134:8060/\r\nUSN: uuid:roku:ecp:P0A070000007\r\n\r\n"
        let p = SSDP.parseResponse(r)
        XCTAssertEqual(p?.base.absoluteString, "http://192.168.1.134:8060/")
        XCTAssertEqual(p?.usn, "uuid:roku:ecp:P0A070000007")
    }

    func testHeaderCaseAndPathIgnored() {
        let r = "HTTP/1.1 200 OK\r\nst: roku:ecp\r\nLOCATION: http://10.0.0.9:8060/dial/dd.xml\r\n\r\n"
        XCTAssertEqual(SSDP.parseResponse(r)?.base.absoluteString, "http://10.0.0.9:8060/")
    }

    func testIgnoresOtherDevices() {
        let r = "HTTP/1.1 200 OK\r\nST: urn:schemas-upnp-org:device:MediaRenderer:1\r\nSERVER: Linux UPnP/1.0 Sonos\r\nLocation: http://10.0.0.7:1400/xml\r\n\r\n"
        XCTAssertNil(SSDP.parseResponse(r))
    }

    func testSearchMessage() {
        XCTAssertTrue(SSDP.searchMessage.hasPrefix("M-SEARCH * HTTP/1.1\r\n"))
        XCTAssertTrue(SSDP.searchMessage.contains("ST: roku:ecp\r\n"))
        XCTAssertTrue(SSDP.searchMessage.hasSuffix("\r\n\r\n"))
    }
}

final class ParserTests: XCTestCase {
    func testDeviceInfo() {
        let xml = """
        <?xml version="1.0" encoding="UTF-8" ?>
        <device-info><udn>x</udn><serial-number>X00000</serial-number><model-name>TCL 55S455</model-name>
        <friendly-device-name>Living Room TV</friendly-device-name><user-device-name></user-device-name><is-tv>true</is-tv></device-info>
        """
        let d = DeviceInfo.parse(Data(xml.utf8))
        XCTAssertEqual(d, DeviceInfo(name: "Living Room TV", model: "TCL 55S455", isTV: true, serial: "X00000"))
    }

    func testApps() {
        let xml = """
        <apps><app id="31012" type="menu" version="1.9">FAVORITES</app><app id="12" type="appl" version="4.2">Netflix</app>
        <app id="tvinput.hdmi1" type="tvin" version="1.0">HDMI 1</app><app id="2213" type="appl" version="5.0">Roku Media Player</app></apps>
        """
        XCTAssertEqual(RokuApp.parseList(Data(xml.utf8)), [RokuApp(id: "12", name: "Netflix"), RokuApp(id: "2213", name: "Roku Media Player")])
    }
}
