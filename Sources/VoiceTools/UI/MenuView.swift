import SwiftUI

/// The menu bar panel: a quick launcher. One line per track, what's playing, the last three runs.
struct MenuView: View {
    @Bindable var app: AppState
    @EnvironmentObject var updates: Updates
    @Environment(\.openWindow) private var openWindow

    @FocusState private var inputFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Keep the dropdown in this window. A second key window dismisses a MenuBarExtra.
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(spacing: 10) {
                VStack(spacing: 12) {
                    header
                    if let version = updates.available { updateCard(version) }
                }
                .allowsHitTesting(!app.choosingInput)
                .accessibilityHidden(app.choosingInput)
                tracksHeader
            }
            .overlay { dismissArea }
            ZStack(alignment: .topTrailing) {
                VStack(spacing: 12) {
                    content
                    footer
                }
                .opacity(app.choosingInput ? 0.35 : 1)
                .allowsHitTesting(!app.choosingInput)
                .accessibilityHidden(app.choosingInput)
                .overlay { dismissArea }
                if app.choosingInput {
                    MicrophoneDropdown(store: app.store, mic: MicrophoneStatus(app), dismiss: closeInputs)
                        .transition(.opacity.combined(with: .offset(y: -4)))
                }
            }
        }
        .padding(14)
        .frame(width: 360)
        .fixedSize(horizontal: false, vertical: true)
        .background { Palette.bg000.overlay { dismissArea } }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: app.choosingInput)
        .vpWindow()
        .onAppear {
            InputDevices.shared.refresh()
            updates.poll()
            app.refreshChecks()
        }
        .onChange(of: app.choosingInput) { _, open in
            if !open { inputFocused = true }
        }
        .onDisappear { app.choosingInput = false }
    }

    /// Intercept the first click outside the picker, including clicks over controls such as Quit.
    @ViewBuilder private var dismissArea: some View {
        if app.choosingInput {
            Button(action: closeInputs) {
                Color.clear.contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .focusable(false)
            .accessibilityHidden(true)
        }
    }

    /// Keep the launcher and footer reachable even on a laptop with many tracks.
    private var content: some View {
        let available = (NSScreen.main?.visibleFrame.height ?? 800) - (updates.available == nil ? 198 : 256)
        let height = max(160, available)
        return ViewThatFits(in: .vertical) {
            sections.fixedSize(horizontal: false, vertical: true)
            ScrollView { sections }.frame(height: height)
        }
        .frame(maxHeight: height)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var sections: some View {
        VStack(alignment: .leading, spacing: 14) {
            tracks
            if app.speaker.state != .idle { section("Now playing") { nowPlaying } }
            if !app.history.isEmpty { historySection }
            if app.worstCheck >= .warning { issuesCard }
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            MonoMark(scale: 2)
            VStack(alignment: .leading, spacing: 2) {
                Wordmark(size: 15, weight: .bold)
                HStack(spacing: 6) {
                    Rectangle().fill(headline.1).frame(width: 7, height: 7)
                    Text(headline.0).font(VPFont.caption).foregroundStyle(Palette.fgMuted)
                }
            }
            Spacer()
            if app.checking || app.parakeetState == .loading { ProgressView().controlSize(.small) }
        }
    }

    private var headline: (String, Color) {
        switch app.worstCheck {
        case .problem: ("FAIL · Needs setup", Palette.red)
        case .warning: ("WARN · Needs attention", Palette.orange)
        default: (parakeetLine, Palette.green)
        }
    }

    private var parakeetLine: String {
        switch app.parakeetState {
        case .loading: "PROC · Loading Parakeet v3…"
        case .ready: "OK · Parakeet loaded"
        default: "OK · Ready"
        }
    }

    private func updateCard(_ version: String) -> some View {
        HStack(spacing: 10) {
            Text("NEW").font(VPFont.label).tracking(0.9).foregroundStyle(Palette.green)
            Text("Version \(version) is ready").font(VPFont.body).lineLimit(1).minimumScaleFactor(0.85)
            Spacer()
            Button("Install…") { updates.check() }.buttonStyle(.vpPrimary)
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 6).fill(Palette.bg200))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(Palette.green, lineWidth: 1))
    }

    /// Problems only, in one line; the details and fixes live in the main window's Setup.
    private var issuesCard: some View {
        let issues = app.checks.filter { $0.level >= .warning }
        let worst = issues.map(\.level).max() ?? .warning
        return Button { openMain(.setup) } label: {
            HStack(spacing: 10) {
                Text(worst == .problem ? "FAIL" : "WARN").font(VPFont.label).tracking(0.9)
                    .foregroundStyle(Self.color(worst))
                VStack(alignment: .leading, spacing: 1) {
                    Text(issues.count == 1 ? issues[0].title : "\(issues.count) things need attention").font(VPFont.body)
                    Text(issues.count == 1 ? issues[0].detail : issues.map(\.title).joined(separator: " · "))
                        .font(VPFont.caption).foregroundStyle(Palette.fgMuted).lineLimit(2)
                }
                Spacer()
                Text("Fix…").font(VPFont.bodyStrong).foregroundStyle(Palette.purple)
            }
            .padding(12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .vpCard()
    }

    private var footer: some View {
        VStack(spacing: 6) {
            Hairline().padding(.bottom, 2)
            HStack(spacing: 4) {
                Button { openMain(nil) } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "macwindow").font(.system(size: 13, weight: .medium))
                        Text("Open main window")
                    }
                }
                .buttonStyle(.vpGhost)
                .help("Edit tracks, browse history, manage vocabulary and change settings")
                Spacer()
                Button { NSApp.terminate(nil) } label: { Text("Quit").foregroundStyle(Palette.fgMuted) }
                    .buttonStyle(.vpGhost)
            }
            .padding(.horizontal, -4)
            VersionLine(about: { showWindow("about") })
            .padding(.horizontal, 4)
        }
    }

    static func color(_ level: Check.Level) -> Color {
        switch level {
        case .ok: Palette.green
        case .info: Palette.cyan
        case .warning: Palette.orange
        case .problem: Palette.red
        }
    }

    private var tracksHeader: some View {
        HStack(spacing: 0) {
            SectionLabel("Tracks").fixedSize().padding(.leading, 4)
            Spacer(minLength: 4)
            MicrophoneButton(mic: MicrophoneStatus(app), expanded: app.choosingInput) {
                app.choosingInput.toggle()
            }
            .focused($inputFocused)
            .onKeyPress(.downArrow) { app.choosingInput = true; return .handled }
        }
        .padding(.bottom, 5)
    }

    private func closeInputs() {
        app.choosingInput = false
    }

    private var tracks: some View {
        VStack(spacing: 0) {
            ForEach(Array(app.store.tracks.enumerated()), id: \.element.id) { index, track in
                if index > 0 { Rectangle().fill(Palette.line).frame(height: 1) }
                Button { app.start(track) } label: {
                    TrackRow(track: track, state: app.run?.trackID == track.id ? app.run?.phase : nil)
                }
                .buttonStyle(.plain)
            }
        }
        .vpCard()
    }

    private var nowPlaying: some View {
        let speaker = app.speaker
        let (code, color): (String, Color) = switch speaker.state {
        case .paused: ("PAUSED", Palette.fgMuted)
        case .loading: ("VOICE", Palette.purple)
        default: ("READ", Palette.purple)
        }
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Rectangle().fill(color).frame(width: 7, height: 7)
                Text(code).font(VPFont.label).tracking(0.9)
                Text(speaker.state == .loading ? "···" : "\(Int(speaker.progress * 100))%")
                    .font(VPFont.caption).foregroundStyle(Palette.fgMuted)
                Spacer()
                Text(speaker.voiceLabel).font(VPFont.caption).foregroundStyle(Palette.fgMuted).lineLimit(1)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 2).fill(Palette.bg300)
                    RoundedRectangle(cornerRadius: 2).fill(Palette.purple).frame(width: geo.size.width * speaker.progress)
                }
            }
            .frame(height: 4)
            if let info = app.run?.modelInfo {
                Text(info).font(VPFont.caption).foregroundStyle(Palette.fgMuted).lineLimit(1).truncationMode(.middle)
            }
            HStack(spacing: 6) {
                if speaker.state == .loading {
                    ProgressView().controlSize(.small)
                    Text("Preparing voice…").font(VPFont.caption).foregroundStyle(Palette.fgMuted)
                } else {
                    Button(speaker.state == .paused ? "Resume" : "Pause") { speaker.togglePause() }
                        .buttonStyle(.vpPrimary)
                }
                if speaker.canGoBack {
                    Button { speaker.back() } label: { Image(systemName: "backward.end.fill") }
                        .buttonStyle(.vpIcon).help("Replay this passage")
                }
                Button("Stop") { speaker.clear() }.buttonStyle(.vpSecondary)
            }
        }
        .padding(12)
        .vpCard()
    }

    /// The last three runs, each one click from the clipboard; the rest are in the window's History.
    private var historySection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                SectionLabel("History")
                Spacer()
                Button("All \(app.historyStore.count.formatted()) →") { openMain(.activity) }
                    .buttonStyle(.plain).font(VPFont.caption).foregroundStyle(Palette.purple)
            }
            .padding(.horizontal, 4)
            VStack(spacing: 0) {
                ForEach(Array(app.history.prefix(3).enumerated()), id: \.element.id) { index, record in
                    if index > 0 { Rectangle().fill(Palette.line).frame(height: 1) }
                    HistoryRow(record: record)
                }
            }
            .vpCard()
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionLabel(title).padding(.horizontal, 4)
            content()
        }
    }

    /// Opens the main window, optionally at a section (Setup for problems).
    private func openMain(_ section: MainSection?) {
        if let section { app.mainSection = section }
        showWindow("main")
    }

    private func showWindow(_ id: String) {
        MenuBarPanel.close()
        openWindow(id: id)
        NSApp.activate(ignoringOtherApps: true)
    }
}

