import VoicePipesCore
import AVFoundation
import AppKit
import ApplicationServices

/// One row in the Checks list.
struct Check: Identifiable {
    enum Level: Int, Comparable {
        case ok, info, warning, problem
        static func < (a: Level, b: Level) -> Bool { a.rawValue < b.rawValue }
    }

    /// Something the user can click to fix it.
    enum Fix { case microphoneSettings, accessibilitySettings, editTracks, openConfig, relinkCLI }

    let id = UUID()
    let level: Level
    let title: String
    let detail: String
    var fix: Fix?

    var symbol: String {
        switch level {
        case .ok: "checkmark.circle.fill"
        case .info: "info.circle.fill"
        case .warning: "exclamationmark.triangle.fill"
        case .problem: "xmark.octagon.fill"
        }
    }
}

/// Requirement checks shown in the panel: permissions, models, keys and track configuration.
@MainActor
enum Diagnostics {
    static func run(_ app: AppState) async -> [Check] {
        var checks: [Check] = configChecks(app.store.issues, file: app.store.configURL)
            + configChecks(VocabularyStore.shared.issues, file: ConfigPaths.vocabulary)
        if !CLIMaintenance.brokenLinks.isEmpty {
            checks.append(Check(level: .warning, title: "vp points at a moved app",
                                detail: CLIMaintenance.brokenLinks.map(\.path).joined(separator: ", ")
                                    + " still lead to the old app. Make the links writable and click Fix to retry.",
                                fix: .relinkCLI))
        }
        let tracks = app.store.tracks.filter(\.enabled)
        let steps = tracks.flatMap(\.allSteps).map(\.kind)

        if steps.contains(where: { if case .microphone = $0 { true } else { false } }) {
            switch AVCaptureDevice.authorizationStatus(for: .audio) {
            case .authorized:
                checks.append(Check(level: .ok, title: "Microphone", detail: "Allowed"))
            case .notDetermined:
                checks.append(Check(level: .info, title: "Microphone", detail: "Click Fix to set up your microphone.", fix: .microphoneSettings))
            default:
                checks.append(Check(level: .problem, title: "Microphone blocked",
                                    detail: "Click Fix to check microphone access.",
                                    fix: .microphoneSettings))
            }
            let used = Set(tracks.filter { $0.steps.first?.kind.isMicrophone == true }.map(app.input(for:)))
            let missing = used.filter { !AudioInputs.isConnected($0) }.sorted()
            if used.contains(where: { AudioInputs.resolve($0) == nil }) {
                checks.append(Check(level: .warning, title: "No microphone available",
                                    detail: "Connect a microphone or choose an input in System Settings → Sound."))
            } else if !missing.isEmpty {
                checks.append(Check(level: .info, title: missing.count == 1 ? "\(missing[0]) isn't connected" : "\(missing.count) mics aren't connected",
                                    detail: "Tracks that use \(missing.count == 1 ? "it" : missing.joined(separator: ", ")) record from \(AudioInputs.label(AudioInputs.system)) until it's back."))
            }
        }

        checks.append(AXIsProcessTrusted()
            ? Check(level: .ok, title: "Accessibility", detail: "Allowed (paste and read selected text)")
            : Check(level: .problem, title: "Accessibility needed",
                    detail: "For pasting and reading selected text. Click Fix to open the setup guide.",
                    fix: .accessibilitySettings))

        if steps.contains(where: { if case .parakeet = $0 { true } else { false } }) {
            switch app.parakeetState {
            case .ready: checks.append(Check(level: .ok, title: "Parakeet v3", detail: "Loaded on this Mac"))
            case .loading: checks.append(Check(level: .info, title: "Parakeet v3", detail: "Loading (first run downloads about \(ModelDownloads.Model.parakeet.sizeLabel))…"))
            case .notLoaded: checks.append(Check(level: .info, title: "Parakeet v3", detail: "Loads on first use"))
            case .failed(let error): checks.append(Check(level: .problem, title: "Parakeet v3 failed", detail: error))
            }
        }

        if steps.contains(where: { if case .lapillus(nil) = $0 { true } else { false } }) {
            let (level, detail) = SetupView.modelState(app.lapillusState)
            checks.append(Check(level: level, title: "Lapillus v2", detail: detail))
        }

        let localEngines = Set(steps.compactMap { kind -> LocalVoiceEngine? in
            if case .localSpeech(let engine, _, _) = kind { engine } else { nil }
        })
        for engine in LocalVoiceEngine.allCases where localEngines.contains(engine) {
            switch app.localVoiceStates[engine] ?? .notLoaded {
            case .ready: checks.append(Check(level: .ok, title: engine.label, detail: "Loaded on this Mac"))
            case .loading: checks.append(Check(level: .info, title: engine.label, detail: "Downloading / loading (first time only)…"))
            case .notLoaded: checks.append(Check(level: .info, title: engine.label, detail: "Loads on first use"))
            case .failed(let error): checks.append(Check(level: .problem, title: "\(engine.label) failed", detail: error))
            }
        }

        // Keys are optional: without one, only the tracks that need it can't run (the sidebar tags them NEEDS KEY), so
        // a missing key is information, not a problem that turns the menu bar icon into a warning.
        if steps.contains(where: \.usesOpenRouter) {
            if !app.hasOpenRouterKey {
                let names = tracks.filter(\.requiresOpenRouter).map(\.name)
                if !names.isEmpty {
                    checks.append(Check(level: .info, title: "No OpenRouter key (optional)",
                                        detail: "\(names.joined(separator: ", ")) \(names.count == 1 ? "uses" : "use") cloud models and won't run until you add one in Setup → OpenRouter. Everything else works without it.",
                                        fix: .editTracks))
                }
            } else {
                switch await OpenRouterClient.shared.validateKey() {
                case .valid: checks.append(Check(level: .ok, title: "OpenRouter", detail: "Key valid"))
                case .rejected: checks.append(Check(level: .problem, title: "OpenRouter key rejected",
                                                    detail: "Replace it in Voice Pipes → Setup → OpenRouter.", fix: .editTracks))
                case .unreachable: checks.append(Check(level: .warning, title: "OpenRouter unreachable",
                                                       detail: "Can't reach openrouter.ai. Cloud steps will fail until it's back."))
                }
            }
        }

        if steps.contains(where: { if case .route = $0 { true } else { false } }), !app.hasJevKey {
            checks.append(Check(level: .info, title: "No Jev key (optional)",
                                detail: "Route steps use their first route until you add a TypeSafe (Jev) key in Setup.", fix: .editTracks))
        }

        for combo in app.unavailableCombos {
            checks.append(Check(level: .warning, title: "\(combo.display) unavailable",
                                detail: "Another app has this shortcut. Pick a different trigger.", fix: .editTracks))
        }
        for combo in app.store.conflicts {
            checks.append(Check(level: .warning, title: "\(combo.display) used twice",
                                detail: "Only the first track with it will run.", fix: .editTracks))
        }
        for track in tracks {
            if let error = track.validationError {
                checks.append(Check(level: .warning, title: track.name, detail: error, fix: .editTracks))
            }
            if track.triggers.isEmpty {
                checks.append(Check(level: .info, title: track.name, detail: "No trigger. Run it from the panel or add one."))
            }
        }
        return checks
    }

