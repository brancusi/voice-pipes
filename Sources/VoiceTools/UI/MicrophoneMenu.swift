import VoicePipesCore
import SwiftUI

/// Both the menu bar tooltip and the panel show the app default at rest and the actual device during a take.
struct MicrophoneStatus: Equatable {
    enum Source: Equatable { case system, selected, fallback(String), recording, voiceover }
    let source: Source
    let name: String?

    @MainActor init(_ app: AppState) {
        if let session = app.voiceover {
            // The voiceover keeps its own input open during the countdown and review, too.
            source = session.phase == .recording ? .recording : .voiceover
            name = session.recorder.deviceName
        } else if let run = app.run, run.phase == .recording {
            source = .recording
            name = run.microphoneUnavailable ? nil : run.microphone
        } else if let training = app.trainingMicrophone {
            source = .recording
            name = training
        } else {
            let selection = app.store.input
            name = InputDevices.shared.resolved(selection)?.name
            if selection == AudioInputs.system { source = .system }
            else { source = name == selection ? .selected : .fallback(selection) }
        }
    }

    var detail: String {
        guard let name else { return "No microphone available" }
        switch source {
        case .system: return "System input · \(name)"
        case .selected: return "Microphone · \(name)"
        case .fallback(let input): return "Using \(name) while \(input) is disconnected"
        case .recording: return "Recording with \(name)"
        case .voiceover: return "Voiceover microphone · \(name)"
        }
    }
}

/// The current input stays visible while the list is open, even if a track uses its own mic.
struct MicrophoneButton: View {
    let mic: MicrophoneStatus
    let expanded: Bool
    let toggle: () -> Void
    @State private var hovered = false

    private var micColor: Color {
        if mic.name == nil { return Palette.orange }
        switch mic.source {
        case .fallback: return Palette.orange
        case .recording: return Palette.red
        default: return Palette.purple
        }
    }

    var body: some View {
        Button(action: toggle) {
            HStack(spacing: 4) {
                Image(systemName: mic.name == nil ? "mic.slash" : "mic.fill").foregroundStyle(micColor)
                if mic.name != nil {
                    switch mic.source {
                    case .recording: Text("REC").font(VPFont.label).foregroundStyle(Palette.red)
                    case .fallback: Text("Fallback ·").font(VPFont.micro).foregroundStyle(Palette.orange)
                    case .system: Text("System ·").foregroundStyle(Palette.fgMuted)
                    case .voiceover: Text("Voiceover ·").font(VPFont.micro).foregroundStyle(Palette.fgMuted)
                    case .selected: EmptyView()
                    }
                }
                Text(mic.name ?? "No microphone").truncationMode(.middle).foregroundStyle(Palette.fg)
                Image(systemName: expanded ? "chevron.up" : "chevron.down")
                    .font(.system(size: 9, weight: .semibold)).foregroundStyle(Palette.purple)
            }
            .font(VPFont.caption).lineLimit(1)
            .padding(.horizontal, 5).frame(height: 24)
            .background(RoundedRectangle(cornerRadius: 4).fill(hovered || expanded ? Palette.bg300 : .clear))
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(expanded ? Palette.line : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .accessibilityLabel("Microphone")
        .accessibilityValue(mic.detail)
        .accessibilityHint(expanded ? "Close microphone choices" : "Choose the default input for Voice Pipes")
        .help(mic.detail)
    }
}

/// A live, in-panel picker. Checking a mic commits it. Arrow navigation alone never changes the input.
struct MicrophoneDropdown: View {
    @Bindable var store: TrackStore
    let mic: MicrophoneStatus
    let dismiss: () -> Void
    private let inputs = InputDevices.shared
    @State private var highlighted: String?
    @FocusState private var focused: Bool

    private var choices: [String] {
        inputs.choices(including: store.input)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionLabel(mic.source == .recording ? "Input after recording" : "Microphone")
                .padding(.horizontal, 12).padding(.top, 12).padding(.bottom, 7)
            ScrollViewReader { reader in
                let names = choices
                Group {
                    if names.count > 7 {
                        // Keep the Mac's default in sight, even with a long list of audio interfaces.
                        VStack(spacing: 2) {
                            rows([AudioInputs.system])
                            ScrollView { rows(Array(names.dropFirst())) }.frame(height: 208)
                        }
                    } else {
                        rows(names)
                    }
                }
                .onChange(of: highlighted, initial: true) { _, name in
                    if let name, name != AudioInputs.system { reader.scrollTo(name) }
                }
                .onChange(of: store.input) { _, selected in highlighted = selected }
                .onChange(of: names) { _, names in
                    if let highlighted, !names.contains(highlighted) { self.highlighted = store.input }
                }
            }
            .padding(.horizontal, 5)
            Hairline().padding(.horizontal, 12).padding(.vertical, 8)
            VStack(alignment: .leading, spacing: 7) {
                SectionLabel("Keep microphone ready")
                VPSegmented(selection: $store.microphone, options: MicReadiness.allCases.map { ($0, $0.label) }, fill: true)
                    .accessibilityLabel("Keep microphone ready")
                Text(readinessNote).font(VPFont.caption).foregroundStyle(Palette.fgMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 12).padding(.bottom, 12)
        }
        .frame(maxWidth: .infinity)
        .background {
            RoundedRectangle(cornerRadius: 8).fill(Palette.bg200)
                .shadow(color: .black.opacity(0.20), radius: 10, y: 5)
        }
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Palette.line))
        .contentShape(Rectangle())
        .focusable()
        .focusEffectDisabled()
        .focused($focused)
        .onAppear { highlighted = store.input; focused = true }
        .onKeyPress(.upArrow) { move(-1); return .handled }
        .onKeyPress(.downArrow) { move(1); return .handled }
        .onKeyPress(.leftArrow) { changeReadiness(-1); return .handled }
        .onKeyPress(.rightArrow) { changeReadiness(1); return .handled }
        .onKeyPress(keys: [.return, .space]) { _ in choose(highlighted ?? store.input); return .handled }
        .onKeyPress(.escape) { dismiss(); return .handled }
        .onKeyPress(characters: .alphanumerics) { key in
            guard key.modifiers.intersection([.command, .control, .option]).isEmpty else { return .ignored }
            let names = choices
            let start = (names.firstIndex(of: highlighted ?? store.input) ?? 0) + 1
            let ordered = names[start...] + names[..<start]
            guard let name = ordered.first(where: { $0.lowercased().hasPrefix(key.characters.lowercased()) }) else { return .ignored }
            highlighted = name
            return .handled
        }
    }

