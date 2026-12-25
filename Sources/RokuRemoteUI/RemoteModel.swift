import AppKit
import SwiftUI
import RokuKit

public struct RokuDevice: Identifiable, Hashable {
    public var id: String { base.absoluteString }
    public let base: URL
    public var name: String
    public var model: String
    public var isTV: Bool
    public var wifiMAC: String?
    public var ethernetMAC: String?
    public init(base: URL, name: String, model: String, isTV: Bool, wifiMAC: String? = nil, ethernetMAC: String? = nil) {
        self.base = base; self.name = name; self.model = model; self.isTV = isTV
        self.wifiMAC = wifiMAC; self.ethernetMAC = ethernetMAC
    }
}

@MainActor
public final class RemoteModel: ObservableObject {
    public init() {}
    @Published public var devices: [RokuDevice] = []
    @Published public var selectedID: String? {
        didSet {
            guard selectedID != oldValue else { return }
            UserDefaults.standard.set(selectedID, forKey: Self.lastKey)
            forbidden = false
            status = nil
            loadApps()
        }
    }
    @Published public var searching = false
    @Published public var status: String?
    @Published public var forbidden = false
    @Published public var typeMode = false
    @Published public var apps: [RokuApp] = []
    @Published public var showAddByIP = false
    /// The last request and its real result ("POST …/keypress/Home → HTTP/1.1 403 Forbidden · body"), for the diagnostics line.
    @Published public var lastExchange: String?
    @Published public var lastFailed = false
    @Published public var localNetworkDenied = false
    private var history: [String] = []

    private static let lastKey = "lastDevice"
    private static let savedKey = "savedDevices"
    private var started = false
    private var monitor: Any?
    private var sendChain: Task<Void, Never>?

    var selected: RokuDevice? { devices.first { $0.id == selectedID } }
    private var client: RokuClient? { selected.map { RokuClient(base: $0.base) } }

    // MARK: - Lifecycle

    public func start() {
        guard !started else { return }
        started = true
        RokuClient.observers.add { [weak self] x in
            let stamp = Date().formatted(date: .omitted, time: .standard)
            Task { @MainActor in
                guard let self else { return }
                self.lastExchange = "\(x.request) → \(x.result)"
                self.lastFailed = !x.ok
                self.history.append("\(stamp)  \(x.request) → \(x.result)")
                if self.history.count > 40 { self.history.removeFirst(self.history.count - 40) }
            }
        }
        let saved = UserDefaults.standard.stringArray(forKey: Self.savedKey) ?? []
        let last = UserDefaults.standard.string(forKey: Self.lastKey)
        for s in Set(saved + [last].compactMap { $0 }) {
            if let u = URL(string: s) { remember(u, save: false) }
        }
        applyCachedMACs()
        if let last { selectedID = last }
        discover()
        installKeyMonitor()
    }

    // MARK: - Devices

    public func discover() {
        guard !searching else { return }
        searching = true
        status = nil
        Task {
            let found = await Task.detached(priority: .userInitiated) { SSDP.search(timeout: 3) }.value
            let hadDevices = !devices.isEmpty
            for u in found { remember(u, save: false) }
            // A sleeping TV doesn't answer SSDP. The cache from the last time it was awake is enough to WoL + PowerOn.
            if found.isEmpty { restoreCachedDevices() }
            searching = false
            if devices.isEmpty {
                status = "No Roku TVs found. Make sure the Mac and the TV are on the same network, or add the TV by its IP address."
            } else if found.isEmpty && !hadDevices {
                status = "Showing the last TV this Mac saw. Press Power to wake it."
            }
        }
    }

    /// Adds a device by base URL and fills in its name. `save` keeps hand-added TVs across launches.
    func remember(_ base: URL, save: Bool) {
        if !devices.contains(where: { $0.id == base.absoluteString }) {
            var device = RokuDevice(base: base, name: base.host ?? "Roku", model: "", isTV: false)
            if let c = DeviceCache.find(base.absoluteString) {
                device.wifiMAC = c.wifiMAC
                device.ethernetMAC = c.ethernetMAC
                if !c.name.isEmpty { device.name = c.name }
                device.isTV = c.isTV
            }
            devices.append(device)
        }
        if save {
            var s = UserDefaults.standard.stringArray(forKey: Self.savedKey) ?? []
            if !s.contains(base.absoluteString) { s.append(base.absoluteString) }
            UserDefaults.standard.set(s, forKey: Self.savedKey)
        }
        if selectedID == nil { selectedID = base.absoluteString }
        Task {
            guard let info = try? await RokuClient(base: base).deviceInfo(),
                  let i = devices.firstIndex(where: { $0.id == base.absoluteString }) else { return }
            apply(info, at: i, base: base)
        }
    }

