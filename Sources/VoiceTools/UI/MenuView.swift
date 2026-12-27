import SwiftUI

/// The menu bar panel: a quick launcher. One line per track, what's playing, the last three runs.
struct MenuView: View {
    @Bindable var app: AppState
    @EnvironmentObject var updates: Updates
    @Environment(\.openWindow) private var openWindow

    /// The panel is as tall as its content (no scrolling).
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            if let version = updates.available { updateCard(version) }
            tracksSection
            if app.speaker.state != .idle { section("Now playing") { nowPlaying } }
            if !app.history.isEmpty { historySection }
            if app.worstCheck >= .warning { issuesCard }
            Rectangle().fill(Palette.line).frame(height: 1)
            footer
            VersionLine().padding(.horizontal, 4)
        }
        .padding(14)
        .frame(width: 360)
        .fixedSize(horizontal: false, vertical: true)
        .background(Palette.bg000)
        .vpWindow()
        .onAppear {
            InputDevices.shared.refresh()
            updates.poll()
            app.refreshChecks()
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
        HStack(spacing: 4) {
            Button("Open Voice Pipes…") { openMain(nil) }
                .buttonStyle(.vpGhost)
                .help("Tracks, history and setup in a full window")
            Button { app.copyReport() } label: { Image(systemName: "doc.on.clipboard") }
                .buttonStyle(.vpIcon)
                .help("Copy a report for troubleshooting")
            Button {
                openWindow(id: "about")
                NSApp.activate(ignoringOtherApps: true)
            } label: { Image(systemName: "info.circle") }
                .buttonStyle(.vpIcon)
                .help("About Voice Pipes \(updates.version)")
            Spacer()
            Button { NSApp.terminate(nil) } label: { Text("Quit").foregroundStyle(Palette.fgMuted) }
                .buttonStyle(.vpGhost)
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

    private var tracksSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 0) {
                SectionLabel("Tracks").fixedSize()
                Spacer(minLength: 8)
                MicrophoneMenu(store: app.store, mic: MicrophoneStatus(app))
            }
            .padding(.horizontal, 4)
            tracks
        }
    }

    private var tracks: some View {
        VStack(spacing: 0) {
            ForEach(Array(app.store.tracks.enumerated()), id: \.element.id) { index, track in
                if index > 0 { Rectangle().fill(Palette.line).frame(height: 1) }
                Button { app.start(track) } label: {
                    TrackRow(track: track, state: app.run?.trackID == track.id ? app.run?.phase : nil)
                }
                .buttonStyle(.plain)
                .opacity(track.enabled ? 1 : 0.4)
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
        openWindow(id: "main")
        NSApp.activate(ignoringOtherApps: true)
    }
}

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

private struct MicrophoneMenu: View {
    @Bindable var store: TrackStore
    let mic: MicrophoneStatus

    private var micColor: Color {
        if mic.name == nil { return Palette.orange }
        switch mic.source {
        case .fallback: return Palette.orange
        case .recording: return Palette.red
        default: return Palette.purple
        }
    }

    var body: some View {
        Menu {
            InputPicker.forApp(store).picker(mic.source == .recording ? "Default after recording" : "Voice Pipes input")
                .pickerStyle(.inline)
            Picker("Keep Microphone Ready", selection: $store.microphone) {
                ForEach(MicReadiness.allCases) { option in
                    Text(option == .afterUse ? "After use (5 min)" : option.label).tag(option)
                }
            }
            .pickerStyle(.menu)
        } label: {
            HStack(spacing: 5) {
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
                Text(mic.name ?? "No microphone").lineLimit(1).truncationMode(.middle)
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
            }
            .font(VPFont.caption)
            .foregroundStyle(Palette.purple)
            .contentShape(Rectangle().inset(by: -4))
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .accessibilityLabel("Microphone")
        .accessibilityValue(mic.detail)
        .accessibilityHint("Choose the default input for Voice Pipes")
        .help(mic.detail)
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
            Rectangle().fill(recording ? Palette.red : Palette.track(track.colorHex)).frame(width: 7, height: 7)
            Text(track.name).font(VPFont.body).lineLimit(1)
            Spacer(minLength: 8)
            if recording {
                Text("REC").font(VPFont.label).tracking(0.9).foregroundStyle(Palette.red)
            } else if state != nil {
                Text("▶").font(VPFont.caption).foregroundStyle(Palette.purple)
            }
            ForEach(track.triggers) { trigger in Keycap(text: trigger.combo.display) }
        }
        .padding(.horizontal, 12).frame(height: 34)
        .background(hovering || state != nil ? Palette.bg300 : .clear)
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .help(track.steps.map(\.kind.chip).joined(separator: " › ")
              + track.triggers.map { "\n\($0.combo.display): \($0.mode == .hold ? "hold" : $0.mode == .once ? "press once" : "press to start and stop")" }.joined())
    }
}

private struct HistoryRow: View {
    let record: RunRecord
    @State private var copied = false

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
            Button {
                Clipboard.shared.copy(record.text)
                copied = true
            } label: {
                Image(systemName: copied ? "checkmark" : "doc.on.doc").foregroundStyle(copied ? Palette.green : Palette.fgMuted)
            }
            .buttonStyle(.vpIcon)
            .help(copied ? "Copied" : "Copy")
        }
        .padding(.horizontal, 10).padding(.vertical, 7)
    }
}
