import VoicePipesCore
import SwiftUI

/// Permissions, connections, models and updates in one place: cards of log-style rows (OK, INFO, WARN, FAIL).
struct SetupView: View {
    let app: AppState
    @EnvironmentObject var updates: Updates
    private var catalog: OpenRouterCatalog { .shared }
    @AppStorage(AppearanceChoice.defaultsKey) private var appearance = AppearanceChoice.auto.rawValue

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    checks.vpSetupSection("checks")
                    connections.vpSetupSection("connections")
                    VPSection("Command line and agents") { Card { CommandLineCard(store: app.store) } }.vpSetupSection("cli")
                    onThisMac.vpSetupSection("models")
                    microphoneSection.vpSetupSection("microphone")
                    archiveSection.vpSetupSection("archive")
                    appearanceSection.vpSetupSection("appearance")
                    ReadingSettingsSection(app: app).vpSetupSection("reading")
                    updatesSection.vpSetupSection("updates")
                    uninstallSection.vpSetupSection("uninstall")
                }
                .padding(.horizontal, 32).padding(.vertical, 24)
                .frame(maxWidth: 900, alignment: .leading)
            }
            .onAppear { takeRequest(proxy) }
            .onChange(of: UINav.shared.setupSection) { _, _ in takeRequest(proxy) }
        }
        .background(Palette.bg100)
        .toolbar {
            ToolbarItem { Button("Run setup again…") { OnboardingController.shared.show(app, reviewShortcut: true) } }
            ToolbarItem {
                CopyButton(help: "Copy Mac and app details, setup checks, tracks and shortcuts", copy: app.copyReport) { result in
                    // Keep Run setup again in place while the confirmation is visible.
                    ZStack {
                        Text("Copy diagnostic report").opacity(result == nil ? 1 : 0)
                        if let result {
                            Label(result ? "Report copied" : "Copy failed", systemImage: result ? "checkmark" : "exclamationmark.triangle")
                                .labelStyle(.titleAndIcon)
                                .foregroundStyle(result ? Palette.green : Palette.orange)
                        }
                    }
                }
            }
        }
        .onAppear { if app.openRouterKeyState == nil { app.checkOpenRouterKey() } }
    }

    /// `vp open setup --section <name>`.
    static let sections = ["checks", "connections", "cli", "models", "microphone", "archive", "appearance", "reading", "updates", "uninstall"]

    private func takeRequest(_ proxy: ScrollViewProxy) {
        guard let section = UINav.shared.setupSection else { return }
        UINav.shared.setupSection = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            withAnimation(.easeInOut(duration: 0.3)) { proxy.scrollTo("setup-\(section)", anchor: .top) }
            UINav.shared.highlight("setup-\(section)")
        }
    }

    // MARK: Sections

    private var checks: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                SectionLabel("Checks")
                Spacer()
                if app.checking { ProgressView().controlSize(.small) }
                Button("↻ Check again") { app.refreshChecks() }.buttonStyle(.vpGhost)
            }
            Card {
                ForEach(Array(app.checks.enumerated()), id: \.element.id) { index, check in
                    if index > 0 { Hairline() }
                    HStack(spacing: 12) {
                        StatusCode(level: check.level)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(check.title)
                            if !check.detail.isEmpty {
                                Text(check.detail).font(VPFont.caption).foregroundStyle(Palette.fgMuted)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        Spacer()
                        if let fix = check.fix, fix != .editTracks {
                            Button(fix == .openConfig ? "Open file…" : "Fix…") { app.fix(fix) }.buttonStyle(.vpGhost)
                        }
                    }
                    .padding(.horizontal, 14).padding(.vertical, 9)
                }
            }
        }
    }

    private var connections: some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionLabel("Connections")
            Card {
                VStack(alignment: .leading, spacing: 10) {
                    ConnectionHeader(name: "OpenRouter", purpose: "Cloud transcription, LLM and speech models",
                                     status: openRouterStatus)
                    HStack(spacing: 12) {
                        OpenRouterSignIn(app: app, compact: true)
                        Spacer()
                        KeyGuideLink(title: "How to get a key", url: KeyGuide.openRouter)
                    }
                    KeyField(hint: app.openRouterKeyHint, placeholder: "…or paste your OpenRouter key (sk-or-…)",
                             failed: app.openRouterKeyState == .rejected, focusKey: "openrouter-key",
                             error: app.keyErrors[SecretKey.openRouter]) { app.setOpenRouterKey($0); return app.keyErrors[SecretKey.openRouter] == nil }
                    HStack(spacing: 10) {
                        if catalog.loading { ProgressView().controlSize(.small) }
                        Text(catalogLine).font(VPFont.caption).foregroundStyle(Palette.fgMuted)
                        Spacer()
                        Button("↻ Reload models") { catalog.refresh() }.buttonStyle(.vpGhost)
                        if app.hasOpenRouterKey {
                            Button { app.setOpenRouterKey("") } label: { Text("Remove key").foregroundStyle(Palette.fgMuted) }
                                .buttonStyle(.vpGhost)
                        }
                    }
                    if let error = catalog.error {
                        Text(error).font(VPFont.caption).foregroundStyle(Palette.orange)
                    }
                }
                .padding(14)
                Hairline()
                VStack(alignment: .leading, spacing: 10) {
                    ConnectionHeader(name: "TypeSafe · Jev",
                                     purpose: "Picks the model in Route steps; judges mishearings when you train a word",
                                     status: app.hasJevKey ? (.ok, "saved") : (.info, "not set"))
                    KeyField(hint: app.jevKeyHint, placeholder: "Paste your TypeSafe key", failed: false, focusKey: "typesafe-key",
                             error: app.keyErrors[SecretKey.typesafe]) { app.setJevKey($0); return app.keyErrors[SecretKey.typesafe] == nil }
                    HStack {
                        KeyGuideLink(title: "How to get a key", url: KeyGuide.jev)
                        Spacer()
                        if app.hasJevKey {
                            Button { app.setJevKey("") } label: { Text("Remove key").foregroundStyle(Palette.fgMuted) }
                                .buttonStyle(.vpGhost)
                        }
                    }
                }
                .padding(14)
            }
        }
    }

    private var onThisMac: some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionLabel("On this Mac")
            Card {
                ModelRow(name: "Parakeet v3", detail: "transcription · \(ModelDownloads.Model.parakeet.sizeLabel)", state: parakeetState,
                         load: app.parakeetState == .loading || app.parakeetState == .ready ? nil : { Task { await app.prepareParakeet() } },
                         download: app.parakeetState == .loading ? ModelDownloads.shared.status[.parakeet] ?? .init(total: ModelDownloads.Model.parakeet.totalBytes) : nil)
                ForEach([LocalVoiceEngine.pocket, .supertonic]) { engine in
                    Hairline()
                    let state = app.localVoiceStates[engine] ?? .notLoaded
                    ModelRow(name: engine.label, detail: "speech · \(engine.voices.count) voices · \(ModelDownloads.Model(engine).sizeLabel)",
                             state: Self.modelState(state),
                             load: canLoad(state) ? { Task { try? await LocalVoices.shared.prepare(engine) } } : nil,
                             download: state == .loading ? ModelDownloads.shared.status[.init(engine)] ?? .init(total: ModelDownloads.Model(engine).totalBytes) : nil)
                }
            }
            LanguageCatalog(app: app)
        }
    }

    private var microphoneSection: some View {
        let choice = Binding { app.store.microphone } set: { app.store.microphone = $0 }
        let pauseMusic = Binding { app.store.pauseMusic } set: { on in
            app.store.pauseMusic = on
            if on { MusicPause.shared.askForRunningPlayers() }
        }
        return VStack(alignment: .leading, spacing: 6) {
            SectionLabel("Microphone")
            Card {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Input").font(VPFont.bodyStrong)
                    InputPicker.forApp(app.store)
                    Text("What tracks record from. A track can use another mic: open its Microphone block.")
                        .font(VPFont.caption).foregroundStyle(Palette.fgMuted).fixedSize(horizontal: false, vertical: true)
                    Hairline().padding(.vertical, 6)
                    Text("Keep the microphone ready").font(VPFont.bodyStrong)
                    VPSegmented(selection: choice, options: MicReadiness.allCases.map { ($0, $0.label) })
                    Text(choice.wrappedValue.detail + (choice.wrappedValue == .off ? "" : " Bluetooth headsets are never kept open: it would put them in call mode."))
                        .font(VPFont.caption).foregroundStyle(Palette.fgMuted)
                        .fixedSize(horizontal: false, vertical: true)
                    Hairline().padding(.vertical, 6)
                    HStack(alignment: .firstTextBaseline) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Pause music while recording").font(VPFont.bodyStrong)
                            Text("Apple Music and Spotify pause while you record and pick up again when you stop, whether you're on headphones or the built-in mic. A player that wasn't playing is left alone. macOS asks once to let Voice Pipes control each one.")
                                .font(VPFont.caption).foregroundStyle(Palette.fgMuted).fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 16)
                        Toggle("Pause music while recording", isOn: pauseMusic).labelsHidden().toggleStyle(.vpSwitch)
                    }
                }
                .padding(16)
            }
        }
    }

    private var archiveSection: some View {
        let settings = app.store.archive
        let enabled = Binding { settings.enabled } set: { app.store.archive.enabled = $0 }
        return VStack(alignment: .leading, spacing: 6) {
            SectionLabel("Archive")
            Card {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Save every run as text").font(VPFont.bodyStrong)
                            Text("A Markdown file a day, by year and month (2026/10/2026-10-09.md): the time, track, microphone, app, models and the text. A backup beside History, readable anywhere. `vp history archive` writes all of History this way.")
                                .font(VPFont.caption).foregroundStyle(Palette.fgMuted).fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 16)
                        Toggle("Save every run as text", isOn: enabled).labelsHidden().toggleStyle(.vpSwitch)
                    }
                    Hairline().padding(.vertical, 6)
                    Text("Folder").font(VPFont.bodyStrong)
                    HStack(spacing: 10) {
                        Text(settings.folder).font(VPFont.caption).lineLimit(1).truncationMode(.middle)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Button("Choose…") { chooseArchiveFolder() }.buttonStyle(.vpSecondary)
                        Button("Show in Finder") { FolderPanel.show(settings.folder) }
                            .buttonStyle(.vpSecondary)
                    }
                    if settings.enabled {
                        HStack(spacing: 8) {
                            StatusCode(level: archiveStatus.0)
                            Text(archiveStatus.1).font(VPFont.caption).foregroundStyle(Palette.fgMuted)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.top, 2)
                    }
                }
                .padding(16)
            }
        }
    }

    private var archiveStatus: (Check.Level, String) {
        switch app.archive.status {
        case .off: (.info, "off")
        case .waiting: (.info, "on · writes after your next run")
        case .wrote(let file, let at): (.ok, "wrote \(file) \(at.shortAgo)")
        case .failed(let error): (.problem, "can't write: \(error) · retries every minute")
        }
    }

    private func chooseArchiveFolder() {
        if let chosen = FolderPanel.choose(current: app.store.archive.folder, message: "Where Voice Pipes saves a text copy of every run") {
            app.store.archive.folder = chosen
        }
    }

    private var appearanceSection: some View {
        let choice = Binding<AppearanceChoice> {
            AppearanceChoice(rawValue: appearance) ?? .auto
        } set: { appearance = $0.rawValue }
        return VStack(alignment: .leading, spacing: 6) {
            SectionLabel("Appearance")
            Card {
                let picker = VStack(alignment: .leading, spacing: 10) {
                    VPSegmented(selection: choice, options: AppearanceChoice.allCases.map { ($0, $0.label) })
                    Text(choice.wrappedValue.detail + " The HUD stays dark.")
                        .font(VPFont.caption).foregroundStyle(Palette.fgMuted)
                }
                let swatches = HStack(spacing: 28) {
                    ThemeSwatch(name: "Daylight", dark: false, selected: choice.wrappedValue == .daylight) { choice.wrappedValue = .daylight }
                    ThemeSwatch(name: "Sundown", dark: true, selected: choice.wrappedValue == .sundown) { choice.wrappedValue = .sundown }
                }
                // Side by side when there's room; the swatches go underneath in a narrow window.
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .center, spacing: 28) { picker.frame(minWidth: 300, alignment: .leading); Spacer(minLength: 0); swatches }
                    VStack(alignment: .leading, spacing: 16) { picker; swatches }
                }
                .padding(16)
            }
        }
        .onChange(of: appearance) { _, value in
            AppearanceChoice.apply(AppearanceChoice(rawValue: value) ?? .auto)
            app.store.saveConfig()  // settings.appearance in config.toml
        }
    }

    private var updatesSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionLabel("Updates")
            Card {
                HStack(spacing: 12) {
                    StatusCode(level: updates.enabled ? .ok : .info)
                    Text("Voice Pipes \(updates.version)")
                    Spacer()
                    Text(updates.enabled ? "signed, notarized · checks every few minutes" : "updates are off in this build")
                        .font(VPFont.caption).foregroundStyle(Palette.fgMuted)
                    Button("Check now") { updates.check() }.buttonStyle(.vpSecondary).disabled(!updates.enabled)
                }
                .padding(.horizontal, 14).padding(.vertical, 9)
                if updates.canOfferNotifications {
                    Hairline()
                    HStack {
                        Text("Notify me when an update is available").font(VPFont.body)
                        Spacer()
                        Button("Enable notifications…") { updates.enableNotifications() }.buttonStyle(.vpSecondary)
                    }
                    .padding(.horizontal, 14).padding(.vertical, 9)
                }
            }
        }
    }

    private var uninstallSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionLabel("Uninstall")
            Card {
                HStack(spacing: 12) {
                    Text("Remove Voice Pipes from this Mac. You choose whether your dictation history, pipes and config stay.")
                        .font(VPFont.caption).foregroundStyle(Palette.fgMuted)
                    Spacer()
                    Button("Uninstall…") { UninstallPrompt.show() }.buttonStyle(.vpSecondary)
                }
                .padding(.horizontal, 14).padding(.vertical, 9)
            }
        }
    }

    // MARK: Helpers

    private var openRouterStatus: (Check.Level, String) {
        guard app.hasOpenRouterKey else { return (.info, "not set") }
        return switch app.openRouterKeyState {
        case .checking, nil: (.info, "checking…")
        case .valid: (.ok, "key valid")
        case .rejected: (.problem, "OpenRouter rejected it")
        case .unreachable: (.warning, "can't reach openrouter.ai")
        }
    }

    private var catalogLine: String {
        guard !catalog.models.isEmpty else { return "Models not loaded" }
        let text = catalog.models(for: .text).count, stt = catalog.models(for: .transcription).count
        let speech = catalog.models(for: .speech).count
        let when = catalog.updated.map { " · updated \($0.shortAgo)" } ?? ""
        return "\(text) language · \(stt) transcription · \(speech) speech models\(when)"
    }

    private var parakeetState: (Check.Level, String) {
        switch app.parakeetState {
        case .notLoaded: (.info, "loads on first use")
        case .loading: (.info, "loading…")
        case .ready: (.ok, "loaded")
        case .failed(let error): (.problem, "failed: \(error)")
        }
    }

    static func modelState(_ state: LocalVoices.State) -> (Check.Level, String) {
        switch state {
        case .notLoaded: (.info, "loads on first use")
        case .loading: (.info, "downloading / loading…")
        case .ready: (.ok, "loaded")
        case .failed(let error): (.problem, "failed: \(error)")
        }
    }

    private func canLoad(_ state: LocalVoices.State) -> Bool {
        switch state {
        case .notLoaded, .failed: true
        case .loading, .ready: false
        }
    }

    /// Check levels as log codes, so status never depends on colour alone.
    static func code(_ level: Check.Level) -> String {
        switch level {
        case .ok: "OK"
        case .info: "INFO"
        case .warning: "WARN"
        case .problem: "FAIL"
        }
    }
}