    private var readinessNote: String {
        if inputs.resolved(store.input)?.bluetooth == true { return "Bluetooth mics open only for a take." }
        switch store.microphone {
        case .always: return "Instant start. macOS shows its mic icon."
        case .afterUse: return "Stays open for 5 minutes after each take."
        case .off: return "Opens when you record, with a short delay."
        }
    }

    private func rows(_ names: [String]) -> some View {
        VStack(spacing: 2) {
            ForEach(names, id: \.self) { name in
                let system = name == AudioInputs.system
                let absent = inputs.disconnected(name)
                let bluetooth = inputs.devices.first { $0.name == name }?.bluetooth == true
                let selected = store.input == name
                let active = highlighted == name
                Button { choose(name) } label: {
                    HStack(spacing: 9) {
                        Image(systemName: system ? "desktopcomputer" : absent ? "mic.slash" : bluetooth ? "headphones" : "mic")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(absent ? Palette.orange : selected ? Palette.purple : Palette.fgMuted)
                            .frame(width: 17)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(system ? "System default" : name)
                                .font(selected ? VPFont.bodyStrong : VPFont.body)
                                .foregroundStyle(Palette.fg).truncationMode(.middle)
                            if system {
                                Text(inputs.system?.name ?? "No microphone connected")
                                    .font(VPFont.caption).foregroundStyle(Palette.fgMuted).truncationMode(.middle)
                            }
                        }
                        Spacer(minLength: 0)
                        if absent || bluetooth {
                            Text(absent ? "Offline" : "Bluetooth")
                                .font(VPFont.caption).foregroundStyle(absent ? Palette.orange : Palette.fgMuted)
                                .fixedSize()
                        }
                        if selected {
                            Image(systemName: "checkmark").font(.system(size: 12, weight: .bold))
                                .foregroundStyle(Palette.purple).accessibilityHidden(true)
                        }
                    }
                    .lineLimit(1)
                    .padding(.horizontal, 9)
                    .frame(height: system ? 45 : 33)
                    .background(RoundedRectangle(cornerRadius: 4)
                        .fill(selected ? Palette.purple.opacity(0.14) : active ? Palette.bg300 : .clear))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { inside in
                    if inside { highlighted = name } else if active { highlighted = nil }
                }
                .accessibilityLabel(inputs.label(name))
                .accessibilityAddTraits(selected ? .isSelected : [])
                .help(inputs.label(name))
            }
        }
    }

    private func move(_ delta: Int) {
        let names = choices
        let index = names.firstIndex(of: highlighted ?? store.input) ?? 0
        highlighted = names[(index + delta + names.count) % names.count]
    }

    private func choose(_ name: String) {
        guard choices.contains(name) else { return }
        if store.input != name { store.input = name }
        dismiss()
    }

    private func changeReadiness(_ delta: Int) {
        let values = MicReadiness.allCases
        guard let index = values.firstIndex(of: store.microphone) else { return }
        store.microphone = values[(index + delta + values.count) % values.count]
    }
}
