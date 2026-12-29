import VoicePipesCore
import AppKit
@preconcurrency import AVFoundation
import Combine
import SwiftUI

enum Onboarding {
    static let doneKey = "onboarding.done.v1"
    // Set only by a fresh launch. An existing setup never needs to reconfirm a saved shortcut.
    static let shortcutKey = "onboarding.shortcutPending.v1"
    static var shortcutPending: Bool {
        get { UserDefaults.standard.bool(forKey: shortcutKey) }
        set { UserDefaults.standard.set(newValue, forKey: shortcutKey) }
    }

    static func shouldShow(freshInstall: Bool) -> Bool {
        if freshInstall { return true }
        guard !UserDefaults.standard.bool(forKey: doneKey) else { return false }
        return shortcutPending || !AXIsProcessTrusted() || AVCaptureDevice.authorizationStatus(for: .audio) != .authorized
    }

    static func markDone() { UserDefaults.standard.set(true, forKey: doneKey) }

    /// A full uninstall can keep config and history while asking for setup on the next launch.
    static func consumeFreshStart() -> Bool {
        let marker = Uninstaller.freshStartMarker
        guard FileManager.default.fileExists(atPath: marker.path) else { return false }
        try? FileManager.default.removeItem(at: marker)
        UserDefaults.standard.removeObject(forKey: doneKey)
        return true
    }
}

/// Keep the window reachable in the Dock and ⌘Tab while System Settings is in front.
@MainActor
final class OnboardingController: NSObject, NSWindowDelegate {
    static let shared = OnboardingController()
    static let title = "Welcome to Voice Pipes"
    private var window: NSWindow?
    private weak var owner: AppState?

    func show(_ app: AppState, reviewShortcut: Bool = false) {
        if reviewShortcut { app.choosingShortcut = true }
        if window == nil {
            owner = app
            let hosting = NSHostingView(rootView: OnboardingView(app: app) { [weak self] in self?.close() })
            let window = NSWindow(contentRect: NSRect(origin: .zero, size: hosting.fittingSize),
                                  styleMask: [.titled, .closable], backing: .buffered, defer: false)
            window.title = Self.title
            window.isReleasedWhenClosed = false
            window.hidesOnDeactivate = false
            window.delegate = self
            window.contentView = hosting
            window.center()
            self.window = window
            NSApp.setActivationPolicy(.regular)
        }
        if UINav.shared.quietOpen { window?.orderFrontRegardless() }
        else { bringForward() }
    }

    func windowWillClose(_ notification: Notification) {
        PermissionHelper.shared.hide()
        // Closing an AppKit window doesn't always trigger SwiftUI's onDisappear.
        // Only a first-run choice should keep blocking readiness after the window closes.
        owner?.choosingShortcut = Onboarding.shortcutPending
        owner = nil
        UINav.shared.currentOnboardingStep = nil
        window = nil
        WindowBehavior.closed()
    }

    var isKeyWindow: Bool { window?.isKeyWindow == true }

    func close() { window?.close() }

    func bringForward() {
        guard let window else { return }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }
}

/// The app, Finder install and terminal installer all use this window. Practice is optional.
struct OnboardingView: View {
    let app: AppState
    let finish: () -> Void
    @State private var mic = AVCaptureDevice.authorizationStatus(for: .audio)
    @State private var trusted = AXIsProcessTrusted()
    @State private var requesting = false
    @State private var settingsError: String?
    private let tick = Timer.publish(every: 0.6, on: .main, in: .common).autoconnect()

