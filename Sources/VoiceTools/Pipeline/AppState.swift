import VoicePipesCore
import AVFoundation
import AppKit
import ApplicationServices
import Observation

/// What flows between steps at runtime.
enum Payload {
    case none
    /// 16 kHz mono for transcription, and the take at the microphone's own rate when there is one (Save audio).
    case audio([Float], original: OriginalAudio? = nil)
    case text(String)

    var text: String? {
        if case .text(let t) = self { return t }
        return nil
    }
}

/// Live state of the track currently running, shown in the HUD.
struct ActiveRun {
    enum Phase: Equatable { case recording, processing, speaking, done, failed(String) }

    /// Which run this is: a run that was stopped or replaced keeps its steps' results to itself (see `RunScope`).
    let id = UUID()

    let trackID: Track.ID
    let trackName: String
    let colorHex: String
    /// A Route step's title is replaced by the route Jev picked, so the HUD and Activity show it.
    var stepTitles: [String]
    var phase: Phase
    var currentStep: Int
    var stepMs: [Int?]
    var liveText = ""
    /// Which model is answering (and, for a Route step, the route Jev picked), shown under the HUD tag.
    var modelInfo: String?
    /// How to recover from a microphone error, shown separately so the tag can't cut it off.
    var recoverySuggestion: String?
    var level: Float = 0
    /// While false the microphone is still waking (a Bluetooth headset switching to call mode): the HUD says so, and
    /// REC's clock starts when it turns true.
    var micLive = true
    /// From starting the track to the first sound. A mic already hearing at the press has no wake delay.
    var micWakeMs: Int?
    var recordingStarted = Date()
    /// When processing began (on release, or at once for tracks without a microphone).
    var processingStarted = Date()
    /// Total processing time, set when the run finishes.
    var totalMs: Int?
    var heldBy: String?
    var playbackSession: String?
    /// Branch blocks (by step index): Jev's time, and the chosen branch's steps with their times, for History.
    var branchDetail: [Int: (jevMs: Int, steps: [RunRecord.StepTiming])] = [:]
    /// The run's log so far, saved with it in History.
    var log: [RunRecord.LogEntry] = []
    /// The mic a take recorded from, and the app in front when the run started (for History and the archive).
    var microphone: String?
    var app = NSWorkspace.shared.frontmostApplication?.localizedName
    /// Keep the last mic in History even if the take ends before another input becomes available.
    var microphoneUnavailable = false
    /// A dictation's original destination and the most recent Paste block's recovery action.
    var pasteTarget: PasteTarget?
    var pasteReceipt: PasteReceipt?
    /// What transcription heard and when processing began, so a run stopped mid-step can still go into History.
    var heard: String?
    var stepsStarted: Date?
    /// A trigger was pressed while this run was processing (and was ignored): the HUD says how to stop it.
    var busyPress: Date?
    /// The run as saved in History, so the HUD's "details" can open it.
    var recordID: RunRecord.ID?
    /// A step failed but passed its input through: what to say beside OK.
    var problem: String?
}

/// The run a pipeline task belongs to. Its steps only touch the HUD's run while it's still that one, so a run that
/// was stopped (or hung and finished late) can't paste, log or show over the next.
enum RunScope {
    @TaskLocal static var id: UUID?
}

@MainActor
@Observable
final class AppState {
    let store: TrackStore
    let speaker = Speaker()
    var run: ActiveRun? {
        didSet {
            if run?.phase != oldValue?.phase, let run, let event = Self.phaseEvent(run.phase) {
                // The track's id when it's a configured track, so events match `vp tracks` and `vp run`.
                emit(["event": event, "track": store.tracks.first { $0.id == run.trackID }?.slug ?? run.trackName])
            }
            if (run?.phase == .recording) != (oldValue?.phase == .recording) { updateLasso() }
        }
    }
    /// The menu bar Wrangler's lasso frame while recording (stepped at 6 fps; still under Reduce Motion).
    private(set) var lassoFrame = 0
    @ObservationIgnored private var lassoTimer: Timer?
    let historyStore: HistoryStore
    /// A plain-text copy of every run, a Markdown file a day ([settings.archive]).
    let archive: DictationArchive
    /// The newest runs, newest first (all of them are on disk: `historyStore.database`).
    var history: [RunRecord] { historyStore.recent }
    private(set) var lapillusState: LocalVoices.State = .notLoaded
    private(set) var parakeetState: ParakeetService.State = .notLoaded
    private(set) var localVoiceStates: [LocalVoiceEngine: LocalVoices.State] = [:]
    private(set) var unavailableCombos: [KeyCombo] = []
    private(set) var checks: [Check] = []
    private(set) var checking = false
    @ObservationIgnored private var recheckPending = false
    var hasOpenRouterKey = Keychain.get(SecretKey.openRouter) != nil
    /// What the main window shows; the menu bar panel sets it to jump straight to Setup.
    var mainSection: MainSection?
    /// While the input list has focus, the recording's global Escape key should close it first.
    var choosingInput = false
    /// Enabling this track would clash with another enabled track's hotkey: the main window asks what to do.
    var pendingEnable: Track.ID?
    /// Delete this track? (Asked by the main window: from the sidebar's menu and the Track menu.)
    var pendingDelete: Track.ID?

    /// The track the main window shows, if it shows one.
    var selectedTrackID: Track.ID? {
        if case .track(let id)? = mainSection, store.tracks.contains(where: { $0.id == id }) { return id }
        return nil
    }

    /// Turns a track on or off. Turning it on when another enabled track has one of its hotkeys asks first
    /// (`pendingEnable`): two enabled tracks on one hotkey means only the first would run.
    func setEnabled(_ id: Track.ID, _ on: Bool) {
        guard let index = store.tracks.firstIndex(where: { $0.id == id }) else { return }
        if on, !store.clashes(for: id).isEmpty {
            pendingEnable = id
            return
        }
        store.tracks[index].enabled = on
    }

    /// The answer to `pendingEnable`: turn the clashing tracks off and this one on, or leave it off.
    func resolveEnable(disablingOthers: Bool) {
        guard let id = pendingEnable else { return }
        pendingEnable = nil
        guard disablingOthers else { return }
        let others = Set(store.clashes(for: id).map(\.track.id))
        for i in store.tracks.indices where others.contains(store.tracks[i].id) { store.tracks[i].enabled = false }
        if let i = store.tracks.firstIndex(where: { $0.id == id }) { store.tracks[i].enabled = true }
    }

    /// Copies a track (disabled, named "… copy") and shows the copy.
    func duplicateTrack(_ id: Track.ID) {
        if let copy = store.duplicate(id) { mainSection = .track(copy) }
    }

    func deleteTrack(_ id: Track.ID) {
        guard let index = store.tracks.firstIndex(where: { $0.id == id }) else { return }
        store.tracks.remove(at: index)
        // Showing it: show the next one. With no tracks left, stay: that page offers to lay a new one.
        if mainSection == .track(id) {
            mainSection = store.tracks[safe: min(index, store.tracks.count - 1)].map { .track($0.id) } ?? .track(id)
        }
    }
    /// A voiceover being recorded (`vp record-vo`): the HUD shows its script and takes its keys.
    var voiceover: VoiceoverSession?
    /// Training a word records several takes on its own mic, outside a track run.
    var trainingMicrophone: String?

