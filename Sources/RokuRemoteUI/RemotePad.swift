import SwiftUI
import RokuKit

/// One remote button: a 44pt+ target, an SF Symbol, an accessible name and a tooltip.
struct KeyButton: View {
    @EnvironmentObject var model: RemoteModel
    let key: ECPKey
    let symbol: String
    var shortcut: String? = nil
    var size: CGFloat = 48

    var body: some View {
        Button { model.press(key) } label: {
            Image(systemName: symbol)
                .font(.system(size: size * 0.38, weight: .medium))
                .frame(width: size, height: size)
                .contentShape(Rectangle())
        }
        .buttonStyle(RemoteButtonStyle())
        .help(shortcut.map { "\(key.label) (\($0))" } ?? key.label)
        .accessibilityLabel(key.label)
    }
}

/// Power wakes a sleeping TV (WoL + PowerOn). It is not a raw PowerOff: that key is ignored while the TV is asleep.
struct PowerButton: View {
    @EnvironmentObject var model: RemoteModel
    var size: CGFloat = 48

    var body: some View {
        Button { model.power() } label: {
            Image(systemName: "power")
                .font(.system(size: size * 0.38, weight: .medium))
                .frame(width: size, height: size)
                .contentShape(Rectangle())
        }
        .buttonStyle(RemoteButtonStyle())
        .help("Power")
        .accessibilityLabel("Power")
    }
}

struct RemoteButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.primary)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(configuration.isPressed ? Color.accentColor.opacity(0.35) : Color.primary.opacity(0.07))
            )
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.primary.opacity(0.12)))
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
    }
}

struct RemotePad: View {
    @EnvironmentObject var model: RemoteModel

    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 12) {
                PowerButton()
                Spacer()
                KeyButton(key: .back, symbol: "arrow.uturn.backward", shortcut: "Esc")
                KeyButton(key: .home, symbol: "house", shortcut: "H")
            }
            DPad()
            HStack(spacing: 12) {
                KeyButton(key: .instantReplay, symbol: "gobackward", shortcut: "R")
                KeyButton(key: .info, symbol: "asterisk", shortcut: "I")
                KeyButton(key: .search, symbol: "magnifyingglass", shortcut: "S")
            }
            HStack(spacing: 12) {
                KeyButton(key: .rev, symbol: "backward.fill", shortcut: ",")
                KeyButton(key: .play, symbol: "playpause.fill", shortcut: "Space", size: 56)
                KeyButton(key: .fwd, symbol: "forward.fill", shortcut: ".")
            }
            HStack(spacing: 12) {
                KeyButton(key: .volumeDown, symbol: "speaker.minus", shortcut: "−")
                KeyButton(key: .volumeMute, symbol: "speaker.slash", shortcut: "M")
                KeyButton(key: .volumeUp, symbol: "speaker.plus", shortcut: "+")
                if model.selected?.isTV ?? false {
                    Menu {
                        ForEach([ECPKey.inputHDMI1, .inputHDMI2, .inputHDMI3, .inputHDMI4, .inputTuner], id: \.self) { k in
                            Button(k.label) { model.press(k) }
                        }
                        Divider()
                        Button(ECPKey.powerOn.label) { model.wake() }
                        Button(ECPKey.powerOff.label) { model.press(.powerOff) }
                    } label: {
                        Label("Input", systemImage: "rectangle.connected.to.line.below")
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    .frame(minHeight: 44)
                    .help("Switch input")
                    .accessibilityLabel("Switch input")
                }
            }
        }
    }
}