    var body: some View {
        let setup = app.dictationSetup(mic: mic, trusted: trusted)
        SetupGuide(app: app, setup: setup, readiness: app.store.microphone, download: ModelDownloads.shared.status[.parakeet],
                   requesting: requesting, settingsError: settingsError, action: perform)
            .onReceive(tick) { _ in refresh() }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in refresh() }
            .onAppear(perform: refresh)
            .onChange(of: setup.state, initial: true) { _, state in
                if state == .ready { Onboarding.markDone() }
                if state == .shortcut && !app.hotkeysSuspended { app.choosingShortcut = true }
                UINav.shared.currentOnboardingStep = switch state {
                case .ready: "try"
                case .chooseShortcut, .shortcut: "shortcut"
                default: "permissions"
                }
            }
    }

    private func perform(_ action: SetupGuide.Action) {
        settingsError = nil
        switch action {
        case .microphone where mic == .notDetermined:
            guard !requesting else { return }
            requesting = true
            Task {
                _ = await AVCaptureDevice.requestAccess(for: .audio)
                requesting = false
                refresh()
            }
        case .microphone: openSettings(.microphone)
        case .accessibility: openSettings(.accessibility)
        case .retry: Task { await app.prepareParakeet() }
        case .reviewShortcut: app.choosingShortcut = true
        case .confirmShortcut:
            guard app.dictationSetup().state == .chooseShortcut else { return }
            Onboarding.shortcutPending = false
            app.choosingShortcut = false
        case .settings:
            let setup = app.dictationSetup()
            if setup.state == .shortcut || setup.state == .chooseShortcut, let track = setup.track {
                app.mainSection = .track(track.id)
                UINav.shared.editor = .init(track: track.id, section: "triggers")
            } else if setup.state == .track {
                app.mainSection = app.store.tracks.first(where: DictationSetup.isLocalDictation).map { .track($0.id) }
            } else {
                app.mainSection = .setup
                UINav.shared.setupSection = setup.state == .noInput ? "microphone" : "checks"
            }
            NotificationCenter.default.post(name: .voicePipesOpenWindow, object: "main")
            finish()
        case .dismiss:
            Onboarding.markDone()
            finish()
        }
    }

    private func openSettings(_ kind: PermissionHelper.Kind) {
        // Open one pane, without also launching the AX authorization dialog on top of it.
        let anchor = kind == .accessibility ? "Privacy_Accessibility" : "Privacy_Microphone"
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(anchor)"),
              NSWorkspace.shared.open(url) else {
            settingsError = "Open System Settings → Privacy & Security → \(kind.rawValue)."
            return
        }
        PermissionHelper.shared.show(kind)
    }

    private func refresh() {
        let newMic = AVCaptureDevice.authorizationStatus(for: .audio)
        let newTrust = AXIsProcessTrusted()
        guard newMic != mic || newTrust != trusted else { return }
        let gainedMic = newMic == .authorized && mic != .authorized
        let gainedTrust = newTrust && !trusted
        mic = newMic
        trusted = newTrust
        app.refreshChecks()
        if gainedMic {
            InputDevices.shared.refresh()
            app.prepareMicrophones()
        }
        if gainedTrust || gainedMic {
            settingsError = nil
            PermissionHelper.shared.hide()
            OnboardingController.shared.bringForward()
        }
    }
}

struct SetupGuide: View {
    enum Action { case microphone, accessibility, retry, reviewShortcut, confirmShortcut, settings, dismiss }

    let app: AppState
    let setup: DictationSetup
    let readiness: MicReadiness
    var download: ModelDownloads.Status?
    var requesting = false
    var settingsError: String?
    let action: (Action) -> Void
    @State private var practice = SetupPractice()
    @FocusState private var focused: Bool

    private var ready: Bool { setup.state == .ready }
    private var choosing: Bool { setup.state == .chooseShortcut || setup.state == .shortcut }

    private var heading: String {
        if choosing { return "Choose your shortcut" }
        if ready { return practice.succeeded ? "Dictation worked." : "Ready to dictate" }
        return setup.permissionsGranted ? "Permissions granted" : "Dictate on this Mac"
    }