    /// The HUD's read-along card is open; remembered, so the next read-aloud opens the same way.
    var readAlong = UserDefaults.standard.bool(forKey: "hud.readAlong") {
        didSet { UserDefaults.standard.set(readAlong, forKey: "hud.readAlong") }
    }
    /// Set while the editor records a new key combo, so existing hotkeys don't fire.
    var hotkeysSuspended = false {
        didSet { registerHotkeys(for: store.tracks) }
    }

    @ObservationIgnored let parakeet = ParakeetService()
    @ObservationIgnored let hotkeys = HotkeyManager()
    /// One recorder per mic in use (`AudioInputs.system` or a name), made on first use; `observeMicrophone` keeps the
    /// ones enabled tracks use ready and closes the rest.
    @ObservationIgnored private var recorders: [String: AudioRecorder] = [:]
    @ObservationIgnored var capture: Capture?
    @ObservationIgnored private var cancelHotkey: UInt32?
    @ObservationIgnored private var speakingTrack: Track.ID?
    @ObservationIgnored let hud = HUDController()

    /// An in-progress microphone capture.
    struct Capture {
        let track: Track
        let mode: Trigger.Mode
        let live: LiveTranscriber?
        let started: Date
        let recorder: AudioRecorder
    }

    func recorder(for input: String) -> AudioRecorder {
        if let existing = recorders[input] { return existing }
        let made = AudioRecorder(input: input)
        recorders[input] = made
        return made
    }

    /// The menu shows the device actually opened for this run, which may differ from the app default.
    @discardableResult
    func startRecording(_ recorder: AudioRecorder, keepOriginal: Bool) throws -> Bool {
        let id = run?.id
        return try recorder.start(keepOriginal: keepOriginal) { [weak self] name in
            guard let self, self.run?.id == id else { return }
            if let name { self.run?.microphone = name }
            self.run?.microphoneUnavailable = name == nil
        }
    }

    /// The mic a track records from: its Microphone block's, or the app's ([settings] input).
    func input(for track: Track) -> String {
        if case .microphone(let input)? = track.steps.first?.kind, let input { return input }
        return store.input
    }

    /// Show the setup window: a first launch, or a permission is missing and setup was never finished.
    let needsOnboarding: Bool
    var choosingShortcut = false

    /// The run on show is this task's: the same track, and (inside `runSteps`) not stopped or replaced since.
    func owns(_ track: Track) -> Bool {
        guard let run, run.trackID == track.id else { return false }
        return RunScope.id.map { $0 == run.id } ?? true
    }

    /// Only for this track's run, and only in range: another run may have replaced it meanwhile.
    private func setStepMs(_ index: Int, _ ms: Int, for track: Track) {
        guard owns(track), index < (run?.stepMs.count ?? 0) else { return }
        run?.stepMs[index] = ms
    }

    /// A vp recording starts: it owns the microphone; Esc (and `vp stop`) cancel it.
    func beginAgentRecording() {
        agentRecording = true
        holdMusic(&agentHoldsMusic, true)
        agentCancelled = false
        registerCaptureEscape()
    }

    func endAgentRecording() {
        agentRecording = false
        holdMusic(&agentHoldsMusic, false)
        if let cancelHotkey { hotkeys.remove(cancelHotkey) }
        cancelHotkey = nil
    }

    /// Whether a take, or an agent's recording, has paused the music players ([settings] pause_music).
    @ObservationIgnored private var captureHoldsMusic = false
    @ObservationIgnored private var agentHoldsMusic = false

    private func holdMusic(_ holding: inout Bool, _ on: Bool) {
        guard on != holding, !on || store.pauseMusic else { return }
        holding = on
        if on { MusicPause.shared.hold() } else { MusicPause.shared.release() }
    }

    @ObservationIgnored private var registeredSignature: [String]?
    /// True while `vp listen` / `vp ask` / a vp microphone run records; hotkeys wait, `vp stop` and Esc cancel it.
    @ObservationIgnored var agentRecording = false
    @ObservationIgnored var agentCancelled = false

    /// `vp watch` connections, sent every run event.
    @ObservationIgnored var watchers: [ControlReply] = []
    /// A word `vp vocab train` asked to train; the Vocabulary page opens its training sheet.
    var pendingTraining: String?
    @ObservationIgnored private var control: ControlServer?

    func emit(_ event: [String: Any]) {
        watchers.removeAll { !$0.isOpen }
        guard !watchers.isEmpty else { return }
        var event = event
        event["at"] = ISO8601DateFormatter().string(from: Date())
        for watcher in watchers { watcher.event(event) }
    }

    private static func phaseEvent(_ phase: ActiveRun.Phase) -> String? {
        switch phase {
        case .recording: "run.recording"
        case .processing: "run.processing"
        case .speaking: "run.speaking"
        case .done, .failed: nil  // sent with their details from runSteps
        }
    }

    /// `startServices: false` renders views without hotkeys, the HUD, the microphone or models.
    init(store: TrackStore? = nil, history: HistoryStore? = nil, startServices: Bool = true) {
        self.store = store ?? TrackStore()
        historyStore = history ?? HistoryStore()
        archive = DictationArchive(database: historyStore.database)
        let fresh = startServices && (Onboarding.consumeFreshStart() || self.store.createdFresh)
        if fresh { Onboarding.shortcutPending = true }
        needsOnboarding = startServices && Onboarding.shouldShow(freshInstall: fresh)
        choosingShortcut = startServices && Onboarding.shortcutPending
        guard startServices else { return }
        archive.apply(self.store.archive)
        self.store.onArchiveChanged = { [weak self] in self?.archive.apply($0) }
        self.store.onIssuesChanged = { [weak self] in self?.refreshChecks() }
        VocabularyStore.shared.onIssuesChanged = { [weak self] in self?.refreshChecks() }
        self.store.onExternalChanges = { [weak self] in self?.showExternalChanges($0) }
        // The model pickers' measured speeds and costs come from the same runs.
        ModelInsights.historyStore = historyStore
        hud.attach(self)
        observeTracks()
        // `vp` talks to the app through this socket.
        let server = ControlServer { [weak self] cmd, args, reply in
            guard let self else { return reply.error("not_ready", "Voice Pipes is starting.") }
            self.handleControl(cmd, args, reply)
        }
        server.start()
        control = server
        Task { await prepare() }
    }

    #if SNAPSHOTS
    /// Harness only: show a run in a given state.
    func setPreviewRun(_ run: ActiveRun?) { self.run = run }
    func setPreviewChecks(_ checks: [Check]) { self.checks = checks }
    #endif

    private func prepare() async {
        _ = Clipboard.shared
        await LocalVoices.shared.observe { [weak self] engine, state in
            Task { @MainActor in
                self?.localVoiceStates[engine] = state
                self?.refreshChecks()
            }
        }
        // Load on-device voices that enabled tracks use, so the first read-aloud doesn't wait for it.
        let engines = Set(store.tracks.filter(\.enabled).flatMap(\.allSteps).compactMap { step -> LocalVoiceEngine? in
            if case .localSpeech(let engine, _, _) = step.kind { engine } else { nil }
        })
        for engine in engines { Task { try? await LocalVoices.shared.prepare(engine) } }
        if store.tracks.filter(\.enabled).flatMap(\.allSteps).contains(where: {
            if case .lapillus(nil) = $0.kind { return true }
            return false
        }) {
            Task { try? await prepareLapillus() }
        }
        // Only ask from the setup window in response to a click. Relaunch respects "Not now".
        observeMicrophone()
        if usesParakeet {
            await prepareParakeet()
        } else {
            refreshChecks()
        }
    }