struct DPad: View {
    var body: some View {
        Grid(horizontalSpacing: 8, verticalSpacing: 8) {
            GridRow {
                Color.clear.frame(width: 64, height: 64)
                KeyButton(key: .up, symbol: "chevron.up", shortcut: "↑", size: 64)
                Color.clear.frame(width: 64, height: 64)
            }
            GridRow {
                KeyButton(key: .left, symbol: "chevron.left", shortcut: "←", size: 64)
                KeyButton(key: .select, symbol: "circle.fill", shortcut: "Return", size: 64)
                KeyButton(key: .right, symbol: "chevron.right", shortcut: "→", size: 64)
            }
            GridRow {
                Color.clear.frame(width: 64, height: 64)
                KeyButton(key: .down, symbol: "chevron.down", shortcut: "↓", size: 64)
                Color.clear.frame(width: 64, height: 64)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Direction pad")
    }
}

struct TypeModeBar: View {
    @EnvironmentObject var model: RemoteModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button { model.typeMode.toggle() } label: {
                HStack(spacing: 10) {
                    Image(systemName: model.typeMode ? "keyboard.fill" : "keyboard")
                    Text(model.typeMode ? "Typing on the TV" : "Type on the TV").fontWeight(.semibold)
                    Spacer()
                    Text("⌘K").font(.callout.monospaced()).opacity(0.7)
                }
                .padding(.horizontal, 14)
                .frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(model.typeMode ? Color.white : Color.primary)
                .background(RoundedRectangle(cornerRadius: 10).fill(model.typeMode ? Color.accentColor : Color.primary.opacity(0.07)))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Type on the TV")
            .accessibilityValue(model.typeMode ? "On" : "Off")
            .accessibilityHint("When on, everything you type goes to the TV")
            Text(model.typeMode
                 ? "Everything you type goes to the TV. Delete erases, Return enters, ⌘V pastes, Esc stops."
                 : "Open a search or sign-in box on the TV, then turn this on and type.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct ChannelGrid: View {
    @EnvironmentObject var model: RemoteModel
    @State private var open = true

    var body: some View {
        DisclosureGroup("Channels", isExpanded: $open) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 88), spacing: 10)], spacing: 10) {
                ForEach(model.apps) { app in
                    Button { model.launch(app) } label: {
                        VStack(spacing: 4) {
                            AsyncImage(url: model.iconURL(app)) { img in
                                img.resizable().aspectRatio(contentMode: .fit)
                            } placeholder: {
                                RoundedRectangle(cornerRadius: 6).fill(Color.primary.opacity(0.08))
                            }
                            .frame(width: 88, height: 66)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                            Text(app.name).font(.caption).lineLimit(1)
                        }
                    }
                    .buttonStyle(.plain)
                    .help("Open \(app.name)")
                    .accessibilityLabel("Open \(app.name)")
                }
            }
            .padding(.top, 8)
        }
    }
}

struct ShortcutHints: View {
    private let rows: [(String, String)] = [
        ("← ↑ → ↓", "Move"), ("Return", "OK"), ("Esc or Delete", "Back"), ("Space", "Play / pause"),
        ("H", "Home"), ("I", "Options"), ("S", "Search"), ("R", "Instant replay"),
        (", or .", "Rewind / fast-forward"), ("+  −  M", "Volume up / down / mute"),
        ("⌘K", "Type on the TV"), ("⌘V", "Paste text to the TV"), ("⌘R", "Find TVs"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Keyboard shortcuts").font(.headline)
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 6) {
                ForEach(rows, id: \.0) { key, action in
                    GridRow {
                        Text(key).font(.callout.weight(.semibold)).foregroundStyle(.primary)
                        Text(action).font(.callout).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The compact remote in the menu bar.
public struct MenuBarRemote: View {
    @EnvironmentObject var model: RemoteModel
    public init() {}

    public var body: some View {
        VStack(spacing: 10) {
            Text(model.selected?.name ?? "No TV selected").font(.headline)
            DPad()
            HStack(spacing: 8) {
                PowerButton(size: 40)
                KeyButton(key: .back, symbol: "arrow.uturn.backward", size: 40)
                KeyButton(key: .home, symbol: "house", size: 40)
                KeyButton(key: .play, symbol: "playpause.fill", size: 40)
                KeyButton(key: .volumeDown, symbol: "speaker.minus", size: 40)
                KeyButton(key: .volumeUp, symbol: "speaker.plus", size: 40)
            }
            if model.forbidden {
                Text("The TV is blocking remote control. Open the main window for the fix.").font(.caption).foregroundStyle(.orange)
            }
        }
        .padding(14)
    }
}