private struct ConnectionHeader: View {
    let name: String
    let purpose: String
    let status: (Check.Level, String)

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(name).font(VPFont.bodyStrong).lineLimit(1).fixedSize()
            // The purpose gives way first in a narrow window; the name and status never wrap.
            Text(purpose).font(VPFont.caption).foregroundStyle(Palette.fgMuted).lineLimit(1).truncationMode(.tail)
                .layoutPriority(-1)
            Spacer(minLength: 12)
            Text(SetupView.code(status.0)).font(VPFont.label).tracking(0.9).foregroundStyle(MenuView.color(status.0)).fixedSize()
            Text(status.1).font(VPFont.caption).foregroundStyle(Palette.fgMuted).lineLimit(1)
        }
    }
}

private struct ModelRow: View {
    let name: String
    let detail: String
    let state: (Check.Level, String)
    let load: (() -> Void)?
    var download: ModelDownloads.Status?

    var body: some View {
        HStack(spacing: 12) {
            StatusCode(level: state.0)
            VStack(alignment: .leading, spacing: 1) {
                Text(name)
                Text(detail).font(VPFont.caption).foregroundStyle(Palette.fgMuted)
                if let download { ModelLoadBar(status: download).padding(.top, 5).frame(maxWidth: 360) }
            }
            Spacer(minLength: 8)
            Text(state.1).font(VPFont.caption).foregroundStyle(Palette.fgMuted).lineLimit(1)
            if let load { Button("Load now", action: load).buttonStyle(.vpGhost) }
        }
        .padding(.horizontal, 14).padding(.vertical, 9)
    }
}