    /// Copies a successful device-info onto the row and remembers IP + MACs for the next time the TV is asleep.
    private func apply(_ info: DeviceInfo, at i: Int, base: URL) {
        devices[i].name = info.name
        devices[i].model = info.model
        devices[i].isTV = info.isTV
        if let w = info.wifiMAC { devices[i].wifiMAC = w }
        if let e = info.ethernetMAC { devices[i].ethernetMAC = e }
        guard let host = base.host else { return }
        DeviceCache.upsert(CachedDevice(base: base.absoluteString, host: host, wifiMAC: devices[i].wifiMAC, ethernetMAC: devices[i].ethernetMAC, name: info.name, isTV: info.isTV))
    }

    private func applyCachedMACs() {
        for c in DeviceCache.load() {
            guard let i = devices.firstIndex(where: { $0.id == c.base }) else { continue }
            if devices[i].wifiMAC == nil { devices[i].wifiMAC = c.wifiMAC }
            if devices[i].ethernetMAC == nil { devices[i].ethernetMAC = c.ethernetMAC }
            if devices[i].model.isEmpty && !c.name.isEmpty { devices[i].name = c.name }
            if c.isTV { devices[i].isTV = true }
        }
    }

    /// Puts cached TVs back in the list when discovery heard nothing. Does not hit the network (the TV is likely asleep).
    private func restoreCachedDevices() {
        for c in DeviceCache.load() {
            guard let u = URL(string: c.base) else { continue }
            if !devices.contains(where: { $0.id == c.base }) {
                devices.append(RokuDevice(base: u, name: c.name.isEmpty ? c.host : c.name, model: "", isTV: c.isTV, wifiMAC: c.wifiMAC, ethernetMAC: c.ethernetMAC))
            }
        }
        applyCachedMACs()
        if selectedID == nil { selectedID = DeviceCache.load().last?.base ?? devices.first?.id }
    }

    private func macs(for d: RokuDevice) -> [String] {
        let own = WakeOnLAN.uniqueMACs([d.wifiMAC, d.ethernetMAC].compactMap { $0 })
        if !own.isEmpty { return own }
        return DeviceCache.find(d.id)?.macs ?? []
    }

    /// Returns an error message, or nil when the address was added.
    func addByIP(_ raw: String) -> String? {
        guard var u = ECP.parseManualAddress(raw) else { return "That doesn't look like an IP address, like 192.168.1.20." }
        // Roku rejects a Host header that isn't an IP (DNS-rebinding protection): turn a name into its IPv4 address now
        if let h = u.host, !ECP.isIPv4(h) {
            guard let ip = Resolve.ipv4(h), var c = URLComponents(url: u, resolvingAgainstBaseURL: false) else {
                return "Couldn't find \(h) on the network. Use the TV's IP address (Settings > Network > About)."
            }
            c.host = ip
            u = c.url ?? u
        }
        remember(u, save: true)
        selectedID = u.absoluteString
        return nil
    }

    func forget(_ d: RokuDevice) {
        devices.removeAll { $0.id == d.id }
        var s = UserDefaults.standard.stringArray(forKey: Self.savedKey) ?? []
        s.removeAll { $0 == d.id }
        UserDefaults.standard.set(s, forKey: Self.savedKey)
        DeviceCache.remove(base: d.id)
        if selectedID == d.id { selectedID = devices.first?.id }
    }

    func loadApps() {
        apps = []
        guard let c = client else { return }
        Task {
            let list = (try? await c.apps()) ?? []
            if c.base == client?.base { apps = list }
        }
    }

    func iconURL(_ app: RokuApp) -> URL? { client?.iconURL(app.id) }

    // MARK: - Sending (one at a time, in order: a Roku drops characters sent in parallel)

    private func enqueue(_ op: @escaping @Sendable (RokuClient) async throws -> Void, refresh: Bool = false) {
        guard let c = client else {
            status = "Pick a TV first."
            return
        }
        let prev = sendChain
        sendChain = Task {
            await prev?.value
            do {
                try await op(c)
                forbidden = false
                localNetworkDenied = false
                status = nil
                if refresh { await refreshSelected() }
            } catch let e as RokuError {
                switch e {
                case .forbidden:
                    forbidden = true   // only a real HTTP 403 shows the "Control by mobile apps" hint
                    status = nil
                case .http(let code, _):
                    forbidden = false
                    status = "The TV answered HTTP \(code). Details below; use Copy diagnostics to send them to us."
                case .network:
                    forbidden = false
                    localNetworkDenied = e.looksLikeLocalNetworkDenied
                    status = localNetworkDenied
                        ? "macOS is blocking local network access for Roku Remote. Turn it on in System Settings > Privacy & Security > Local Network."
                        : "Couldn't reach \(selected?.name ?? "the TV"). Is it on and on this network?"
                }
            } catch {
                status = "Couldn't reach \(selected?.name ?? "the TV")."
            }
        }
    }