    private var detail: String {
        if choosing { return "Use this shortcut for \(setup.track?.name ?? "local dictation") in any app where you type." }
        if ready {
            return practice.succeeded ? "You’re ready to use Voice Pipes. Try your shortcut in any text field."
                : "Try your shortcut in the box below, or choose Done to skip practice."
        }
        return setup.permissionsGranted ? "Your voice stays on this Mac with local dictation."
             : "Two permissions let you speak and paste. No account or API key needed."
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            SundownScene(layout: .setup)
                .overlay(alignment: .leading) {
                    HStack(spacing: 12) {
                        MonoMark().environment(\.colorScheme, .dark)
                        Text("voice \(Text("|").foregroundColor(Color(hex: 0xEC8F7C))) pipes")
                    }
                    .font(.system(size: 23, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Color(hex: 0xF0E4CC))
                    .padding(.horizontal, 16).padding(.vertical, 8)
                    .background(Color(hex: 0x1F1A15), in: RoundedRectangle(cornerRadius: 6))
                    .padding(.leading, 28)
                }
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 10) {
                        if ready && practice.succeeded {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.green).accessibilityHidden(true)
                        }
                        Text(heading)
                    }
                    .font(VPFont.display).accessibilityAddTraits(.isHeader)
                    if !setup.hasInput && !setup.permissionsGranted {
                        Text("No mic detected. Connect one now or finish permissions first.")
                            .font(VPFont.body).foregroundStyle(Palette.orange)
                    } else {
                        Text(detail)
                            .font(VPFont.body).foregroundStyle(Palette.fgMuted).fixedSize(horizontal: false, vertical: true)
                    }
                }
                if choosing, let track = setup.track {
                    HotkeyPicker(app: app, trackID: track.id, triggerID: setup.trigger?.id)
                        .id(track.id)
                        .padding(18).vpCard()
                } else if ready, let trigger = setup.trigger {
                    practiceBox(trigger)
                } else {
                    permissions
                    model
                }
                if let settingsError {
                    Text(settingsError).font(VPFont.caption).foregroundStyle(Palette.orange)
                }
                Spacer(minLength: 0)
                HStack {
                    Image(nsImage: MenuBarGlyph.image(.idle))
                        .renderingMode(.template).foregroundStyle(Palette.fgMuted).accessibilityHidden(true)
                    Text("Find Voice Pipes in your menu bar.").font(VPFont.caption).foregroundStyle(Palette.fgMuted)
                    Spacer()
                    if choosing {
                        Button("Continue") { action(.confirmShortcut) }
                            .buttonStyle(.vpPrimary).keyboardShortcut(.defaultAction)
                            .disabled(setup.state != .chooseShortcut || app.hotkeysSuspended)
                    } else {
                        Button("Setup…") { action(.settings) }.buttonStyle(.vpGhost)
                        Button(ready ? "Done" : setup.permissionsGranted ? "Close" : "Not now") { action(.dismiss) }
                            .buttonStyle(ready ? .vpPrimary : .vpSecondary)
                            .keyboardShortcut(.cancelAction)
                    }
                }
            }
            .padding(.horizontal, 28).padding(.top, 22).padding(.bottom, 20)
        }
        .frame(width: 656, height: 538)
        .background(Palette.bg100).vpWindow()
        .onChange(of: ready) { _, ready in
            if !ready { practice = SetupPractice() }
        }
    }

    private var microphoneDetail: String {
        switch setup.mic {
        case .restricted: return setup.next
        case .denied: return "In Privacy & Security → Microphone, switch on Voice Pipes."
        default:
            switch readiness {
            case .always: return "Keeps the mic open with a half-second buffer in memory to catch your first word. Bluetooth mics are exempt."
            case .afterUse: return "Records your voice. Non-Bluetooth mics stay open for five minutes after a take."
            case .off: return "Opens the mic only while you record."
            }
        }
    }

    private var permissions: some View {
        Card {
            row("Microphone", icon: "mic.fill", detail: microphoneDetail, granted: setup.mic == .authorized,
                active: setup.state == .microphone, button: requesting ? "Waiting…" : setup.mic == .notDetermined ? "Set up microphone" : "Open Settings…",
                action: .microphone)
            Hairline()
            row("Accessibility", icon: "accessibility",
                detail: setup.trusted ? "Pastes at your cursor and reads selected text."
                    : "Pastes at your cursor and reads selected text. Turn on Voice Pipes in Settings.",
                granted: setup.trusted, active: setup.state == .accessibility,
                button: "Open Accessibility", action: .accessibility)
        }
    }

    private func row(_ name: String, icon: String, detail: String, granted: Bool, active: Bool,
                     button: String, action choice: Action) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon).font(.system(size: 18, weight: .medium))
                .foregroundStyle(granted ? Palette.green : active ? Palette.purple : Palette.fgMuted)
                .frame(width: 36, height: 36).background(Palette.bg300, in: RoundedRectangle(cornerRadius: 8))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(name).font(VPFont.bodyStrong)
                Text(detail).font(.system(size: 12, design: .monospaced)).lineSpacing(2)
                    .foregroundStyle(Palette.fgMuted).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            if granted {
                Label("Allowed", systemImage: "checkmark.circle.fill")
                    .font(VPFont.bodyStrong).foregroundStyle(Palette.green).fixedSize()
            } else if choice == .microphone && setup.mic == .restricted {
                Text("Restricted").font(VPFont.bodyStrong).foregroundStyle(Palette.orange)
            } else {
                Button(button) { action(choice) }.buttonStyle(active ? .vpPrimary : .vpSecondary)
                    .keyboardShortcut(active ? .defaultAction : nil)
                    .disabled(requesting)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 14)
        .accessibilityElement(children: .contain)
    }

    private var reviewTitle: String {
        switch setup.state {
        case .noInput: "Choose input…"
        case .track: "View tracks"
        default: "View checks"
        }
    }

    @ViewBuilder private var model: some View {
        if [.noInput, .config, .track].contains(setup.state) {
            HStack {
                Text(setup.next).font(VPFont.body).foregroundStyle(Palette.orange)
                Spacer()
                Button(reviewTitle) { action(.settings) }.buttonStyle(.vpPrimary)
            }
        } else {
            switch setup.model {
            case .notLoaded, .loading:
                VStack(alignment: .leading, spacing: 6) {
                    Text("Preparing on-device dictation").font(VPFont.bodyStrong)
                    ModelLoadBar(status: download)
                }
            case .ready:
                Label("On-device dictation model loaded", systemImage: "checkmark.circle.fill")
                    .font(VPFont.caption).foregroundStyle(Palette.green)
            case .failed(let error):
                HStack {
                    Text("Couldn’t load dictation. Check your connection and retry.")
                        .font(VPFont.body).foregroundStyle(Palette.orange).help(error)
                    Spacer()
                    Button("Retry") { action(.retry) }.buttonStyle(.vpSecondary)
                }
            }
        }
    }

    private func practiceBox(_ trigger: Trigger) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Keycap(combo: trigger.combo)
                Text(setup.next).font(VPFont.bodyStrong).fixedSize(horizontal: false, vertical: true)
            }
            TextField("Your words will appear here", text: $practice.text, axis: .vertical)
                .textFieldStyle(.plain).font(.system(size: 15, design: .monospaced))
                .lineLimit(3...5).focused($focused)
                .padding(14).frame(maxWidth: .infinity, minHeight: 100, alignment: .topLeading)
                .background(Palette.bg000, in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(focused ? Palette.pink : Palette.line))
                .contentShape(Rectangle()).onTapGesture { focused = true }
                .onAppear { focused = true }
                .onChange(of: app.run?.phase) { _, _ in
                    practice.update(run: app.run, trackID: setup.track?.id, focused: focused)
                }
                .onChange(of: practice.text) { _, _ in
                    practice.update(run: app.run, trackID: setup.track?.id, focused: focused)
                }
            HStack {
                Label("Saved in History on this Mac.", systemImage: "lock.fill")
                    .font(VPFont.caption).foregroundStyle(Palette.fgMuted)
                Spacer()
                Button("Change shortcut…") { action(.reviewShortcut) }.buttonStyle(.vpGhost)
            }
        }
        .padding(18).vpCard()
    }
}