/// An API key field. It shows the saved key masked; a pasted or typed key stays in the field (with a masked preview,
/// so you can see what arrived) until you click Save or press Return. Revert or Esc drops it. **Paste** fills the
/// field from the clipboard with macOS's own paste button, which doesn't depend on ⌘V reaching the field.
struct KeyField: View {
    let hint: String?
    let placeholder: String
    let failed: Bool
    var focusKey: String? = nil
    /// Why the last save failed (the Keychain refused it), shown under the field.
    var error: String? = nil
    /// Saves the key; false when it didn't save (the field keeps it, and `error` says why).
    let save: (String) -> Bool
    @State private var draft = ""
    @FocusState private var focused: Bool

    private var key: String { draft.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                box
                PasteButton(payloadType: String.self) { strings in
                    guard let pasted = strings.first?.trimmingCharacters(in: .whitespacesAndNewlines), !pasted.isEmpty else { return }
                    DispatchQueue.main.async { draft = pasted; focused = true }
                }
                .labelStyle(.titleOnly)
                .help("Put the key on the clipboard in the field")
                Button("Save", action: commit).buttonStyle(.vpPrimary).disabled(key.isEmpty)
                Button("Revert") { draft = ""; focused = false }.buttonStyle(.vpGhost).disabled(draft.isEmpty)
            }
            if !key.isEmpty {
                Text("Not saved yet: \(AppState.mask(key) ?? "")  ·  \(key.count) characters  ·  Return saves, Esc reverts")
                    .font(VPFont.caption).foregroundStyle(Palette.pink)
            }
            if let error {
                Text("Couldn't save the key: \(error)").font(VPFont.caption).foregroundStyle(Palette.red)
                    .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
            }
        }
    }

    private var box: some View {
        HStack(spacing: 10) {
            ZStack(alignment: .leading) {
                if draft.isEmpty {
                    Text(hint ?? placeholder).foregroundStyle(hint == nil ? Palette.comment : Palette.fg)
                        .lineLimit(1).allowsHitTesting(false)
                }
                SecureField("", text: $draft)
                    .textFieldStyle(.plain)
                    .focused($focused)
                    .onSubmit(commit)
                    .onExitCommand { draft = ""; focused = false }
            }
            if let note {
                Text(note.0).font(VPFont.caption).foregroundStyle(note.1).fixedSize()
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 34)
        .background(RoundedRectangle(cornerRadius: 4).fill(Palette.bg000))
        .overlay(RoundedRectangle(cornerRadius: 4)
            .strokeBorder(focused || !draft.isEmpty ? Palette.pink : failed ? Palette.red : Palette.line,
                          lineWidth: focused ? 2 : 1))
        .contentShape(Rectangle())
        .onTapGesture { focused = true }
        .modifier(FocusKeyModifier(key: focusKey, focused: $focused))
    }

    private var note: (String, Color)? {
        guard draft.isEmpty else { return nil }
        if focused { return (hint == nil ? "paste or type your key" : "paste or type a new key", Palette.pink) }
        guard hint != nil else { return nil }
        return failed ? ("rejected · paste a new one", Palette.red) : ("saved", Palette.fgMuted)
    }

    private func commit() {
        guard !key.isEmpty, save(key) else { return }
        draft = ""
        focused = false
    }
}

