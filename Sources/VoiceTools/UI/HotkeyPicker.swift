import AppKit
import SwiftUI

/// Edit the same trigger the setup guide will ask the person to try. A customized track may
/// have several bindings, and its first one may be unavailable.
struct HotkeyPicker: View {
    let app: AppState
    let trackID: Track.ID
    let triggerID: Trigger.ID?
    @State private var recording = false
    @State private var monitor: Any?
    @State private var problem: String?

    private var track: Track? { app.store.tracks.first { $0.id == trackID } }
    private var trigger: Trigger? {
        guard let track else { return nil }
        return track.triggers.first { $0.id == triggerID } ?? track.triggers.first
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                if recording {
                    Text("Press your new shortcut…")
                        .font(VPFont.bodyStrong).foregroundStyle(Palette.pink)
                        .padding(.horizontal, 16).frame(height: 48)
                        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Palette.pink, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])))
                } else if let trigger {
                    HStack(spacing: 8) {
                        ForEach(Array(trigger.combo.parts.enumerated()), id: \.offset) { _, part in BigKeycap(text: part) }
                    }
                    .accessibilityElement(children: .ignore).accessibilityLabel(trigger.combo.spokenName)
                } else {
                    Text("No shortcut assigned").font(VPFont.bodyStrong).frame(height: 48)
                }
                Spacer(minLength: 12)
                Button(recording ? "Cancel" : "Change…") { recording ? stop() : start() }
                    .buttonStyle(.vpSecondary).disabled(!recording && (app.hotkeysSuspended || app.run?.phase == .recording))
            }
            if let trigger, !recording {
                VPSegmented(selection: Binding { trigger.mode } set: { mode in
                    guard let i = app.store.tracks.firstIndex(where: { $0.id == trackID }),
                          let j = app.store.tracks[i].triggers.firstIndex(where: { $0.id == trigger.id }) else { return }
                    app.store.tracks[i].triggers[j].mode = mode
                }, options: [Trigger.Mode.hold, .toggle, .once].map { ($0, $0.label) })
            }
            if let error = problem ?? (recording ? nil : warning) {
                Text(error).font(VPFont.caption).foregroundStyle(Palette.orange)
            } else {
                Text(instruction).font(VPFont.caption).foregroundStyle(Palette.fgMuted)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .onDisappear(perform: stop)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in
            if recording { stop() }
        }
    }

    private var instruction: String {
        if recording { return "Include a modifier key or use an F key. Press Esc to cancel." }
        switch trigger?.mode {
        case .hold: return "Hold the shortcut while you speak. Release to paste."
        case .toggle: return "Press once to start speaking. Press again to paste."
        case .once: return "Press once and speak. Pause to paste."
        case nil: return "Click Change to set a shortcut."
        }
    }

    private var warning: String? {
        guard let combo = trigger?.combo else { return nil }
        if app.store.conflicts.contains(combo) { return "This shortcut is already in use. Choose another one." }
        if app.unavailableCombos.contains(combo) { return "Another app uses this shortcut. Choose another one." }
        return nil
    }

    private func start() {
        guard !app.hotkeysSuspended, let window = NSApp.keyWindow else { return }
        problem = nil
        recording = true
        let editing = trigger?.id
        app.hotkeysSuspended = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak window] event in
            guard let window, window.isKeyWindow, event.window === window else { return event }
            guard !event.isARepeat else { return nil }
            let combo = KeyCombo(key: .init(code: UInt32(event.keyCode)), modifiers: .init(event.modifierFlags))
            if combo.key == .escape && combo.modifiers.isEmpty { stop(); return nil }
            problem = app.setDictationShortcut(combo, trackID: trackID, triggerID: editing)
            if problem == nil { stop() }
            return nil
        }
        if monitor == nil {
            stop()
            problem = "Couldn’t read the shortcut. Click Change to try again."
        }
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        if recording { app.hotkeysSuspended = false }
        recording = false
        problem = nil
    }
}

extension AppState {
    /// While the recorder has released our global bindings, test the new one with Carbon before
    /// replacing a working shortcut. Don't write anything for a rejected or cancelled attempt.
    func setDictationShortcut(_ combo: KeyCombo, trackID: Track.ID, triggerID: Trigger.ID?) -> String? {
        guard !combo.modifiers.isEmpty || combo.isUsableAlone else {
            return "Add ⌘, ⌥, ⌃ or ⇧, or use an F key so you can still type normally."
        }
        guard hotkeysSuspended, let i = store.tracks.firstIndex(where: { $0.id == trackID }),
              store.tracks[i].enabled, DictationSetup.isLocalDictation(store.tracks[i]),
              !store.issues.contains(where: { $0.severity == .error }) else {
            return "Your settings changed. Cancel and try again."
        }
        for track in store.tracks where track.enabled {
            if track.triggers.contains(where: { $0.combo == combo && ($0.id != triggerID || track.id != trackID) }) {
                return "“\(track.name)” already uses this shortcut. Try another."
            }
        }
        guard let test = hotkeys.add(combo, { _ in }) else { return "Another app uses this shortcut. Try another." }
        hotkeys.remove(test)
        if let triggerID, let j = store.tracks[i].triggers.firstIndex(where: { $0.id == triggerID }) {
            store.tracks[i].triggers[j].combo = combo
        } else if triggerID == nil, store.tracks[i].triggers.isEmpty {
            store.tracks[i].triggers.append(Trigger(combo: combo, mode: .hold))
        } else {
            return "Your settings changed. Cancel and try again."
        }
        return nil
    }
}

/// One key, large: what to press, readable at a glance.
struct BigKeycap: View {
    let text: String

    private static let names = ["⌃": "control", "⌥": "option", "⇧": "shift", "⌘": "command"]

    var body: some View {
        VStack(spacing: 1) {
            Text(text).font(.system(size: 24, weight: .bold, design: .monospaced)).foregroundStyle(Palette.fg)
            // A modifier's name under its symbol, as printed on Mac keyboards.
            if let name = Self.names[text] {
                Text(name).font(.system(size: 10, weight: .medium, design: .monospaced)).foregroundStyle(Palette.fgMuted)
            }
        }
            .padding(.horizontal, 12).frame(minWidth: 48, minHeight: 48)
            .background(RoundedRectangle(cornerRadius: 4).fill(Palette.bg300))
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Palette.line, lineWidth: 1))
            .overlay(alignment: .bottom) { Rectangle().fill(Palette.line).frame(height: 3).padding(.horizontal, 1).padding(.bottom, 1) }
            .fixedSize()
    }
}
