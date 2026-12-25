import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif

public struct DeviceInfo: Equatable, Sendable {
    public var name: String
    public var model: String
    public var isTV: Bool
    public var serial: String?
    /// Normalized "aa:bb:cc:dd:ee:ff", from `<wifi-mac>` / `<ethernet-mac>`. Nil when the tag is missing or not a MAC.
    public var wifiMAC: String?
    public var ethernetMAC: String?
    /// `<power-mode>`: PowerOn, PowerOff, DisplayOff, Headless. Nil when the TV doesn't send it.
    public var powerMode: String?

    public init(name: String, model: String, isTV: Bool, serial: String? = nil, wifiMAC: String? = nil, ethernetMAC: String? = nil, powerMode: String? = nil) {
        self.name = name; self.model = model; self.isTV = isTV; self.serial = serial
        self.wifiMAC = wifiMAC; self.ethernetMAC = ethernetMAC; self.powerMode = powerMode
    }

    /// True only when the TV says the screen is on. Missing, PowerOff, and DisplayOff are not "on" — those need PowerOn to wake.
    public var isPoweredOn: Bool { powerMode?.lowercased() == "poweron" }

    public var macs: [String] { WakeOnLAN.uniqueMACs([wifiMAC, ethernetMAC].compactMap { $0 }) }

    /// Parses /query/device-info. Prefers the name the user gave the TV, then the friendly name, then the model.
    public static func parse(_ data: Data) -> DeviceInfo? {
        let f = LeafParser.parse(data)
        guard !f.isEmpty else { return nil }
        let model = f["model-name"] ?? f["friendly-model-name"] ?? "Roku"
        let name = [f["user-device-name"], f["friendly-device-name"], f["default-device-name"]]
            .compactMap { $0 }.first { !$0.isEmpty } ?? model
        return DeviceInfo(name: name, model: model, isTV: (f["is-tv"] ?? "") == "true", serial: f["serial-number"],
                          wifiMAC: WakeOnLAN.normalize(f["wifi-mac"]), ethernetMAC: WakeOnLAN.normalize(f["ethernet-mac"]),
                          powerMode: f["power-mode"])
    }
}

public struct RokuApp: Identifiable, Equatable, Sendable {
    public var id: String
    public var name: String
    public init(id: String, name: String) { self.id = id; self.name = name }

    /// Parses /query/apps: <apps><app id="12" type="appl" version="4.1">Netflix</app>…</apps>. Keeps channel apps only.
    public static func parseList(_ data: Data) -> [RokuApp] {
        let p = AppsParser()
        let x = XMLParser(data: data)
        x.delegate = p
        x.parse()
        return p.apps
    }
}

final class AppsParser: NSObject, XMLParserDelegate {
    var apps: [RokuApp] = []
    private var cur: (id: String, type: String)?
    private var text = ""
    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String] = [:]) {
        if name == "app", let id = attributes["id"] { cur = (id, attributes["type"] ?? "appl"); text = "" }
    }
    func parser(_ parser: XMLParser, foundCharacters string: String) { if cur != nil { text += string } }
    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        if name == "app", let c = cur {
            let n = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if c.type == "appl" && !n.isEmpty { apps.append(RokuApp(id: c.id, name: n)) }
            cur = nil
        }
    }
}

/// Collects the text of every leaf element: <device-info><model-name>Roku TV</model-name>…
final class LeafParser: NSObject, XMLParserDelegate {
    var fields: [String: String] = [:]
    private var stack: [String] = []
    private var text = ""
    static func parse(_ data: Data) -> [String: String] {
        let p = LeafParser()
        let x = XMLParser(data: data)
        x.delegate = p
        x.parse()
        return p.fields
    }
    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String] = [:]) {
        stack.append(name); text = ""
    }
    func parser(_ parser: XMLParser, foundCharacters string: String) { text += string }
    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !t.isEmpty && fields[name] == nil { fields[name] = t }
        text = ""
        _ = stack.popLast()
    }
}