/// A small preview of a theme: its window ground, a line of text, a hairline and the accent. Clicking it picks it.
private struct ThemeSwatch: View {
    let name: String
    let dark: Bool
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                VStack(alignment: .leading, spacing: 4) {
                    Rectangle().fill(Color(hex: dark ? 0xF0E4CC : 0x2A211B)).frame(width: 45, height: 6)
                    Rectangle().fill(Color(hex: dark ? 0x4A3F35 : 0xD3C2A3)).frame(width: 60, height: 6)
                    Rectangle().fill(Color(hex: dark ? 0xC3A3D4 : 0x6C4A86)).frame(width: 30, height: 6)
                }
                .padding(8)
                .frame(width: 92, height: 58, alignment: .topLeading)
                .background(RoundedRectangle(cornerRadius: 4).fill(Color(hex: dark ? 0x1F1A15 : 0xF7EEDC)))
                .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(selected ? Palette.purple : Palette.line, lineWidth: selected ? 2 : 1))
                Text(name).font(VPFont.caption).foregroundStyle(selected ? Palette.fg : Palette.fgMuted)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(name) theme")
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }
}

private extension View {
    func vpSetupSection(_ name: String) -> some View {
        id("setup-\(name)").vpFlash("setup-\(name)", cornerRadius: 6, outset: 8)
    }
}

