import AppKit
import SwiftUI
import RokuKit
import RokuRemoteUI

// Renders the app's screens to PNGs with ImageRenderer, so the UI can be reviewed on a Mac with no desktop session.
// Usage: RokuRemoteSnapshots <output dir>. AppKit-backed controls (pickers, menus, text fields) may render as
// placeholders here; the layout, buttons, text and colors are what this is for.

@MainActor
func render<V: View>(_ view: V, width: CGFloat, scheme: ColorScheme, name: String, dir: URL) {
    let content = view
        .frame(width: width)
        .padding(20)
        .background(scheme == .dark ? Color(nsColor: NSColor(white: 0.13, alpha: 1)) : Color(nsColor: NSColor(white: 0.97, alpha: 1)))
        .environment(\.colorScheme, scheme)
    let r = ImageRenderer(content: content)
    r.scale = 2
    guard let cg = r.cgImage else { print("FAILED \(name)"); return }
    let rep = NSBitmapImageRep(cgImage: cg)
    guard let png = rep.representation(using: .png, properties: [:]) else { print("FAILED \(name)"); return }
    let url = dir.appendingPathComponent("\(name)-\(scheme == .dark ? "dark" : "light").png")
    try? png.write(to: url)
    print("wrote \(url.path) \(cg.width)x\(cg.height)")
}

@MainActor
func model(devices: Bool = true, forbidden: Bool = false, typing: Bool = false, searching: Bool = false, status: String? = nil) -> RemoteModel {
    let m = RemoteModel()
    if devices {
        let tv = RokuDevice(base: URL(string: "http://192.168.1.20:8060/")!, name: "Living Room TV", model: "TCL 55S455", isTV: true)
        let stick = RokuDevice(base: URL(string: "http://192.168.1.31:8060/")!, name: "Bedroom", model: "Roku Streaming Stick 4K", isTV: false)
        m.devices = [tv, stick]
        m.selectedID = tv.id
        m.apps = [RokuApp(id: "12", name: "Netflix"), RokuApp(id: "837", name: "YouTube"), RokuApp(id: "2285", name: "Hulu"),
                  RokuApp(id: "13", name: "Prime Video"), RokuApp(id: "291097", name: "Disney+"), RokuApp(id: "2213", name: "Roku Media Player")]
    }
    m.forbidden = forbidden
    m.typeMode = typing
    m.searching = searching
    m.status = status
    return m
}

UserDefaults.standard.set(false, forKey: "setupCardDone")
let dir = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? "snapshots")
try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

MainActor.assumeIsolated {
    for scheme in [ColorScheme.light, .dark] {
        render(RemoteScreen().environmentObject(model()), width: 400, scheme: scheme, name: "remote", dir: dir)
        render(RemoteScreen().environmentObject(model(typing: true)), width: 400, scheme: scheme, name: "typing", dir: dir)
        render(RemoteScreen().environmentObject(model(forbidden: true)), width: 400, scheme: scheme, name: "forbidden", dir: dir)
        render(RemoteScreen().environmentObject(model(devices: false, searching: true)), width: 400, scheme: scheme, name: "searching", dir: dir)
        render(RemoteScreen().environmentObject(model(devices: false, status: "No Roku TVs found. Make sure the Mac and the TV are on the same network, or add the TV by its IP address.")), width: 400, scheme: scheme, name: "none-found", dir: dir)
        render(MenuBarRemote().environmentObject(model()), width: 300, scheme: scheme, name: "menubar", dir: dir)
        let r = model(); r.devices = r.devices.map { var d = $0; d.isTV = false; return d }   // no Input menu (an AppKit control) in the README shot
        render(ReadmeRemote().environmentObject(r), width: 400, scheme: scheme, name: "readme-remote", dir: dir)
        let t = model(typing: true); t.devices = t.devices.map { var d = $0; d.isTV = false; return d }
        render(TypeModeBar_Readme(model: t), width: 400, scheme: scheme, name: "readme-typing", dir: dir)
    }
}

struct TypeModeBar_Readme: View {
    let model: RemoteModel
    var body: some View { ReadmeRemote().environmentObject(model) }
}
