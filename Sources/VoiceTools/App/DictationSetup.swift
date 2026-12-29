import VoicePipesCore
import ApplicationServices
import AVFoundation
import Foundation

/// The first-run window and agents answer the same question. Can a shortcut dictate locally
/// and paste right now? A missing cloud key or a voice that's still downloading never blocks it.
struct DictationSetup {
    enum State: String {
        case microphone, restricted, accessibility, config, track, shortcut
        case chooseShortcut = "choose_shortcut"
        case noInput = "no_input", loading, failed, ready
    }

    let mic: AVAuthorizationStatus
    let trusted: Bool
    let model: ParakeetService.State
    let track: Track?
    let trigger: Trigger?
    let hasInput: Bool
    let configValid: Bool
    var choosingShortcut = false

    /// Never invite a test that would run a cloud, HTTP, clipboard or voiceover track on a customized Mac.
    static func isLocalDictation(_ track: Track) -> Bool {
        guard track.validationError == nil, track.steps.count >= 3,
              case .microphone = track.steps[0].kind, case .parakeet = track.steps[1].kind,
              case .paste = track.steps.last?.kind else { return false }
        return track.steps.dropFirst(2).dropLast().allSatisfy {
            if case .fixWords = $0.kind { return true }
            return false
        }
    }

    static func localTrack(in tracks: [Track], unavailable: Set<KeyCombo>) -> (Track?, Trigger?) {
        var candidate: Track?
        for track in tracks where track.enabled && isLocalDictation(track) {
            if let trigger = track.triggers.first(where: { !unavailable.contains($0.combo) }) {
                return (track, trigger)
            }
            if candidate == nil { candidate = track }
        }
        return (candidate, nil)
    }

    var permissionsGranted: Bool { mic == .authorized && trusted }

    var state: State {
        if mic == .restricted { return .restricted }
        if mic != .authorized { return .microphone }
        if !trusted { return .accessibility }
        if !configValid { return .config }
        if track == nil { return .track }
        if trigger == nil { return .shortcut }
        if choosingShortcut { return .chooseShortcut }
        if !hasInput { return .noInput }
        switch model {
        case .ready: return .ready
        case .failed: return .failed
        case .notLoaded, .loading: return .loading
        }
    }

    var microphoneStatus: String {
        switch mic {
        case .authorized: "allowed"
        case .notDetermined: "not_requested"
        case .denied: "denied"
        case .restricted: "restricted"
        @unknown default: "unknown"
        }
    }

    var next: String {
        switch state {
        case .microphone:
            return mic == .notDetermined
                ? "Click Set up microphone, then Allow in the macOS prompt."
                : "Turn on Voice Pipes in System Settings → Privacy & Security → Microphone."
        case .restricted:
            return "Microphone access is restricted on this Mac. Check Screen Time or contact your administrator."
        case .accessibility:
            return "Open Accessibility and switch on Voice Pipes. If missing, drag the app icon into the list."
        case .config: return "Check config.toml with vp config check. The last working tracks are still in use."
        case .track: return "No enabled local dictation track. Check your tracks in the main window."
        case .shortcut: return "Click Change and choose an available shortcut for local dictation."
        case .chooseShortcut:
            return "Keep \(trigger?.combo.spokenName ?? "your shortcut") or click Change, then click Continue."
        case .noInput: return "Connect a microphone or select an input in System Settings → Sound."
        case .loading: return "Leave Voice Pipes running while the local transcription model loads."
        case .failed: return "Check your connection and click Retry to load the transcription model."
        case .ready:
            guard let trigger else { return "" }
            let keys = trigger.combo.spokenName
            switch trigger.mode {
            case .hold: return "Hold \(keys), say a sentence, then release."
            case .toggle: return "Press \(keys), say a sentence, then press it again."
            case .once: return "Press \(keys), say a sentence, then pause."
            }
        }
    }

    var report: [String: Any] {
        var result: [String: Any] = [
            "ready": state == .ready, "state": state.rawValue, "next": next,
            "microphone": microphoneStatus, "accessibility": trusted ? "allowed" : "required",
            "input_available": hasInput, "config_valid": configValid,
        ]
        if let track { result["track"] = track.slug ?? track.name }
        if let trigger { result["shortcut"] = "\(KeyNames.format(trigger.combo)) \(trigger.mode.rawValue)" }
        return result
    }
}

extension AppState {
    func dictationSetup(mic: AVAuthorizationStatus = AVCaptureDevice.authorizationStatus(for: .audio),
                        trusted: Bool = AXIsProcessTrusted()) -> DictationSetup {
        let (track, trigger) = DictationSetup.localTrack(in: store.tracks,
                                                        unavailable: store.conflicts.union(unavailableCombos))
        let input = track.map(input(for:)) ?? store.input
        return DictationSetup(mic: mic, trusted: trusted, model: parakeetState, track: track,
                              trigger: hotkeysSuspended ? nil : trigger,
                              hasInput: InputDevices.shared.resolved(input) != nil,
                              configValid: !store.issues.contains { $0.severity == .error },
                              choosingShortcut: choosingShortcut)
    }
}