/// Setup → Reading: when the HUD takes the keyboard while something is read aloud, what clicking away does, the
/// keys for each action, and shortcuts that work anywhere while reading. Saved in config.toml [settings.reading].
private struct ReadingSettingsSection: View {
    let app: AppState
    /// An action picked from "+ Add shortcut", waiting for its keys.
    @State private var addingGlobal: ReadingSettings.Action?

    private var reading: Binding<ReadingSettings> {
        Binding { app.store.reading } set: { app.store.reading = $0 }
    }

    private static let modeDetail: [ReadingSettings.TakeKeys: String] = [
        .always: "As soon as something is read aloud, its keys work. Your app stays in front; click it to type again.",
        .hover: "Move the pointer onto the HUD, or click it, and its keys work. Move away and they're yours again.",
        .click: "Click the HUD and its keys work; click anywhere else to give them back.",
        .never: "Only the buttons and any shortcuts below.",
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionLabel("Reading")
            Card {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Keyboard while reading").font(VPFont.bodyStrong)
                        VPSegmented(selection: reading.takeKeys, options: ReadingSettings.TakeKeys.allCases.map { ($0, $0.label) })
                        Text(Self.modeDetail[reading.wrappedValue.takeKeys] ?? "").font(VPFont.caption).foregroundStyle(Palette.fgMuted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Text("When I click away").font(VPFont.bodyStrong)
                        VPSegmented(selection: reading.clickAway, options: [(.keepReading, "Keep reading"), (.stop, "Stop")])
                    }
                    Hairline()
                    HStack {
                        Text("Keys while the HUD has the keyboard").font(VPFont.bodyStrong)
                        Spacer()
                        let atDefaults = reading.wrappedValue.keys == ReadingSettings.defaultKeys
                        Button("Reset to defaults") { reading.wrappedValue.keys = ReadingSettings.defaultKeys }
                            .buttonStyle(.plain)
                            .font(VPFont.bodyStrong)
                            .foregroundStyle(atDefaults ? Palette.comment : Palette.purple)
                            .disabled(atDefaults)
                            .help(atDefaults ? "Already the defaults" : "Back to Esc, Space, j/k, h/l, g/G")
                    }
                    ForEach(ReadingSettings.Action.allCases) { action in
                        actionRow(action.label) {
                            ForEach(Array((reading.wrappedValue.keys[action] ?? []).enumerated()), id: \.offset) { index, combo in
                                RemovableKeycap(combo: combo) { reading.wrappedValue.keys[action]?.remove(at: index) }
                            }
                            KeyCaptureButton(title: "+ key", app: app) { combo in
                                if !(reading.wrappedValue.keys[action] ?? []).contains(combo) { reading.wrappedValue.keys[action, default: []].append(combo) }
                                return nil
                            }
                        }
                    }
                    Hairline()
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Anywhere while reading").font(VPFont.bodyStrong)
                        Text("Shortcuts that work in any app, but only while something is being read. Include ⌃, ⌥ or ⌘ so they don't take a key from your typing.")
                            .font(VPFont.caption).foregroundStyle(Palette.fgMuted).fixedSize(horizontal: false, vertical: true)
                    }
                    // Only the shortcuts that are set, then one button for the rest.
                    ForEach(ReadingSettings.Action.allCases.filter { reading.wrappedValue.global[$0] != nil }) { action in
                        actionRow(action.label) {
                            RemovableKeycap(combo: reading.wrappedValue.global[action]!) { reading.wrappedValue.global[action] = nil }
                        }
                    }
                    if let action = addingGlobal {
                        actionRow(action.label) {
                            KeyCaptureButton(title: "Press keys…", app: app, autoStart: true, onCancel: { addingGlobal = nil }) { combo in
                                guard !combo.modifiers.isEmpty else { return "Add ⌃, ⌥ or ⌘" }
                                reading.wrappedValue.global[action] = combo
                                addingGlobal = nil
                                return nil
                            }
                        }
                    }
                    let unset = ReadingSettings.Action.allCases.filter { reading.wrappedValue.global[$0] == nil && $0 != addingGlobal }
                    if !unset.isEmpty {
                        Menu {
                            ForEach(unset) { action in Button(action.label) { addingGlobal = action } }
                        } label: {
                            Text("+ Add shortcut").font(VPFont.bodyStrong).foregroundStyle(Palette.purple)
                        }
                        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                    }
                }
                .padding(16)
            }
        }
    }

    private func actionRow<Keys: View>(_ label: String, @ViewBuilder keys: () -> Keys) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(label).font(VPFont.caption).foregroundStyle(Palette.fgMuted).frame(width: 150, alignment: .leading)
            FlowLayout(spacing: 6) { keys() }
        }
    }
}

