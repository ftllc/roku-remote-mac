import XCTest
@testable import RokuKit

final class WakeTests: XCTestCase {
    func testMagicPacketBytes() {
        let mac = "AA:BB:CC:DD:EE:FF"
        guard let packet = WakeOnLAN.magicPacket(mac: mac) else {
            XCTFail("magic packet")
            return
        }
        let bytes = [UInt8](packet)
        XCTAssertEqual(bytes.count, 102)
        XCTAssertEqual(Array(bytes.prefix(6)), [UInt8](repeating: 0xFF, count: 6))
        let oct: [UInt8] = [0xAA, 0xBB, 0xCC, 0xDD, 0xEE, 0xFF]
        for i in 0..<16 {
            let start = 6 + i * 6
            XCTAssertEqual(Array(bytes[start..<(start + 6)]), oct)
        }
        // Same packet from the other spellings Roku and routers use.
        XCTAssertEqual(WakeOnLAN.magicPacket(mac: "aa-bb-cc-dd-ee-ff"), packet)
        XCTAssertEqual(WakeOnLAN.magicPacket(mac: "aabbccddeeff"), packet)
        XCTAssertEqual(WakeOnLAN.magicPacket(mac: "aa:bb:cc:dd:ee:ff"), packet)
        XCTAssertNil(WakeOnLAN.magicPacket(mac: "not-a-mac"))
        XCTAssertNil(WakeOnLAN.magicPacket(mac: "aa:bb:cc:dd:ee"))
        XCTAssertNil(WakeOnLAN.magicPacket(mac: "aa:bb:cc:dd:ee:ff:11"))
        XCTAssertFalse(WakeOnLAN.isUseful("00:00:00:00:00:00"))
        XCTAssertEqual(WakeOnLAN.uniqueMACs(["AA:BB:CC:DD:EE:FF", "aa-bb-cc-dd-ee-ff", "00:00:00:00:00:00", "11:22:33:44:55:66"]),
                       ["aa:bb:cc:dd:ee:ff", "11:22:33:44:55:66"])
        XCTAssertEqual(WakeOnLAN.ports, [UInt16(9), 7])
    }

    func testPowerOnRetriesSpanTenSeconds() {
        XCTAssertEqual(RokuClient.powerOnRetryDelays.reduce(0.0, +), 10, accuracy: 0.001)
        XCTAssertEqual(RokuClient.powerOnRetryDelays.first, 0.0)
        XCTAssertGreaterThan(RokuClient.powerOnRetryDelays.count, 1)
    }

    /// MACs come from /query/device-info. Both interfaces: a sleeping TV may be on either.
    func testMACParsingFromDeviceInfo() {
        let xml = """
        <?xml version="1.0" encoding="UTF-8" ?>
        <device-info>
          <udn>x</udn>
          <serial-number>YN00H1234567</serial-number>
          <model-name>TCL 55S455</model-name>
          <friendly-device-name>Living Room TV</friendly-device-name>
          <user-device-name>Living Room</user-device-name>
          <is-tv>true</is-tv>
          <wifi-mac>D0:4D:2C:AA:BB:CC</wifi-mac>
          <ethernet-mac>d0-4d-2c-11-22-33</ethernet-mac>
          <power-mode>PowerOff</power-mode>
          <supports-wake-on-wlan>true</supports-wake-on-wlan>
        </device-info>
        """
        let d = DeviceInfo.parse(Data(xml.utf8))
        XCTAssertEqual(d?.name, "Living Room")
        XCTAssertEqual(d?.model, "TCL 55S455")
        XCTAssertEqual(d?.isTV, true)
        XCTAssertEqual(d?.serial, "YN00H1234567")
        XCTAssertEqual(d?.wifiMAC, "d0:4d:2c:aa:bb:cc")
        XCTAssertEqual(d?.ethernetMAC, "d0:4d:2c:11:22:33")
        XCTAssertEqual(d?.macs, ["d0:4d:2c:aa:bb:cc", "d0:4d:2c:11:22:33"])
        XCTAssertEqual(d?.powerMode, "PowerOff")
        XCTAssertEqual(d?.isPoweredOn, false)

        let on = """
        <device-info><model-name>Roku</model-name><power-mode>PowerOn</power-mode><wifi-mac>aabbccddeeff</wifi-mac><ethernet-mac></ethernet-mac></device-info>
        """
        let awake = DeviceInfo.parse(Data(on.utf8))
        XCTAssertEqual(awake?.wifiMAC, "aa:bb:cc:dd:ee:ff")
        XCTAssertNil(awake?.ethernetMAC)
        XCTAssertEqual(awake?.isPoweredOn, true)
    }

    func testCacheRoundTrip() {
        let name = "RokuKitTests.WakeCache"
        guard let defaults = UserDefaults(suiteName: name) else {
            XCTFail("UserDefaults suite")
            return
        }
        defaults.removePersistentDomain(forName: name)
        defer { defaults.removePersistentDomain(forName: name) }

        let item = CachedDevice(base: "http://192.168.1.20:8060/", host: "192.168.1.20",
                                wifiMAC: "aa:bb:cc:dd:ee:ff", ethernetMAC: "11:22:33:44:55:66",
                                name: "Living Room TV", isTV: true)
        DeviceCache.save([item], defaults: defaults)
        XCTAssertEqual(DeviceCache.load(defaults: defaults), [item])
        XCTAssertEqual(DeviceCache.find(item.base, defaults: defaults), item)

        // A later device-info that omits one MAC must not wipe the one we stored.
        DeviceCache.upsert(CachedDevice(base: item.base, host: item.host, wifiMAC: nil, ethernetMAC: "11:22:33:44:55:66", name: "Den", isTV: true), defaults: defaults)
        let merged = DeviceCache.load(defaults: defaults)
        XCTAssertEqual(merged.count, 1)
        XCTAssertEqual(merged[0].wifiMAC, "aa:bb:cc:dd:ee:ff")
        XCTAssertEqual(merged[0].ethernetMAC, "11:22:33:44:55:66")
        XCTAssertEqual(merged[0].name, "Den")
        XCTAssertEqual(merged[0].host, "192.168.1.20")

        let other = CachedDevice(base: "http://10.0.0.5:8060/", host: "10.0.0.5", wifiMAC: "de:ad:be:ef:00:01", name: "Bedroom", isTV: true)
        DeviceCache.upsert(other, defaults: defaults)
        XCTAssertEqual(DeviceCache.load(defaults: defaults).map(\.host), ["192.168.1.20", "10.0.0.5"])

        DeviceCache.remove(base: item.base, defaults: defaults)
        XCTAssertEqual(DeviceCache.load(defaults: defaults), [other])
        DeviceCache.remove(base: other.base, defaults: defaults)
        XCTAssertEqual(DeviceCache.load(defaults: defaults), [])
    }
}