    private var usesParakeet: Bool {
        store.tracks.contains { track in
            track.enabled && track.allSteps.contains { step in
                if case .parakeet = step.kind { return true }
                return false
            }
        }
    }

    func prepareLapillus() async throws {
        if lapillusState == .ready { return }
        lapillusState = .loading
        ModelDownloads.shared.track(.lapillus)
        defer { ModelDownloads.shared.finish(.lapillus); refreshChecks() }
        do {
            try await Lapillus.shared.prepare()
            lapillusState = .ready
        } catch {
            lapillusState = .failed(error.localizedDescription)
            throw error
        }
    }

    func prepareParakeet() async {
        guard parakeetState != .ready, parakeetState != .loading else { return }
        parakeetState = .loading
        refreshChecks()
        ModelDownloads.shared.track(.parakeet)
        await parakeet.load()
        ModelDownloads.shared.finish(.parakeet)
        parakeetState = await parakeet.state
        refreshChecks()
    }

    var hasJevKey = JevClient.hasKey
    /// The saved keys as Setup shows them (`sk-or-v1-••••3f9a`): read once, never the whole key.
    private(set) var openRouterKeyHint = AppState.mask(Keychain.get(SecretKey.openRouter))
    private(set) var jevKeyHint = AppState.mask(Keychain.get(SecretKey.typesafe))

    /// Why the last save of a key (by Keychain account) failed; the key field shows it.
    private(set) var keyErrors: [String: String] = [:]

    enum KeyState { case checking, valid, rejected, unreachable }
    /// The OpenRouter key's live check, or nil when there's no key or it hasn't been checked yet.
    private(set) var openRouterKeyState: KeyState?

    /// Saves (or, with an empty string, removes) the Jev key.
    func setJevKey(_ key: String) {
        keyErrors[SecretKey.typesafe] = Keychain.set(key.trimmingCharacters(in: .whitespacesAndNewlines), for: SecretKey.typesafe)
        hasJevKey = JevClient.hasKey
        jevKeyHint = Self.mask(Keychain.get(SecretKey.typesafe))
        refreshChecks()
    }

    /// Saves (or, with an empty string, removes) the OpenRouter key, then checks it.
    func setOpenRouterKey(_ key: String) {
        keyErrors[SecretKey.openRouter] = Keychain.set(key.trimmingCharacters(in: .whitespacesAndNewlines), for: SecretKey.openRouter)
        hasOpenRouterKey = Keychain.get(SecretKey.openRouter) != nil
        openRouterKeyHint = Self.mask(Keychain.get(SecretKey.openRouter))
        openRouterKeyState = nil
        checkOpenRouterKey()
        refreshChecks()
    }

    func checkOpenRouterKey() {
        guard hasOpenRouterKey, openRouterKeyState != .checking else { return }
        openRouterKeyState = .checking
        Task {
            openRouterKeyState = switch await OpenRouterClient.shared.validateKey() {
            case .valid: .valid
            case .rejected: .rejected
            case .unreachable: .unreachable
            }
        }
    }

    /// The key's prefix (up to its last `-` or `_` in the first 12 characters, e.g. `sk-or-v1-`), dots, and the
    /// last four characters. Short keys show only dots.
    nonisolated static func mask(_ key: String?) -> String? {
        guard let key = key?.trimmingCharacters(in: .whitespacesAndNewlines), !key.isEmpty else { return nil }
        let dots = String(repeating: "•", count: 12)
        guard key.count >= 16 else { return dots }
        let head = key.prefix(12)
        let prefix = head.lastIndex(where: { $0 == "-" || $0 == "_" }).map { String(head[...$0]) } ?? ""
        return prefix + dots + String(key.suffix(4))
    }

    // MARK: - Checks

    var worstCheck: Check.Level { checks.map(\.level).max() ?? .ok }

    func refreshChecks() {
        #if SNAPSHOTS
        return
        #endif
        guard !checking else {
            recheckPending = true
            return
        }
        checking = true
        Task {
            checks = await Diagnostics.run(self)
            checking = false
            if recheckPending {
                recheckPending = false
                refreshChecks()
            }
        }
    }

    /// Use the same permission guide for onboarding and recovery. Never reset an existing grant here.
    func fix(_ fix: Check.Fix) {
        switch fix {
        case .microphoneSettings, .accessibilitySettings: OnboardingController.shared.show(self)
        case .openConfig: NSWorkspace.shared.open(store.configURL)
        case .relinkCLI: CLIMaintenance.fix()
        case .editTracks: break
        }
        refreshChecks()
    }

    func copyReport() -> Bool {
        Clipboard.shared.copy(Diagnostics.report(checks, tracks: store.tracks))
    }

    // MARK: - Hotkeys