/// A key in a list as one chip, [J ×]: the × (rose on hover) removes it.
private struct RemovableKeycap: View {
    let combo: KeyCombo
    let onRemove: () -> Void
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 6) {
            ShortcutLabel(combo: combo).foregroundStyle(Palette.fg)
            Button(action: onRemove) {
                Image(systemName: "xmark").font(.system(size: 9, weight: .bold))
                    .foregroundStyle(hovering ? Palette.pink : Palette.fgMuted)
                    .frame(width: 16, height: 16).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { hovering = $0 }
            .help("Remove \(combo.display)")
            .accessibilityLabel("Remove \(combo.display)")
        }
        .padding(.leading, 8).padding(.trailing, 4).frame(height: 22)
        .background(RoundedRectangle(cornerRadius: 2).fill(Palette.bg300))
        .overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(Palette.line, lineWidth: 1))
    }
}

/// Click, then press a key (with or without modifiers) to add it. Esc cancels; your track hotkeys pause meanwhile.
/// `onCapture` returns a reason to refuse the key, or nil to accept it.
private struct KeyCaptureButton: View {
    let title: String
    let app: AppState
    var autoStart = false
    var onCancel: () -> Void = {}
    let onCapture: (KeyCombo) -> String?
    @State private var recording = false
    @State private var monitor: Any?
    @State private var refusal: String?