private struct TrackRow: View {
    let track: Track
    /// The phase of this track's run, if it's the one running.
    let state: ActiveRun.Phase?
    @State private var hovering = false
    private var recording: Bool { state == .recording }

    /// One line: colour, name, hotkeys. The pipeline is in the tooltip and the main window. A recording track
    /// shows REC in red rock; any other running track a lavender ▶.
    var body: some View {
        HStack(spacing: 8) {
            TrackMark(track: track, recording: recording)
            Text(track.name).font(VPFont.body).lineLimit(1)
                .foregroundStyle(track.enabled || state != nil ? Palette.fg : Palette.fgMuted)
            Spacer(minLength: 0)
            if recording {
                Text("REC").font(VPFont.label).tracking(0.9).foregroundStyle(Palette.red)
            } else if state != nil {
                Text("▶").font(VPFont.caption).foregroundStyle(Palette.purple)
            }
            if !track.triggers.isEmpty {
                ViewThatFits(in: .horizontal) {
                    shortcuts(limit: 2)
                    shortcuts(limit: 1)
                    shortcuts(limit: 0)
                }
                .frame(maxWidth: 154, alignment: .trailing)
                .fixedSize(horizontal: true, vertical: false)
            }
        }
        .padding(.horizontal, 12).frame(height: 34)
        .background(hovering || state != nil ? Palette.bg300 : .clear)
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .help(track.name + (track.enabled ? "" : " · Shortcuts off")
              + "\n" + track.steps.map(\.kind.chip).joined(separator: " › ")
              + track.triggers.map { "\n\($0.combo.spokenName) · \($0.mode == .hold ? "hold" : $0.mode == .once ? "press once" : "press to start and stop")" }.joined())
    }