/// Match the completed microphone run with the text that actually arrived in this field.
/// The UI can receive the paste either before or after the pipeline finishes.
struct SetupPractice {
    var text = ""
    private(set) var succeeded = false
    private var attempt: (id: UUID, before: String)?

    @MainActor mutating func update(run: ActiveRun?, trackID: Track.ID?, focused: Bool) {
        guard let run else { attempt = nil; return }
        switch run.phase {
        case .recording:
            succeeded = false
            attempt = focused && run.trackID == trackID && run.pasteTarget?.pid == ProcessInfo.processInfo.processIdentifier
                ? (run.id, text) : nil
        case .failed:
            succeeded = false
            attempt = nil
        case .done:
            guard let attempt, attempt.id == run.id, run.trackID == trackID,
                  run.problem == nil, let receipt = run.pasteReceipt,
                  !receipt.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
            if case .copied = receipt.state { return }
            // The previous sentence may already be in the box when the user tries again.
            guard text.ranges(of: receipt.text).count > attempt.before.ranges(of: receipt.text).count else { return }
            succeeded = true
            self.attempt = nil
        default: break
        }
    }
}

/// A real file URL is what the Accessibility list accepts. Microphone has no drop target.
@MainActor
final class PermissionHelper {
    enum Kind: String { case accessibility = "Accessibility", microphone = "Microphone" }
    static let shared = PermissionHelper()
    private var panel: NSPanel?