    static func report(_ checks: [Check], tracks: [Track]) -> String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
        var lines = ["Voice Pipes \(version) — \(Host.current().localizedName ?? "Mac") — \(ISO8601DateFormatter().string(from: Date()))",
                     "macOS \(ProcessInfo.processInfo.operatingSystemVersionString)"]
        for c in checks {
            let mark = ["ok  ", "info", "WARN", "FAIL"][c.level.rawValue]
            lines.append("\(mark)  \(c.title): \(c.detail)")
        }
        lines.append("Tracks:")
        for t in tracks {
            let triggers = t.triggers.map { "\($0.combo.display) (\($0.mode.rawValue))" }.joined(separator: ", ")
            lines.append("  \(t.enabled ? "on " : "off") \(t.name) [\(triggers)]: \(t.steps.map(\.kind.chip).joined(separator: " › "))")
        }
        return lines.joined(separator: "\n")
    }

    /// config.toml / vocabulary.toml problems: one check for errors (the file isn't applied) and one for warnings.
    static func configChecks(_ issues: [ConfigIssue], file: URL) -> [Check] {
        let name = file.lastPathComponent
        var checks: [Check] = []
        let errors = issues.filter { $0.severity == .error }, warnings = issues.filter { $0.severity == .warning }
        if !errors.isEmpty {
            checks.append(Check(level: .problem, title: "\(name) not applied",
                                detail: errors.prefix(3).map(\.description).joined(separator: "\n")
                                    + (errors.count > 3 ? "\n…and \(errors.count - 3) more. `vp config check` lists them." : "")
                                    + "\nThe last good version is still running.",
                                fix: .openConfig))
        }
        if !warnings.isEmpty {
            checks.append(Check(level: .warning, title: "\(name): \(warnings.count) warning\(warnings.count == 1 ? "" : "s")",
                                detail: warnings.prefix(3).map(\.description).joined(separator: "\n"), fix: .openConfig))
        }
        return checks
    }
}