    private func observeTracks() {
        withObservationTracking {
            registerHotkeys(for: store.tracks)
        } onChange: { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                self.observeTracks()
                // A live config edit may add the first local track after launch.
                if self.parakeetState == .notLoaded, self.usesParakeet {
                    await self.prepareParakeet()
                }
            }
        }
    }

    private func observeMicrophone() {
        withObservationTracking {
            // Every mic an enabled track records from, and the app's own (`vp listen`, training a word).
            let used = Set(store.tracks.filter { $0.enabled && $0.steps.first?.kind.isMicrophone == true }.map(input(for:)) + [store.input])
            for input in used { recorder(for: input).readiness = store.microphone }
            for (input, unused) in recorders where !used.contains(input) {
                unused.readiness = .off
                if capture?.recorder !== unused { recorders[input] = nil }
            }
        } onChange: { [weak self] in
            Task { @MainActor in self?.observeMicrophone() }
        }
    }

    func prepareMicrophones() {
        for recorder in recorders.values { recorder.prepareIfNeeded() }
    }

    private func registerHotkeys(for tracks: [Track]) {
        guard !hotkeysSuspended else {
            hotkeys.unregisterAll()
            registeredSignature = nil
            return
        }
        // A config reload re-assigns the tracks even when nothing about hotkeys changed; re-registering then would
        // drop a recording's Esc and a held key's release, so skip it.
        let signature = tracks.filter(\.enabled).flatMap { track in track.triggers.map { "\(track.id)|\($0.combo.key.code)|\($0.combo.modifiers.rawValue)|\($0.mode)" } }
        guard signature != registeredSignature else { return }
        registeredSignature = signature
        var bindings: [(KeyCombo, HotkeyManager.Handler)] = []
        for track in tracks where track.enabled {
            for trigger in track.triggers {
                let id = track.id, mode = trigger.mode, label = trigger.combo.display
                bindings.append((trigger.combo, { [weak self] pressed in
                    self?.handleTrigger(trackID: id, mode: mode, pressed: pressed, label: label)
                }))
            }
        }
        unavailableCombos = hotkeys.register(bindings)
        // register() replaced every hotkey, including a reading's shortcuts and a recording's Esc.
        if readingShortcutsOn { setReadingShortcuts(true) }
        if capture != nil || agentRecording { registerCaptureEscape() }
    }

    private func registerCaptureEscape() {
        cancelHotkey = hotkeys.add(KeyCombo(key: .escape, modifiers: [])) { [weak self] pressed in
            guard let self, pressed else { return }
            if self.choosingInput { self.choosingInput = false }
            else { self.cancelCapture() }
        }
    }

    private func handleTrigger(trackID: Track.ID, mode: Trigger.Mode, pressed: Bool, label: String) {
        guard let track = store.tracks.first(where: { $0.id == trackID }) else { return }

        // A capture for this track is in progress: this press/release may end it.
        if let capture, capture.track.id == trackID {
            let ends = (mode == .hold && !pressed) || (mode != .hold && pressed)
            if ends { Task { await finishCapture() } }
            return
        }
        // `vp listen` / a vp-started run owns the microphone and the HUD until it's done; so does a voiceover.
        if agentRecording || voiceover != nil { return }
        guard pressed else { return }

        // A new push-to-talk request interrupts an app's read-aloud, including its first passage.
        if run?.playbackSession != nil, case .microphone = track.steps.first?.kind {
            speaker.clear()
            stopProcessing()
        }
        // Once: each press runs it again from the start (what it's reading stops; the new selection is read).
        if mode == .once, speakingTrack == trackID, speaker.state != .idle {
            speaker.clear()
        } else if speakingTrack == trackID, speaker.state != .idle {
            // Pressing a speaking track's trigger pauses or resumes it.
            // Still fetching the first passage: a second press means "never mind".
            speaker.state == .loading ? speaker.clear() : speaker.togglePause()
            return
        }
        guard capture == nil else { return }
        // A run still processing keeps the HUD and its paste: starting another would land in the middle of it.
        if run?.phase == .processing {
            run?.busyPress = Date()
            return
        }
        start(track, mode: mode, label: label)
    }

    private func updateLasso() {
        lassoTimer?.invalidate()
        lassoTimer = nil
        lassoFrame = 0
        guard run?.phase == .recording, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        lassoTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 6, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.lassoFrame += 1 }
        }
    }

    // MARK: - Running tracks

    func start(_ track: Track, mode: Trigger.Mode = .toggle, label: String? = nil) {
        if track.steps.first?.kind.isMicrophone == true, AVCaptureDevice.authorizationStatus(for: .audio) != .authorized {
            OnboardingController.shared.show(self)
            return
        }
        let pressed = Date()
        if let error = track.validationError {
            show(failure: error, for: track)
            return
        }
        run = ActiveRun(trackID: track.id, trackName: track.name, colorHex: track.colorHex,
                        stepTitles: track.steps.map(\.kind.title), phase: .processing, currentStep: 0,
                        stepMs: Array(repeating: nil, count: track.steps.count), heldBy: label)

        guard case .microphone = track.steps[0].kind else {
            Task { await runSteps(track, from: 0, payload: .none) }
            return
        }
        beginCapture(track, mode: mode, pressed: pressed)
    }

    private func beginCapture(_ track: Track, mode: Trigger.Mode, pressed: Date) {
        guard let id = run?.id else { return }
        let showPartial: @Sendable (String) -> Void = { [weak self] text in
            Task { @MainActor in
                guard self?.run?.id == id, self?.run?.phase == .recording else { return }
                self?.run?.liveText = text
            }
        }
        var live: LiveTranscriber?
        if track.steps.count > 1, case .parakeet(let pauseMs, let parakeetMode) = track.steps[1].kind {
            switch parakeetMode ?? .onRelease {
            case .onRelease:
                break
            case .pauseChunks:
                let transcriber = ChunkedTranscriber(parakeet: parakeet, pauseMs: pauseMs)
                transcriber.onPartial = showPartial
                live = transcriber
            case .streaming:
                live = StreamingTranscriber(parakeet: parakeet, onPartial: showPartial)
            }
        }
        let steps = track.allSteps
        if steps.contains(where: \.kind.isPaste) { run?.pasteTarget = PasteTarget.capture() }
        let recorder = recorder(for: input(for: track))
        recorder.onSamples = live.map { transcriber in { @Sendable samples in transcriber.feed(samples) } }
        // Once: the take ends at a pause (or a second press).
        let pause = mode == .once ? LevelGate(silence: Self.oncePause) : nil
        recorder.onLevel = { [weak self] level in
            pause?.add(level)
            Task { @MainActor in
                guard self?.run?.id == id, self?.run?.phase == .recording, self?.run?.liveText.isEmpty == true else { return }
                self?.run?.level = level
            }
        }
        run?.micLive = false
        recorder.onLive = { [weak self] in
            let heard = Date()
            Task { @MainActor in
                guard self?.run?.id == id, self?.run?.phase == .recording, self?.run?.micLive == false else { return }
                self?.run?.micLive = true
                self?.run?.micWakeMs = max(0, Int(heard.timeIntervalSince(pressed) * 1000))
                self?.run?.recordingStarted = heard
            }
        }
        do {
            if try startRecording(recorder, keepOriginal: steps.contains { if case .saveAudio = $0.kind { true } else { false } }) {
                run?.micLive = true
                run?.micWakeMs = 0
            }
        } catch {
            live?.cancel()
            show(error: error, for: track)
            return
        }
        // Prewarming reads the Keychain. Never put it between the hotkey and the first audio buffer.
        if steps.contains(where: \.kind.usesOpenRouter) {
            Task.detached(priority: .userInitiated) { OpenRouterClient.shared.prewarm() }
        }
        if steps.contains(where: { if case .fixWords = $0.kind { true } else { false } }) {
            _ = VocabularyStore.shared.prepareMatcher()
        }
        holdMusic(&captureHoldsMusic, true)
        let started = Date()
        capture = Capture(track: track, mode: mode, live: live, started: started, recorder: recorder)
        if let pause { endAtPause(pause, started: started) }
        run?.phase = .recording
        run?.recordingStarted = Date()
        registerCaptureEscape()
    }

    /// How long a pause ends a Once take.
    static let oncePause: TimeInterval = 1.2

    /// Ends a Once take when you stop talking; cancels it if nothing was said within 8 s; stops at 2 minutes.
    private func endAtPause(_ gate: LevelGate, started: Date) {
        Task { @MainActor [weak self] in
            while let self, let capture = self.capture, capture.started == started {
                let elapsed = Date().timeIntervalSince(started)
                if gate.done || elapsed > 120 {
                    await self.finishCapture()
                    return
                }
                if !gate.heardSpeech, elapsed > 8 {
                    self.cancelCapture()
                    return
                }
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
    }

    func cancelCapture() {
        if agentRecording { agentCancelled = true }
        guard let current = capture else { return }
        let live = current.live
        _ = current.recorder.stop()
        holdMusic(&captureHoldsMusic, false)
        live?.cancel()
        endCaptureHotkeys()
        capture = nil
        run = nil
    }

    /// How long the HUD keeps an error (or a passed-through failure) up: long enough to read and click "details".
    static let problemSeconds: Double = 8

    /// The HUD's × on an error (or a passed-through failure): closes it before it fades by itself.
    func dismissProblem() {
        guard HUDView.showsProblem(run) else { return }
        run = nil
    }

    /// The HUD's "details": History, filtered to errors, with this run open.
    func showRunDetails(_ id: RunRecord.ID) {
        mainSection = .activity
        UINav.shared.history = UINav.HistoryRequest(run: id, problems: true, expand: true)
        NotificationCenter.default.post(name: .voicePipesOpenWindow, object: "main")
        run = nil
    }

    /// Stops a run that's processing (the HUD's ×): cancels the step it's on, keeps what it had in History, and
    /// frees the HUD at once, even if the step never answers.
    func stopProcessing() {
        guard let current = run, current.phase == .processing, capture == nil else { return }
        stepWork?.cancel()
        stepWork = nil
        // A `vp say` run isn't a saved track: nothing to keep.
        if let track = store.tracks.first(where: { $0.id == current.trackID }) {
            record(track, startedAt: current.stepsStarted ?? current.processingStarted, heard: current.heard, failure: "Stopped")
        }
        emit(["event": "run.failed", "track": current.trackName, "error": "Stopped"])
        run = nil
    }

    private func endCaptureHotkeys() {
        if let cancelHotkey { hotkeys.remove(cancelHotkey) }
        cancelHotkey = nil
    }

    private func finishCapture() async {
        // Scoped from here: a stop during the final transcription must also keep the steps from running.
        guard RunScope.id == nil, let id = run?.id else { return await finishCaptureSteps() }
        await RunScope.$id.withValue(id) { await finishCaptureSteps() }
    }

    private func finishCaptureSteps() async {
        guard let capture else { return }
        let released = Date()
        self.capture = nil
        endCaptureHotkeys()
        let samples = capture.recorder.stop()
        let original = capture.recorder.takeOriginal()
        holdMusic(&captureHoldsMusic, false)
        run?.phase = .processing
        run?.processingStarted = released
        setStepMs(0, Int(released.timeIntervalSince(capture.started) * 1000), for: capture.track)

        // Ignore accidental taps. (By how long the key was held: an open microphone adds the half second before it.)
        guard released.timeIntervalSince(capture.started) > 0.25, samples.count > Int(AudioRecorder.sampleRate * 0.1) else {
            capture.live?.cancel()
            run = nil
            return
        }

        if let live = capture.live {
            if run?.trackID == capture.track.id { run?.currentStep = 1 }
            var text = (try? await live.finish()) ?? ""
            if text.isEmpty {
                // Live transcription failed or found nothing: fall back to the whole recording.
                NSLog("VoiceTools: live transcription returned nothing; transcribing the whole recording")
                text = (try? await parakeet.transcribe(samples)) ?? ""
            }
            setStepMs(1, Int(Date().timeIntervalSince(released) * 1000), for: capture.track)
            await runSteps(capture.track, from: 2, payload: .text(text), startedAt: released)
        } else {
            await runSteps(capture.track, from: 1, payload: .audio(samples, original: original), startedAt: released)
        }
    }

    /// How a run ended: its final text (what was pasted, spoken or sent), or why it stopped.
    struct RunOutcome {
        var text: String?
        var totalMs: Int
        var failure: String?
    }

    @discardableResult
    func runSteps(_ track: Track, from start: Int, payload initial: Payload, startedAt: Date = Date()) async -> RunOutcome {
        guard RunScope.id == nil, let id = run?.id, run?.trackID == track.id else {
            return await stepsOfRun(track, from: start, payload: initial, startedAt: startedAt)
        }
        return await RunScope.$id.withValue(id) { await stepsOfRun(track, from: start, payload: initial, startedAt: startedAt) }
    }

    /// The step running now, so Stop can cancel it (a cloud call ends at once).
    @ObservationIgnored private var stepWork: Task<Payload, Error>?

    private func stepsOfRun(_ track: Track, from start: Int, payload initial: Payload, startedAt: Date) async -> RunOutcome {
        var payload = initial
        var index = start
        var heard: String?
        // Stopped from the HUD (it went into History then), or replaced: nothing more from this run.
        func stopped() -> RunOutcome? {
            guard RunScope.id != nil, !owns(track) else { return nil }
            return RunOutcome(text: nil, totalMs: Int(Date().timeIntervalSince(startedAt) * 1000), failure: "Stopped")
        }
        if owns(track) {
            run?.log = prelude(track, from: start, payload: initial)
            run?.stepsStarted = startedAt
            if let text = initial.text { run?.liveText = text }
        }
        while index < track.steps.count {
            if let outcome = stopped() { return outcome }
            let step = track.steps[index]
            if owns(track) { run?.currentStep = index }
            let t0 = Date()
            do {
                let work = Task { [payload, index] in try await runLogged(step, payload: payload, track: track, depth: 0, index: index) }
                if owns(track) { stepWork = work }
                payload = try await work.value
            } catch {
                if let outcome = stopped() { return outcome }
                // Keep what the run had so far, so a dictation whose paste failed can still be copied.
                let total = record(track, startedAt: startedAt, heard: heard, failure: error.localizedDescription)
                show(error: error, for: track)
                emit(["event": "run.failed", "track": track.slug ?? track.name, "error": error.localizedDescription])
                return RunOutcome(text: run?.liveText, totalMs: total, failure: error.localizedDescription)
            }
            // A Branch's own time is Jev's; the steps it ran are listed after it with theirs.
            let jevMs = owns(track) ? run?.branchDetail[index]?.jevMs : nil
            setStepMs(index, jevMs ?? Int(Date().timeIntervalSince(t0) * 1000), for: track)
            if let outcome = stopped() { return outcome }
            if let text = payload.text {
                run?.liveText = text
                if step.kind.category == "Transcribe" {
                    heard = text
                    run?.heard = text
                }
            }
            index += 1
        }

        let total = record(track, startedAt: startedAt, heard: heard, failure: nil)
        let finalText = run?.liveText
        run?.totalMs = total
        // A step that failed and passed its input through shouldn't look like a clean run: say so, and keep it up.
        let passed = run?.log.filter { $0.status == .passedThrough } ?? []
        if let first = passed.first {
            // The model's own name, short enough to leave room for "details".
            let name = first.model.flatMap { $0.split(separator: "/").last.map(String.init) } ?? first.title
            run?.problem = "\(name) failed, passed through" + (passed.count > 1 ? " (+\(passed.count - 1))" : "")
        }
        run?.phase = .done
        emit(["event": "run.done", "track": track.slug ?? track.name, "ms": total, "text": finalText ?? ""])
        Task {
            try? await Task.sleep(for: passed.isEmpty ? .milliseconds(650) : .seconds(Self.problemSeconds))
            // A verified paste fades at the usual time. Leave a moment to click Copy on an unverified one.
            if passed.isEmpty, owns(track), let receipt = run?.pasteReceipt, receipt.state != .confirmed {
                try? await Task.sleep(for: .seconds(3))
            }
            if run?.phase == .done, owns(track) { run = nil }
        }
        return RunOutcome(text: finalText, totalMs: total, failure: nil)
    }

    // MARK: The run log

    /// One step, logged: text in and out, time, what its cloud calls used, and (Route) Jev's pick. A Branch logs
    /// itself and its steps. An LLM set to pass through on failure hands its input on (logged as such); any other
    /// failure is logged and rethrown.
    private func runLogged(_ step: Step, payload: Payload, track: Track, depth: Int, index: Int?) async throws -> Payload {
        try Task.checkCancellation()
        if case .branch = step.kind { return try await execute(step.kind, payload: payload, track: track, depth: depth) }
        let meter = UsageMeter()
        let t0 = Date()
        lastDecision = nil
        lastStepNote = nil
        // Cloud transcription's title is the bare model id; say what the step is.
        var entry = RunRecord.LogEntry(title: Self.logTitle(step.kind), category: step.kind.category, depth: depth, ms: 0,
                                       input: Self.describe(payload), status: .ok, voice: Self.logVoice(step.kind))
        func finish(_ output: Payload?) {
            entry.ms = Int(Date().timeIntervalSince(t0) * 1000)
            if let index, depth == 0, case .route = step.kind, let title = run?.stepTitles[safe: index], owns(track) { entry.title = title }
            entry.output = output.flatMap(Self.describe)
            entry.usage = meter.total ?? (Self.runsOnThisMac(step.kind) ? RunRecord.Usage(local: true) : nil)
            entry.model = meter.total?.model ?? Self.pickerID(step.kind)
            if case .speak = step.kind { entry.firstSoundMs = speaker.firstSoundMs }
            if case .localSpeech = step.kind { entry.firstSoundMs = speaker.firstSoundMs }
            if case .openRouterSpeech = step.kind { entry.firstSoundMs = speaker.firstSoundMs }
            entry.decision = lastDecision
            if let note = lastStepNote, entry.message == nil { entry.message = note }
            if owns(track) { run?.log.append(entry) }
        }
        do {
            let output = try await UsageMeter.$current.withValue(meter) {
                try await execute(step.kind, payload: payload, track: track, depth: depth)
            }
            finish(output)
            return output
        } catch {
            entry.message = error.localizedDescription
            if case .llm(_, _, .passThrough, _) = step.kind {
                NSLog("VoiceTools: \(step.kind.title) failed, passing input through: \(error)")
                entry.status = .passedThrough
                finish(payload)
                return payload
            }
            entry.status = .failed
            finish(nil)
            throw error
        }
    }

    /// A step's name in the log: what it is and which model, without words the usage column already says
    /// ("on this Mac") and without the voice (it goes with the usage, so it isn't cut off at narrow widths).
    static func logTitle(_ kind: StepKind) -> String {
        switch kind {
        case .openRouterSTT(let model): "Transcribe · \(model.split(separator: "/").last ?? "")"
        case .parakeet, .lapillus: kind.title
        case .localSpeech(let engine, _, _): "Speak · \(engine.label)"
        case .openRouterSpeech(let model, _, _): "Speak · \(model.split(separator: "/").last ?? "")"
        case .speak: "Speak · macOS voice"
        default: kind.title
        }
    }

    /// The id a model picker uses for the step's model (local models get "local:<name>").
    static func pickerID(_ kind: StepKind) -> String? {
        switch kind {
        case .lapillus(let custom): "local:" + (custom ?? "lapillus")
        case .parakeet: "local:parakeet"
        case .openRouterSTT(let model), .llm(let model, _, _, _), .openRouterSpeech(let model, _, _): model
        case .localSpeech(let engine, _, _): "local:\(engine.rawValue)"
        case .speak: "local:macos"
        default: nil
        }
    }

    static func logVoice(_ kind: StepKind) -> String? {
        switch kind {
        case .localSpeech(let engine, let voice, _): engine.voiceLabel(voice)
        case .openRouterSpeech(_, let voice, _): OpenRouterCatalog.Model.voiceLabel(voice).components(separatedBy: " (").first
        case .speak(let id, _): id.flatMap { AVSpeechSynthesisVoice(identifier: $0)?.name }
        default: nil
        }
    }

    // MARK: Steering a reading

    /// One reading action, from the HUD's keys, a global shortcut or `vp next` / `vp prev` / `vp speed`.
    func readingAction(_ action: ReadingSettings.Action) {
        switch action {
        case .stop: speaker.clear()
        case .pause: speaker.togglePause()
        case .next: speaker.seek(toSentence: min(speaker.currentSentence + 1, max(0, speaker.sentences.count - 1)))
        case .previous: speaker.seek(toSentence: max(0, speaker.currentSentence - 1))
        case .slower: speaker.setRate(speaker.rate - 0.1)
        case .faster: speaker.setRate(speaker.rate + 0.1)
        case .start: speaker.seek(toSentence: 0)
        case .end: speaker.seek(toSentence: max(0, speaker.sentences.count - 1))
        }
    }

    @ObservationIgnored private var readingShortcutIDs: [UInt32] = []
    @ObservationIgnored private var readingShortcutsOn = false

    /// [settings.reading.global]: registered only while something is being read.
    func setReadingShortcuts(_ on: Bool) {
        readingShortcutsOn = on
        readingShortcutIDs.forEach { hotkeys.remove($0) }
        readingShortcutIDs = []
        guard on else { return }
        for (action, combo) in store.reading.global {
            if let id = hotkeys.add(combo, { [weak self] pressed in if pressed { self?.readingAction(action) } }) {
                readingShortcutIDs.append(id)
            }
        }
    }

    /// A Route's pick, for its log entry (set while it runs).
    @ObservationIgnored private var lastDecision: RunRecord.Decision?
    /// A line a step leaves for its log entry (Save audio: where the file went).
    @ObservationIgnored private var lastStepNote: String?

    /// Steps that ran before `runSteps` (the recording; streamed transcription; text handed over by `vp run`).
    private func prelude(_ track: Track, from start: Int, payload: Payload) -> [RunRecord.LogEntry] {
        guard start > 0 else { return [] }
        var entries: [RunRecord.LogEntry] = []
        let recorded = run.map { $0.processingStarted.timeIntervalSince($0.recordingStarted) } ?? 0
        if track.steps.first?.kind.isMicrophone == true {
            entries.append(RunRecord.LogEntry(title: "Microphone", category: "Input", depth: 0, ms: Int(max(0, recorded) * 1000),
                                              output: String(format: "audio · %.1f s", max(0, recorded)), usage: RunRecord.Usage(local: true),
                                              status: .ok, message: "recorded while the hotkey was held or toggled",
                                              firstSoundMs: run?.micWakeMs))
            if start >= 2, let transcribe = track.steps[safe: 1] {
                entries.append(RunRecord.LogEntry(title: transcribe.kind.title, category: transcribe.kind.category, depth: 0,
                                                  ms: run?.stepMs[1] ?? 0,
                                                  input: String(format: "audio · %.1f s", max(0, recorded)), output: Self.describe(payload),
                                                  usage: RunRecord.Usage(local: true), status: .ok, message: "transcribed while you spoke"))
            }
        } else if payload.text != nil {
            entries.append(RunRecord.LogEntry(title: "Text from vp", category: "Input", depth: 0, ms: 0, output: Self.describe(payload),
                                              status: .ok, message: "handed over by `vp run`, so the track's earlier steps were skipped"))
        }
        return entries
    }

    /// A payload for the log: text (capped), "audio · 4.2 s", or nothing.
    static func describe(_ payload: Payload) -> String? {
        switch payload {
        case .text(let text): text.count > 2000 ? String(text.prefix(2000)) + "…" : text
        case .audio(let samples, _): String(format: "audio · %.1f s", Double(samples.count) / 16_000)
        case .none: nil
        }
    }

    /// Runs on this Mac with no cloud call (logged as "on this Mac").
    static func runsOnThisMac(_ kind: StepKind) -> Bool {
        switch kind {
        case .microphone, .text, .parakeet, .lapillus, .fixWords, .template, .paste, .copy, .speak, .localSpeech, .showHUD, .teleprompter,
             .saveAudio: true
        case .openRouterSTT, .llm, .route, .branch, .http, .openRouterSpeech: false
        }
    }

    /// Adds the run's text (if any) to History; returns the total time.
    @discardableResult
    private func record(_ track: Track, startedAt: Date, heard: String?, failure: String?) -> Int {
        let total = Int(Date().timeIntervalSince(startedAt) * 1000)
        guard let text = run?.liveText, !text.isEmpty, owns(track) else { return total }
        let steps = zip(run?.stepTitles ?? [], run?.stepMs ?? []).enumerated().flatMap { index, pair -> [RunRecord.StepTiming] in
            // The microphone's time is how long you spoke, not processing.
            guard let ms = pair.1, !(index == 0 && track.steps.first?.kind.isMicrophone == true) else { return [] }
            return [RunRecord.StepTiming(title: pair.0, ms: ms, category: track.steps[safe: index]?.kind.category)]
                + (run?.branchDetail[index]?.steps ?? [])
        }
        let spokenMs = track.steps.first?.kind.isMicrophone == true ? run?.stepMs.first ?? nil : nil
        let saved = RunRecord(trackName: track.name, colorHex: track.colorHex, date: Date(), text: text, totalMs: total, steps: steps,
                              heard: heard == text ? nil : heard, failure: failure, log: run?.log,
                              microphone: run?.microphone, app: run?.app, spokenMs: spokenMs)
        historyStore.add(saved)
        run?.recordID = saved.id
        archive.write()
        return total
    }

    /// A take's file name: when it was recorded, sortable.
    private static let takeStamp: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd-HHmmss"
        return f
    }()

    private func execute(_ kind: StepKind, payload: Payload, track: Track, depth: Int = 0) async throws -> Payload {
        let nested = depth > 0
        switch kind {
        case .microphone:
            throw PipelineError.misplacedInput

        case .teleprompter(let countdown, let folder, let format, let output, let input):
            let script = VoiceoverScript(try text(of: payload))
            guard !script.tokens.isEmpty else { throw PipelineError.noText }
            guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else { throw RecorderError.permission }
            let directory = FolderPanel.url(folder.trimmingCharacters(in: .whitespaces).isEmpty ? TeleprompterOutput.defaultFolder : folder)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let stamp = Self.takeStamp.string(from: Date())
            let out = directory.appendingPathComponent("\(track.slug ?? "voiceover")-\(stamp).\(format)")
            let result = try await recordVoiceover(script: script, title: track.name, out: out, countdown: countdown, input: input)
            guard result.accepted else { throw PipelineError.voiceoverCancelled }
            switch output {
            case .timings: return .text(result.timings.flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? "")
            case .transcript: return .text(result.heard.map(\.word).joined(separator: " "))
            case .audio: return .text(result.audio.path)
            }

        case .text(let sources):
            for source in sources {
                if let text = await TextCapture.read(source) { return .text(text) }
            }
            throw PipelineError.noText

        case .lapillus(let custom):
            guard case .audio(let samples, _) = payload else { throw PipelineError.expected(.audio) }
            if let custom { return .text(try await Lapillus(custom: custom).transcribe(samples)) }
            try await prepareLapillus()
            return .text(try await Lapillus.shared.transcribe(samples))

        case .parakeet:
            guard case .audio(let samples, _) = payload else { throw PipelineError.expected(.audio) }
            return .text(try await parakeet.transcribe(samples))

        case .openRouterSTT(let model):
            guard case .audio(let samples, _) = payload else { throw PipelineError.expected(.audio) }
            return .text(try await OpenRouterClient.shared.transcribe(wav: WAV.encode(samples), model: model))

        case .llm(let model, let prompt, _, let vocabulary):
            if owns(track) { run?.modelInfo = String(model.split(separator: "/").last ?? "") }
            return .text(try await complete(model: model, prompt: prompt, input: try text(of: payload), vocabulary: vocabulary ?? true))

        case .route(let routes):
            let input = try text(of: payload)
            guard !routes.isEmpty else { throw PipelineError.noRoutes }
            let t0 = Date()
            let chosen: Int
            let label: String
            var jevMs: Int?
            var confidence = 0.0
            do {
                let pick = try await JevClient.shared.chooseRoute(input: input, routes: routes)
                chosen = pick.index
                jevMs = Int(Date().timeIntervalSince(t0) * 1000)
                confidence = pick.probability
                label = "Jev \(jevMs!) ms → \(routes[chosen].name) \(Int(pick.probability * 100))%"
            } catch {
                // Without Jev the first route still answers, so the track keeps working.
                NSLog("VoiceTools: Jev routing failed, using the first route: \(error)")
                chosen = 0
                label = "Jev failed → \(routes[0].name)"
            }
            let route = routes[chosen]
            lastDecision = RunRecord.Decision(kind: "route", question: nil, chosen: route.name, confidence: jevMs == nil ? nil : confidence,
                                              jevMs: jevMs ?? Int(Date().timeIntervalSince(t0) * 1000),
                                              others: routes.indices.filter { $0 != chosen }.map { routes[$0].name })
            let model = route.model.split(separator: "/").last ?? ""
            if let index = run?.currentStep, owns(track), index < (run?.stepTitles.count ?? 0) {
                run?.stepTitles[index] = "\(label) · \(model)"
                run?.modelInfo = "\(route.name) → \(model) · " + (jevMs.map { "Jev \($0) ms \(Int(confidence * 100))%" } ?? "Jev failed")
            }
            return .text(try await complete(model: route.model, prompt: route.prompt, input: input, vocabulary: route.vocabulary ?? true))

        case .branch(let question, let branches):
            let input = try text(of: payload)
            guard !branches.isEmpty else { throw PipelineError.noBranches }
            let t0 = Date()
            var chosen = 0
            var confidence: Double?
            do {
                let pick = try await JevClient.shared.choose(input: input, question: question, options: branches.map { ($0.name, $0.when) })
                chosen = pick.index
                confidence = pick.probability
            } catch {
                // Without Jev the first branch runs, so the track keeps working.
                NSLog("VoiceTools: Jev branching failed, taking the first branch: \(error)")
            }
            let jevMs = Int(Date().timeIntervalSince(t0) * 1000)
            let branch = branches[chosen]
            let pick = confidence.map { "Jev \(jevMs) ms → \(branch.name) \(Int($0 * 100))%" } ?? "Jev failed → \(branch.name)"
            let index = run?.currentStep ?? 0
            if !nested, owns(track), index < (run?.stepTitles.count ?? 0) {
                run?.stepTitles[index] = "Branch · \(pick)"
                run?.modelInfo = pick
                run?.branchDetail[index] = (jevMs, [])
            }
            if owns(track) {
                run?.log.append(RunRecord.LogEntry(
                    title: "Branch · \(pick)", category: kind.category, depth: depth, ms: jevMs, input: Self.describe(payload),
                    decision: RunRecord.Decision(kind: "branch", question: question, chosen: branch.name, confidence: confidence, jevMs: jevMs,
                                                 others: branches.indices.filter { $0 != chosen }.map { branches[$0].name }),
                    status: .ok, message: branch.steps.isEmpty ? "no steps: the text passed through" : nil))
            }
            // The branch's steps, as a little track of their own (an LLM that fails can pass its input through).
            var current: Payload = .text(input)
            for step in branch.steps {
                let s0 = Date()
                current = try await runLogged(step, payload: current, track: track, depth: depth + 1, index: nil)
                if !nested, owns(track) {
                    run?.branchDetail[index]?.steps.append(RunRecord.StepTiming(title: "\(branch.name) › \(step.kind.title)",
                                                                              ms: Int(Date().timeIntervalSince(s0) * 1000),
                                                                              category: step.kind.category))
                }
                if let text = current.text, owns(track) { run?.liveText = text }
            }
            return current

        case .http(let url, let method, let headers, let body, let field):
            return .text(try await HTTPStep.run(input: try text(of: payload), url: url, method: method,
                                                headers: headers, bodyTemplate: body, responseField: field))

        case .template(let template):
            return .text(Template.render(template, input: try text(of: payload)))

        case .fixWords:
            let matcher = await VocabularyStore.shared.prepareMatcher().value
            return .text(matcher.apply(try text(of: payload)))

        case .paste(let restore):
            let input = try text(of: payload)
            guard !input.isEmpty else { return payload }
            do {
                let receipt = try await Clipboard.shared.paste(input, restore: restore, target: run?.pasteTarget)
                if owns(track) {
                    run?.pasteReceipt = receipt
                    if case .copied(let reason?) = receipt.state { lastStepNote = "\(reason). Copied to clipboard." }
                }
            } catch {
                if case PasteError.notTrusted = error { refreshChecks() }
                throw error
            }
            return payload

        case .copy:
            Clipboard.shared.copy(try text(of: payload))
            return payload

        case .speak(let voiceID, let rate):
            let input = try text(of: payload)
            speakingTrack = track.id
            if owns(track) { run?.phase = .speaking }
            await speaker.speakSystem(input, voiceID: voiceID, rate: rate, label: track.name)
            speakingTrack = nil
            return .none

        case .localSpeech(let engine, let voice, let rate):
            let input = try text(of: payload)
            speakingTrack = track.id
            if owns(track) { run?.phase = .speaking }
            defer { if speakingTrack == track.id { speakingTrack = nil } }
            try await speaker.speakLocal(input, engine: engine, voice: voice, rate: rate, label: track.name)
            return .none

        case .openRouterSpeech(let model, let voice, let rate):
            let input = try text(of: payload)
            speakingTrack = track.id
            if owns(track) { run?.phase = .speaking }
            defer { if speakingTrack == track.id { speakingTrack = nil } }
            try await speaker.speakCloud(input, model: model, voice: voice, rate: rate, label: track.name)
            return .none

        case .saveAudio(let folder, let format, let output):
            guard case .audio(let samples, let original) = payload else { throw PipelineError.expected(.audio) }
            let audio = original ?? OriginalAudio(samples: samples, sampleRate: AudioRecorder.sampleRate)
            let directory = FolderPanel.url(folder.trimmingCharacters(in: .whitespaces).isEmpty ? AudioFileFormat.defaultFolder : folder)
            let stamp = Self.takeStamp.string(from: Date())
            let out = directory.appendingPathComponent("\(track.slug ?? "recording")-\(stamp).\(format.rawValue)")
            // Off the main thread: an hour of FLAC or an MP3 encode takes a while.
            try await Task.detached {
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                try AudioFileWriter.write(audio.samples, sampleRate: audio.sampleRate, format: format, to: out)
            }.value
            lastStepNote = "saved \(out.path) · \(Int(audio.sampleRate / 1000)) kHz"
            if owns(track) { run?.liveText = "Saved \(out.lastPathComponent)" }
            emit(["event": "audio.saved", "track": track.slug ?? track.name, "path": out.path])
            return output == .audio ? payload : .text(out.path)

        case .showHUD:
            let shown = try text(of: payload)
            if owns(track) { run?.liveText = shown }
            try? await Task.sleep(for: .seconds(3))
            return payload
        }
    }

    /// The shared vocabulary in an LLM's instructions: where `{{vocabulary}}` is, else appended as a glossary when
    /// `append` (a step can turn that off: a strong model often spells names right and the list only adds tokens).
    static func withVocabulary(_ prompt: String, append: Bool, glossary: [String]) -> String {
        let list = glossary.joined(separator: ", ")
        if prompt.contains("{{vocabulary}}") { return prompt.replacingOccurrences(of: "{{vocabulary}}", with: list) }
        guard append, !glossary.isEmpty else { return prompt }
        return prompt + "\n\nGlossary (always use these exact spellings): " + list + "."
    }

    /// An LLM call as the LLM step makes it: the shared vocabulary rides along as a glossary, so the model keeps
    /// your spellings; `{{input}}` in the prompt places the text, otherwise it's sent as the user message.
    private func complete(model: String, prompt: String, input: String, vocabulary: Bool) async throws -> String {
        let instructions = Self.withVocabulary(prompt, append: vocabulary, glossary: VocabularyStore.shared.glossary)
        if prompt.contains("{{input") {
            return try await OpenRouterClient.shared.complete(model: model, system: nil, user: Template.render(instructions, input: input))
        }
        return try await OpenRouterClient.shared.complete(model: model, system: instructions, user: input)
    }

    private func text(of payload: Payload) throws -> String {
        guard let text = payload.text else { throw PipelineError.expected(.text) }
        return text
    }

    private func show(error: Error, for track: Track) {
        show(failure: error.localizedDescription, for: track, suggestion: (error as? RecorderError)?.recoverySuggestion)
    }

    private func show(failure message: String, for track: Track, suggestion: String? = nil) {
        if run == nil || run?.trackID != track.id {
            run = ActiveRun(trackID: track.id, trackName: track.name, colorHex: track.colorHex,
                            stepTitles: track.steps.map(\.kind.title), phase: .processing, currentStep: 0,
                            stepMs: Array(repeating: nil, count: track.steps.count))
        }
        run?.recoverySuggestion = suggestion
        run?.phase = .failed(message)
        let id = run?.id
        Task {
            try? await Task.sleep(for: .seconds(Self.problemSeconds))
            // Only this failure: a run started since keeps the HUD.
            if case .failed = self.run?.phase, self.run?.id == id { self.run = nil }
        }
    }
}

enum PipelineError: LocalizedError {
    case misplacedInput
    case noText
    case expected(DataKind)
    case noRoutes
    case noBranches
    case voiceoverCancelled

    var errorDescription: String? {
        switch self {
        case .misplacedInput: "Microphone can only be the first step."
        case .noText: "No text found (nothing selected and clipboard empty)."
        case .expected(let kind): "This step expected \(kind.rawValue) input."
        case .noRoutes: "Route · Jev needs at least one route."
        case .noBranches: "Branch · Jev needs at least one branch."
        case .voiceoverCancelled: "Voiceover cancelled."
        }
    }
}

extension StepKind {
    var usesOpenRouter: Bool {
        switch self {
        case .openRouterSTT, .llm, .route, .openRouterSpeech: true
        default: false
        }
    }
}