    func show(_ kind: Kind) {
        hide()
        let hosting = NSHostingView(rootView: PermissionHelperView(kind: kind))
        let panel = NSPanel(contentRect: NSRect(origin: .zero, size: hosting.fittingSize),
                            styleMask: [.nonactivatingPanel, .titled, .closable, .fullSizeContentView, .utilityWindow],
                            backing: .buffered, defer: false)
        panel.titlebarAppearsTransparent = true
        panel.titleVisibility = .hidden
        panel.title = "Voice Pipes · \(kind.rawValue)"
        panel.level = .floating
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = hosting
        if let screen = NSScreen.main?.visibleFrame {
            panel.setFrameOrigin(NSPoint(x: screen.maxX - panel.frame.width - 20, y: screen.minY + 24))
        }
        panel.orderFrontRegardless()
        self.panel = panel
    }

    func hide() {
        panel?.close()
        panel = nil
    }
}

struct PermissionHelperView: View {
    let kind: PermissionHelper.Kind

    var body: some View {
        HStack(spacing: 16) {
            if kind == .accessibility {
                VStack(spacing: 4) {
                    Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 62, height: 62)
                    Text("Drag me").font(VPFont.bodyStrong).foregroundStyle(Palette.pink)
                }
                .padding(10)
                .background(Palette.bg300, in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Palette.pink, style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
                .contentShape(Rectangle())
                .onDrag { NSItemProvider(object: Bundle.main.bundleURL as NSURL) }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Voice Pipes application. Drag into the Accessibility list.")
            }
            VStack(alignment: .leading, spacing: 7) {
                Text("Turn on Voice Pipes").font(VPFont.title)
                Text(kind == .accessibility
                     ? "Missing from Accessibility? Drag this icon into the list, or click + and choose Voice Pipes."
                     : "In Privacy & Security → Microphone, switch on Voice Pipes. This guide closes automatically.")
                    .font(.system(size: 12, design: .monospaced)).lineSpacing(2)
                    .foregroundStyle(Palette.fgMuted).fixedSize(horizontal: false, vertical: true)
                if kind == .accessibility {
                    Button("Show in Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
                    }.buttonStyle(.vpSecondary)
                }
            }
        }
        .padding(.horizontal, 16).padding(.top, 26).padding(.bottom, 16)
        .frame(width: kind == .accessibility ? 374 : 300, alignment: .leading)
        .background(Palette.bg200)
        .vpWindow()
    }
}
