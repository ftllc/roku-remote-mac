import Foundation

/// Roku External Control Protocol keys (POST /keypress/<key>).
public enum ECPKey: String, CaseIterable, Sendable {
    case home = "Home", back = "Back", select = "Select"
    case up = "Up", down = "Down", left = "Left", right = "Right"
    case play = "Play", rev = "Rev", fwd = "Fwd", instantReplay = "InstantReplay"
    case info = "Info", backspace = "Backspace", search = "Search", enter = "Enter"
    case volumeUp = "VolumeUp", volumeDown = "VolumeDown", volumeMute = "VolumeMute"
    case powerOff = "PowerOff", powerOn = "PowerOn"
    case inputHDMI1 = "InputHDMI1", inputHDMI2 = "InputHDMI2", inputHDMI3 = "InputHDMI3", inputHDMI4 = "InputHDMI4"
    case inputTuner = "InputTuner"

    /// A short, human label for buttons and accessibility.
    public var label: String {
        switch self {
        case .home: "Home"
        case .back: "Back"
        case .select: "OK"
        case .up: "Up"
        case .down: "Down"
        case .left: "Left"
        case .right: "Right"
        case .play: "Play/Pause"
        case .rev: "Rewind"
        case .fwd: "Fast forward"
        case .instantReplay: "Instant replay"
        case .info: "Options"
        case .backspace: "Backspace"
        case .search: "Search"
        case .enter: "Enter"
        case .volumeUp: "Volume up"
        case .volumeDown: "Volume down"
        case .volumeMute: "Mute"
        case .powerOff: "Power off"
        case .powerOn: "Power on"
        case .inputHDMI1: "HDMI 1"
        case .inputHDMI2: "HDMI 2"
        case .inputHDMI3: "HDMI 3"
        case .inputHDMI4: "HDMI 4"
        case .inputTuner: "Antenna TV"
        }
    }
}

/// Builds ECP URLs. Pure, so it is unit-tested.
public enum ECP {
    public static let defaultPort = 8060

    /// RFC 3986 unreserved characters only; everything else is percent-encoded as UTF-8.
    static let unreserved = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")

    public static func baseURL(host: String, port: Int = defaultPort) -> URL? {
        var c = URLComponents()
        c.scheme = "http"
        c.host = host
        c.port = port
        c.path = "/"
        return c.url
    }

    public static func keypressURL(base: URL, key: ECPKey) -> URL {
        URL(string: "keypress/\(key.rawValue)", relativeTo: base)!.absoluteURL
    }

    /// The path component for typing one character: Lit_<percent-encoded UTF-8>.
    public static func literalPath(_ ch: Character) -> String {
        let enc = String(ch).addingPercentEncoding(withAllowedCharacters: unreserved) ?? ""
        return "keypress/Lit_\(enc)"
    }

    public static func literalURL(base: URL, character: Character) -> URL {
        URL(string: literalPath(character), relativeTo: base)!.absoluteURL
    }

    public static func launchURL(base: URL, appID: String) -> URL {
        let id = appID.addingPercentEncoding(withAllowedCharacters: unreserved) ?? appID
        return URL(string: "launch/\(id)", relativeTo: base)!.absoluteURL
    }

    public static func iconURL(base: URL, appID: String) -> URL {
        let id = appID.addingPercentEncoding(withAllowedCharacters: unreserved) ?? appID
        return URL(string: "query/icon/\(id)", relativeTo: base)!.absoluteURL
    }

    public static func deviceInfoURL(base: URL) -> URL { URL(string: "query/device-info", relativeTo: base)!.absoluteURL }
    public static func appsURL(base: URL) -> URL { URL(string: "query/apps", relativeTo: base)!.absoluteURL }

    /// True when `host` is an IPv4 literal (Roku answers 403 to a Host header that isn't an IP: DNS-rebinding protection).
    public static func isIPv4(_ host: String) -> Bool {
        let p = host.split(separator: ".", omittingEmptySubsequences: false)
        return p.count == 4 && p.allSatisfy { UInt8($0) != nil && !$0.isEmpty }
    }

    /// Accepts "192.168.1.20", "192.168.1.20:8060" or "http://192.168.1.20:8060/". Returns nil for anything else.
    public static func parseManualAddress(_ raw: String) -> URL? {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }
        if !s.lowercased().hasPrefix("http://") { s = "http://" + s }
        guard var c = URLComponents(string: s), let host = c.host, !host.isEmpty,
              host.range(of: #"^[A-Za-z0-9.\-]+$"#, options: .regularExpression) != nil else { return nil }
        c.scheme = "http"
        if c.port == nil { c.port = defaultPort }
        c.path = "/"
        c.query = nil
        c.fragment = nil
        return c.url
    }
}
