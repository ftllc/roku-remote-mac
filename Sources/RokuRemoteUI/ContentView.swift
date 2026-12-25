import SwiftUI
import RokuKit

public struct ContentView: View {
    @EnvironmentObject var model: RemoteModel
    public init() {}

    public var body: some View {
        ScrollView { RemoteScreen().padding(20) }
            .sheet(isPresented: $model.showAddByIP) { AddByIPSheet().environmentObject(model) }
    }
}

/// The whole remote, without the scroll view (the snapshot tool renders this directly).
public struct RemoteScreen: View {
    @EnvironmentObject var model: RemoteModel
    @AppStorage("setupCardDone") private var setupDone = false
    public init() {}

    public var body: some View {
        VStack(spacing: 18) {
            DeviceBar()
            if !setupDone { SetupCard(done: $setupDone) }
            if model.forbidden { ForbiddenHint() }
            if let s = model.status { StatusLine(text: s) }
            if model.devices.isEmpty {
                EmptyState()
            } else {
                RemotePad()
                TypeModeBar()
                if !model.apps.isEmpty { ChannelGrid() }
                ShortcutHints()
            }
            DiagnosticsLine()
        }
    }
}

// MARK: - Device picker

public struct ReadmeRemote: View {
    @EnvironmentObject var model: RemoteModel
    public init() {}
    public var body: some View { VStack(spacing: 18) { RemotePad(); TypeModeBar(); ShortcutHints() } }
}

struct DeviceBar: View {
    @EnvironmentObject var model: RemoteModel

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "tv").foregroundStyle(.secondary).accessibilityHidden(true)
            if model.devices.isEmpty {
                Text(model.searching ? "Looking for TVs…" : "No TV selected").foregroundStyle(.secondary)
            } else {
                Picker("TV", selection: $model.selectedID) {
                    ForEach(model.devices) { d in
                        Text(d.model.isEmpty ? d.name : "\(d.name) · \(d.model)").tag(Optional(d.id))
                    }
                }
                .labelsHidden()
                .accessibilityLabel("TV")
            }
            Spacer(minLength: 4)
            if model.searching { ProgressView().controlSize(.small).accessibilityLabel("Searching") }
            Button { model.discover() } label: { Image(systemName: "arrow.clockwise") }
                .help("Find TVs (⌘R)")
                .accessibilityLabel("Find TVs")
                .disabled(model.searching)
            Button { model.showAddByIP = true } label: { Image(systemName: "plus") }
                .help("Add a TV by IP address")
                .accessibilityLabel("Add a TV by IP address")
            if let d = model.selected {
                Menu {
                    Button("Forget \(d.name)", role: .destructive) { model.forget(d) }
                } label: { Image(systemName: "ellipsis.circle") }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    .accessibilityLabel("More")
            }
        }
    }
}

/// First run: the one TV setting Roku Remote needs (it is required, not optional).
struct SetupCard: View {
    @Binding var done: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("One setting on your Roku first", systemImage: "gearshape.2").font(.headline)
            Text("Roku only takes commands from apps like this one when **Control by mobile apps** is on. On the TV, using its own remote:")
                .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 4) {
                Text("1. Press **Home**, then open **Settings**")
                Text("2. **System** → **Advanced system settings**")
                Text("3. **Control by mobile apps** → **Network access**")
                Text("4. Choose **Default** (or **Permissive** if Default doesn't work)")
            }
            .font(.callout)
            Text("Without it, the TV is found but ignores the buttons.").font(.callout).foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button("Done, it's on") { done = true }.buttonStyle(.borderedProminent)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.accentColor.opacity(0.10)))
        .accessibilityElement(children: .contain)
    }
}

struct ForbiddenHint: View {
    var body: some View {
        Label {
            Text("The TV refused the command (HTTP 403). Turn on **Control by mobile apps**: on the TV, Home → Settings → System → Advanced system settings → Control by mobile apps → Network access → Default (or Permissive).")
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
        }
        .font(.callout)
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
    }
}

struct DiagnosticsLine: View {
    @EnvironmentObject var model: RemoteModel
    var body: some View {
        if let x = model.lastExchange {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Last request").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    Spacer()
                    Button("Copy diagnostics") { model.copyDiagnostics() }
                        .buttonStyle(.link)
                        .font(.caption)
                        .help("Copies the app and macOS versions, the TV, and the last 40 requests with the TV's real answers")
                }
                Text(x)
                    .font(.caption.monospaced())
                    .foregroundStyle(model.lastFailed ? Color.red : Color.secondary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel("Last request: \(x)")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color.primary.opacity(0.04)))
        }
    }
}

struct StatusLine: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
    }
}

struct EmptyState: View {
    @EnvironmentObject var model: RemoteModel
    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "dot.radiowaves.left.and.right")
                .font(.system(size: 40))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text(model.searching ? "Looking for Roku TVs on your network…" : "No Roku TVs found yet")
                .font(.headline)
            Text("The Mac and the TV need to be on the same Wi-Fi or network, and the TV needs **Control by mobile apps** on (Settings → System → Advanced system settings → Control by mobile apps → Network access → Default). You can also add a TV by its IP address: Settings → Network → About.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Search Again") { model.discover() }.disabled(model.searching)
                Button("Add by IP Address…") { model.showAddByIP = true }.buttonStyle(.borderedProminent)
            }
        }
        .padding(.vertical, 40)
    }
}

struct AddByIPSheet: View {
    @EnvironmentObject var model: RemoteModel
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Add a TV by IP address").font(.headline)
            Text("On the TV: Settings > Network > About shows the IP address.")
                .font(.callout).foregroundStyle(.secondary)
            TextField("192.168.1.20", text: $text)
                .textFieldStyle(.roundedBorder)
                .accessibilityLabel("IP address")
                .onSubmit(add)
            if let error { Text(error).font(.callout).foregroundStyle(.red) }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Add", action: add).keyboardShortcut(.defaultAction).disabled(text.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 360)
    }

    private func add() {
        if let e = model.addByIP(text) { error = e } else { dismiss() }
    }
}