    var body: some View {
        HStack(spacing: 6) {
            Button {
                refusal = nil
                recording ? stop() : start()
            } label: {
                Text(recording ? "Press a key…" : title)
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundStyle(recording ? Palette.pink : Palette.purple)
                    .padding(.horizontal, 8).frame(height: 22)
                    .overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(recording ? Palette.pink : Palette.line, lineWidth: 1))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if let refusal { Text(refusal).font(VPFont.caption).foregroundStyle(Palette.orange) }
        }
        .onDisappear(perform: stop)
        .onAppear { if autoStart { start() } }
    }

    private func start() {
        recording = true
        app.hotkeysSuspended = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53, event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty {
                stop()  // plain Esc cancels
                onCancel()
            } else {
                refusal = onCapture(KeyCombo(key: .init(code: UInt32(event.keyCode)), modifiers: .init(event.modifierFlags)))
                stop()
                // Refused: listen again, so the fix is one more key press.
                if refusal != nil, autoStart { DispatchQueue.main.async { start() } }
            }
            return nil
        }
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        if recording { app.hotkeysSuspended = false }
        recording = false
    }
}

private struct LanguageCatalog: View {
    let app: AppState
    @State private var status: [CatalogModel: String] = [:]
    @State private var custom: [CustomModel] = []
    @State private var source = ""
    @State private var adapter = "catalog"
    @State private var message = ""
    @State private var installing = false

