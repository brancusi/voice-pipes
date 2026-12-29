import VoicePipesCore
import SwiftUI

private struct AppInputKey: EnvironmentKey {
    static let defaultValue = AudioInputs.system
}

extension EnvironmentValues {
    /// The app's mic ([settings] input), for "App default (…)" in a track's Microphone block.
    var appInput: String {
        get { self[AppInputKey.self] }
        set { self[AppInputKey.self] = newValue }
    }
}

/// One live list for the menu, Setup and the track editor. Reading it never opens a microphone.
@MainActor @Observable
final class InputDevices {
    static let shared = InputDevices()
    private(set) var devices: [AudioInputs.Device] = []
    private(set) var system: AudioInputs.Device?
    @ObservationIgnored private var observer: AudioInputs.Observer?

    private init() {
        observer = AudioInputs.Observer { [weak self] in self?.refresh() }
        refresh()
    }

    func refresh() {
        // The config identifies mics by name. Match AudioInputs.resolve's first device with that name.
        var names: Set<String> = [AudioInputs.system]
        devices = AudioInputs.all().filter { names.insert($0.name).inserted }
        system = AudioInputs.systemDevice()
    }

    func disconnected(_ input: String) -> Bool {
        input != AudioInputs.system && !devices.contains { $0.name == input }
    }

    /// The saved choice is still useful when unplugged. The system input takes over until it returns.
    func choices(including selection: String?) -> [String] {
        var choices = [AudioInputs.system] + devices.map(\.name)
        if let selection, disconnected(selection) { choices.append(selection) }
        return choices
    }

    func resolved(_ input: String) -> AudioInputs.Device? {
        devices.first { $0.name == input } ?? system
    }

    func label(_ input: String) -> String {
        if input == AudioInputs.system { return system.map { "System (\($0.name))" } ?? "System" }
        return disconnected(input) ? "\(input) (not connected)" : input
    }
}

/// Picks a mic: the system's input or one by name. With `appDefault`, a first option "App default" (nil) follows
/// Setup → Microphone. A mic that's named but not connected stays listed (and records from the system's meanwhile).
struct InputPicker: View {
    @Binding var selection: String?
    /// The app's input, nil when this picker sets it in Setup.
    var appDefault: String?
    private let inputs = InputDevices.shared

    static func forApp(_ store: TrackStore) -> Self {
        InputPicker(selection: Binding { store.input } set: { store.input = $0 ?? AudioInputs.system })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Picker("Input", selection: $selection) {
                if let appDefault {
                    Text("App default · \(inputs.label(appDefault))").tag(String?.none)
                }
                ForEach(inputs.choices(including: selection), id: \.self) { name in
                    let bluetooth = inputs.devices.first { $0.name == name }?.bluetooth == true
                    Text(inputs.label(name) + (bluetooth ? " · Bluetooth" : "")).tag(String?.some(name))
                }
            }
            .labelsHidden().frame(maxWidth: 320)
            .onAppear { inputs.refresh() }
            if let note { Text(note).font(VPFont.caption).foregroundStyle(Palette.fgMuted).fixedSize(horizontal: false, vertical: true) }
        }
    }

    /// What's worth knowing about the mic this resolves to.
    private var note: String? {
        let input = selection ?? appDefault ?? AudioInputs.system
        if inputs.disconnected(input) {
            return inputs.system.map { "Voice Pipes uses \($0.name) while \(input) is disconnected." } ?? "No microphone connected."
        }
        if inputs.resolved(input)?.bluetooth == true {
            return "Bluetooth: not kept ready (it would put the headset in call mode), so a take starts a moment after you press."
        }
        return nil
    }
}