    /// Everything we'd want in a bug report: versions, the TV, and the last 40 requests with their real results.
    public func diagnosticsText() -> String {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
        let os = ProcessInfo.processInfo.operatingSystemVersionString
        let tv = selected.map { "\($0.name) · \($0.model) · \($0.base.absoluteString) · isTV=\($0.isTV)" } ?? "none"
        return (["Roku Remote \(v) on macOS \(os)", "TV: \(tv)", "Devices: \(devices.map { $0.base.absoluteString }.joined(separator: ", "))", "Requests (newest last):"] + history).joined(separator: "\n")
    }

    public func copyDiagnostics() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(diagnosticsText(), forType: .string)
    }

    func press(_ key: ECPKey) { enqueue { try await $0.press(key) } }

    /// The device to drive. Discovery often misses a sleeping TV; the cache from the last time it was awake still has its IP and MACs.
    private func targetDevice() -> RokuDevice? {
        if selected == nil { restoreCachedDevices() }
        return selected
    }

    /// Power. Wakes a sleeping TV (WoL to both MACs, then PowerOn retried for ~10 s). Turns it off when ECP says the screen is already on.
    func power() {
        guard let d = targetDevice() else {
            status = "Pick a TV first."
            return
        }
        let macs = macs(for: d)
        status = "Reaching \(d.name)…"
        enqueue({ try await $0.togglePower(macs: macs) }, refresh: true)
    }

    /// Always the wake sequence, including when the screen is already on (Power on in the Input menu).
    func wake() {
        guard let d = targetDevice() else {
            status = "Pick a TV first."
            return
        }
        let macs = macs(for: d)
        status = "Waking \(d.name)…"
        enqueue({ try await $0.retryPowerOn(macs: macs) }, refresh: true)
    }

    /// After a wake, names and channels come from a TV that wasn't answering a moment ago.
    private func refreshSelected() async {
        guard let base = selected?.base else { return }
        if let info = try? await RokuClient(base: base).deviceInfo(),
           let i = devices.firstIndex(where: { $0.id == base.absoluteString }) {
            apply(info, at: i, base: base)
        }
        loadApps()
    }

    func type(_ ch: Character) { enqueue { try await $0.type(ch) } }
    func type(_ text: String) { enqueue { try await $0.type(text) } }
    func launch(_ app: RokuApp) { enqueue { try await $0.launch(app.id) } }

    func pasteToTV() {
        guard let s = NSPasteboard.general.string(forType: .string), !s.isEmpty else { return }
        type(s)
    }

    // MARK: - Keyboard

    private func installKeyMonitor() {
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            return MainActor.assumeIsolated { self.handle(event) } ? nil : event
        }
    }

    /// True while a text field (like "Add by IP") has focus: then keys go to it, not the TV.
    private func editingText(_ e: NSEvent) -> Bool {
        guard let r = e.window?.firstResponder as? NSTextView else { return false }
        return r.isEditable
    }

    /// Returns true when the key was used for the TV.
    func handle(_ e: NSEvent) -> Bool {
        let flags = e.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let chars = e.charactersIgnoringModifiers?.lowercased() ?? ""
        if flags.contains(.command) {
            if chars == "k" { typeMode.toggle(); return true }
            if chars == "v" && (typeMode || !editingText(e)) { pasteToTV(); return true }
            return false
        }
        if flags.contains(.control) || flags.contains(.option) { return false }
        if editingText(e) && !typeMode { return false }
        if showAddByIP { return false }

        switch e.keyCode {
        case 123: press(.left); return true
        case 124: press(.right); return true
        case 125: press(.down); return true
        case 126: press(.up); return true
        case 36, 76: press(typeMode ? .enter : .select); return true
        case 53:
            if typeMode { typeMode = false } else { press(.back) }
            return true
        case 51: press(typeMode ? .backspace : .back); return true
        case 117: press(.backspace); return true
        default: break
        }

        if typeMode {
            guard let s = e.characters, !s.isEmpty else { return false }
            for ch in s where !ch.isNewline && ch.unicodeScalars.allSatisfy({ !CharacterSet.controlCharacters.contains($0) }) {
                type(ch)
            }
            return true
        }

        switch chars {
        case " ": press(.play)
        case "h": press(.home)
        case "i", "*": press(.info)
        case "s", "/": press(.search)
        case "r": press(.instantReplay)
        case ",", "[": press(.rev)
        case ".", "]": press(.fwd)
        case "=", "+": press(.volumeUp)
        case "-", "_": press(.volumeDown)
        case "m": press(.volumeMute)
        default: return false
        }
        return true
    }
}
