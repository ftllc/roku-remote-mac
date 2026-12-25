import AppKit
import SwiftUI
import RokuKit

public struct RokuDevice: Identifiable, Hashable {
    public var id: String { base.absoluteString }
    public let base: URL
    public var name: String
    public var model: String
    public var isTV: Bool
    public init(base: URL, name: String, model: String, isTV: Bool) { self.base = base; self.name = name; self.model = model; self.isTV = isTV }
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
        let saved = UserDefaults.standard.stringArray(forKey: Self.savedKey) ?? []
        let last = UserDefaults.standard.string(forKey: Self.lastKey)
        for s in Set(saved + [last].compactMap { $0 }) {
            if let u = URL(string: s) { remember(u, save: false) }
        }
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
            for u in found { remember(u, save: false) }
            searching = false
            if devices.isEmpty { status = "No Roku TVs found. Make sure the Mac and the TV are on the same network, or add the TV by its IP address." }
        }
    }

    /// Adds a device by base URL and fills in its name. `save` keeps hand-added TVs across launches.
    func remember(_ base: URL, save: Bool) {
        if !devices.contains(where: { $0.id == base.absoluteString }) {
            devices.append(RokuDevice(base: base, name: base.host ?? "Roku", model: "", isTV: false))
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
            devices[i].name = info.name
            devices[i].model = info.model
            devices[i].isTV = info.isTV
        }
    }

    /// Returns an error message, or nil when the address was added.
    func addByIP(_ raw: String) -> String? {
        guard let u = ECP.parseManualAddress(raw) else { return "That doesn't look like an IP address, like 192.168.1.20." }
        remember(u, save: true)
        selectedID = u.absoluteString
        return nil
    }

    func forget(_ d: RokuDevice) {
        devices.removeAll { $0.id == d.id }
        var s = UserDefaults.standard.stringArray(forKey: Self.savedKey) ?? []
        s.removeAll { $0 == d.id }
        UserDefaults.standard.set(s, forKey: Self.savedKey)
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

    private func enqueue(_ op: @escaping @Sendable (RokuClient) async throws -> Void) {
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
                status = nil
            } catch RokuError.forbidden {
                forbidden = true
            } catch {
                status = "Couldn't reach \(selected?.name ?? "the TV"). Is it on and on this network?"
            }
        }
    }

    func press(_ key: ECPKey) { enqueue { try await $0.press(key) } }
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
