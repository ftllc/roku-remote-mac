import SwiftUI
import RokuKit
import RokuRemoteUI

@main
struct RokuRemoteApp: App {
    @StateObject private var model = RemoteModel()
    @AppStorage("showInMenuBar") private var showInMenuBar = true

    var body: some Scene {
        WindowGroup("Roku Remote") {
            ContentView()
                .environmentObject(model)
                .frame(minWidth: 400, idealWidth: 420, minHeight: 680)
                .onAppear { model.start() }
        }
        .windowResizability(.contentMinSize)
        .commands {
            CommandMenu("Remote") {
                Button("Find TVs") { model.discover() }
                    .keyboardShortcut("r", modifiers: .command)
                Button("Add TV by IP Address…") { model.showAddByIP = true }
                    .keyboardShortcut("n", modifiers: [.command, .shift])
                Divider()
                Toggle("Show in Menu Bar", isOn: $showInMenuBar)
            }
        }

        MenuBarExtra("Roku Remote", systemImage: "appletvremote.gen4", isInserted: $showInMenuBar) {
            MenuBarRemote()
                .environmentObject(model)
                .onAppear { model.start() }
        }
        .menuBarExtraStyle(.window)
    }
}