    private func refresh() async {
        let snapshot = await Task.detached(priority: .utility) {
            (Dictionary(uniqueKeysWithValues: CatalogModel.allCases.map { ($0, $0.status) }), CustomModel.installed)
        }.value
        status = snapshot.0
        custom = snapshot.1
    }

    private func install(_ input: String, mode: String) {
        installing = true
        message = "Preparing model…"
        Task {
            defer { installing = false }
            do {
                if let kind = CustomModel.Adapter(rawValue: mode) {
                    let item = try await Task.detached { try CustomModel.install(input, adapter: kind) }.value
                    message = "Imported · " + item.name + " · Experimental"
                } else {
                    let model = try CatalogModel.resolve(input)
                    switch model {
                    case .lapillus: try await app.prepareLapillus()
                    case .gor: try await LocalVoices.shared.prepare(.gor)
                    }
                    message = ""
                }
                source = ""
            } catch { message = error.localizedDescription }
            await refresh()
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                SectionLabel("Supported languages")
                Spacer()
                Button("Check files") { Task { await refresh() } }.disabled(installing)
            }
            ForEach(Set(CatalogModel.allCases.map(\.language)).sorted(), id: \.self) { language in
                Card {
                    Text(language).font(.headline).frame(maxWidth: .infinity, alignment: .leading).padding(14)
                    ForEach(CatalogModel.allCases.filter { $0.language == language }, id: \.self) { model in
                        Hairline()
                        row(model)
                    }
                }
            }
            Text("Verified means all model files match the tested SHA-256 checksums.")
                .font(VPFont.caption).foregroundStyle(Palette.fgMuted)
            ForEach(custom) { item in
                Text("Experimental · " + item.name + " · " + item.id).font(VPFont.caption).textSelection(.enabled)
            }
            HStack {
                Picker("Source", selection: $adapter) {
                    Text("Catalog").tag("catalog")
                    Text("Try Piper").tag("piper")
                    Text("Try Lapillus").tag("lapillus")
                }.labelsHidden().frame(width: 135)
                TextField(adapter == "piper" ? "Hugging Face .onnx link or local file path" :
                          "Repository URL, name or local folder", text: $source).textFieldStyle(.roundedBorder)
                Button(adapter == "catalog" ? "Install" : "Try model") {
                    install(source.trimmingCharacters(in: .whitespacesAndNewlines), mode: adapter)
                }.disabled(installing || source.isEmpty)
            }
            if adapter != "catalog" {
                Text("Experimental · Use only sources you trust. Compatible files may still give poor results.")
                    .font(VPFont.caption).foregroundStyle(Palette.orange)
            }
            if !message.isEmpty { Text(message).font(VPFont.caption).textSelection(.enabled) }
        }.padding(.top, 12).task { await refresh() }
    }

    private func row(_ model: CatalogModel) -> some View {
        let download: ModelDownloads.Model = model == .gor ? .gor : .lapillus
        let state = model == .gor ? app.localVoiceStates[.gor] ?? .notLoaded : app.lapillusState
        let check = status[model] ?? "Checking…"
        let result: (Check.Level, String) = switch state {
        case .failed(let error): (.problem, error)
        case .loading: (.info, "Loading…")
        default: check == "Verified" ? (.ok, check) : (check == "Verification failed" ? .problem : .info, check)
        }
        return ModelRow(name: model.name, detail: model.task + " · " + download.sizeLabel + (model == .gor ? " + Piper" : ""),
                        state: result, load: installing || state == .ready || state == .loading ? nil :
                        { install(model.rawValue, mode: "catalog") }, download: ModelDownloads.shared.status[download])
    }
}