    private func shortcuts(limit: Int) -> some View {
        HStack(spacing: 5) {
            ForEach(track.triggers.prefix(limit)) { trigger in
                Keycap(combo: trigger.combo, muted: !track.enabled)
            }
            if track.triggers.count > limit {
                Text("+\(track.triggers.count - limit)").font(VPFont.caption).foregroundStyle(Palette.fgMuted)
            }
        }
        .fixedSize()
    }
}

private struct HistoryRow: View {
    let record: RunRecord

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 0) {
                    Text("\(record.trackName) · \(record.date.shortAgo) · \(record.totalMs.msLabel)")
                        .foregroundStyle(Palette.fgMuted)
                    if record.failure != nil { Text(" · failed").foregroundStyle(Palette.orange) }
                }
                .font(VPFont.caption).lineLimit(1)
                Text(record.text).font(VPFont.body).lineLimit(1)
            }
            Spacer()
            CopyButton(help: "Copy this history entry", copy: { Clipboard.shared.copy(record.text) }) { result in
                Image(systemName: result.map { $0 ? "checkmark" : "exclamationmark.triangle" } ?? "doc.on.doc")
                    .foregroundStyle(result.map { $0 ? Palette.green : Palette.orange } ?? Palette.fgMuted)
            }
            .buttonStyle(.vpIcon)
        }
        .padding(.horizontal, 10).padding(.vertical, 7)
    }
}
