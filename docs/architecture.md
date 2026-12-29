# Architecture

The Swift package builds the VoiceTools menu bar executable and the [VoicePipesCore library](voice-pipes-core.md). The library uses FluidAudio and native macOS frameworks. Sparkle and TOMLDecoder stay in the app target.

## Code map

| Area | Files | Responsibility |
|---|---|---|
| App | `App/VoiceToolsApp.swift` | Scenes: `MenuBarExtra` (panel) and the `Window("Voice Pipes")`. Menu bar icon reflects the run state / an update. |
| Model | `Model/Track.swift` | `Track`, `Trigger`, `Step`, `StepKind` (every block, with input/output `DataKind`, titles, catalog, defaults), `ParakeetMode`, `LocalVoiceEngine`. |
| | `Model/TrackStore.swift` | Loads/saves `tracks.json`; one-time migrations; trigger conflict detection. |
| | `Model/HistoryStore.swift` | `RunRecord`; `HistoryStore` keeps the newest 200 runs in memory and the count. |
| | `Model/HistoryDatabase.swift` | `history.sqlite`: every run ever (the record as JSON + filter columns), FTS5 trigram search, `step_models` for measured speeds; WAL so `vp` reads while the app writes; imports `history.json` once. |
| | `Model/DictationArchive.swift` | `[settings.archive]`: appends each run to `<folder>/YYYY-MM-DD.md`. Catches up from `history.sqlite` by `seq` (cursor in `UserDefaults`, `archive.throughSeq`), so a folder that can't be written loses nothing; writes after each run and retries every minute. Files go in `YYYY/MM/`; `rebuild` (`vp history archive`) rewrites each day whole from History. |
| | `Model/Vocabulary.swift` | `VocabularyEntry`, `VocabularyStore` (`vocabulary.toml`) and the compiled `FixWords` matcher. |
| | `Model/KeyCombo.swift` | Hotkeys as Carbon key codes + modifiers; layout-aware key names; key code for a character. |
| Setup | `App/DiskImageInstall.swift` | Offers a safe copy to Applications before starting services on a read-only disk image. |
| | `App/DictationSetup.swift`, `UI/Onboarding.swift` | One readiness report for the welcome window, agent API and `vp setup`. The Accessibility helper provides a draggable bundle URL. |
| Engine | `Pipeline/AppState.swift` | The runtime: hotkey registration, trigger semantics, mic capture, step execution, checks. |
| Hotkeys | `Hotkeys/HotkeyManager.swift` | Carbon `RegisterEventHotKey` (press *and* release events, no Accessibility needed). |
| Audio | `Sources/VoicePipesCore/AudioRecorder.swift`, `Sources/VoicePipesCore/HALInput.swift` | Input-only HAL unit on the mic → 16 kHz mono Float32; `AudioInputs` lists mics by name; one recorder per mic in use (`AppState.recorders`), each kept open between takes with a 0.5 s preroll (`MicReadiness`); `cut()` for back-to-back takes; WAV encoder. |
| | `Sources/VoicePipesCore/ParakeetService.swift` | Parakeet v3 load/transcribe; `LiveTranscriber` protocol with `ChunkedTranscriber` and `StreamingTranscriber`. |
| | `Sources/VoicePipesCore/PauseChunker.swift` | Splits live audio at pauses (pure logic). |
| | `Audio/LocalVoices.swift` | Pocket TTS and Supertonic-3: lazy load, streaming synthesis, Supertonic voice downloads. |
| | `Audio/VocabularyTrainer.swift` | Audio augmentation + transcription to collect mishearings. |
| Services | `Services/OpenRouterClient.swift` | Transcription (multipart), chat completions, speech (MP3), key validation, connection pre-warm. |
| | `Services/OpenRouterCatalog.swift` | OpenRouter model list (3 merged queries), daily disk cache, prices, voice labels. |
| | `Services/JevClient.swift` | TypeSafe Jev: batched yes/no judgments and Route choices, with backoff. |
| | `Services/HTTPStep.swift` | The HTTP block and `Template`. |
| | `Services/Keychain.swift` | Generic-password items under `io.github.brancusi.voice-tools`. |
| System I/O | `IO/Clipboard.swift`, `IO/PasteTarget.swift` | Clipboard history, selection copy (⌘C), destination checks, paste (⌘V) and recovery. |
| | `IO/TextCapture.swift` | Selected text and page text via the Accessibility API. |
| | `IO/Speaker.swift` | Read-aloud playback for all three engine families, with pause/resume/progress. |
| UI | `UI/Theme.swift` | The design system in code: `Palette` (Sundown / Daylight, follows the system appearance; the HUD stays dark), `VPFont` (SF Mono scale), button styles, `Keycap`, `SectionLabel`, `vpCard()`, `vpWindow()`, pipeline category colours. Source of truth: the Voice Pipes design system artifact. |
| Config | `Config/ConfigFile.swift` | config.toml ⇄ tracks: a tolerant reader with path-qualified errors and "did you mean", and the canonical commented writer. `VocabularyFile.swift` the same for vocabulary.toml; `ConfigSchema.swift` the JSON Schemas; `KeyNames.swift` hotkeys as text; `ConfigPaths.swift` paths, backups and the 1 s FileWatcher. |
| Control | `Control/ControlServer.swift` | The unix socket `vp` talks to (one JSON-line request, JSON-line events and one result or error). `AgentAPI.swift` every command, over the real pipeline (`runSteps` returns a `RunOutcome` and emits events for `vp watch`); `OpenRouterLogin.swift` OAuth PKCE. |
| CLI | `CLI/CLI.swift`, `Commands.swift`, `Install.swift` | `vp`: the same binary run under that name (`Entry` in VoiceToolsApp.swift checks argv[0]). TOON output (`Toon.swift`), offline file commands, `AppClient` for the rest; PATH install, the agent skill and the Claude Code hook. |
| | `UI/Components.swift` | Shared design-system pieces: cards, check codes, `VPSegmented`, `VPTextField`, checkboxes, filter chips, the wordmark, `PixelHeadline` (bundled Silkscreen), track palette colours. |
| | `UI/Wrangler.swift`, `UI/WranglerArt.swift` | The mascot drawn crisp at whole-pixel scales; the art is a generated 20 × 30 grid per pose, converted exactly from the design system's SVGs. |
| | `UI/AboutView.swift` | The About window: the pixel sundown scene with the Wrangler, version, hotkeys, release notes, updates. |
| | `UI/MenuView.swift` | Menu bar launcher, track shortcuts, recent results and the main window action. Long lists scroll while the header and footer stay visible. |
| | `UI/MicrophoneMenu.swift`, `UI/InputPicker.swift` | The themed microphone dropdown and the Setup and block pickers share `InputDevices`. `MicrophoneStatus` supplies the status-item tooltip and panel label. |
| | `UI/MainWindow.swift` | Main window: Tracks / History / Vocabulary / Setup; activation-policy switching. |
| | `UI/TrackEditorView.swift` | Track editor, step rows, per-block configuration, key recorder. |
| | `UI/ModelPicker.swift` | Unified model picker (on-device + OpenRouter) and OpenRouter voice picker. |
| | `UI/TrainWordSheet.swift` | Vocabulary training flow. |
| | `UI/HUD.swift` | The floating status tag (`NSPanel`, click-through). |
| Updates | `Updates/Updates.swift` | Sparkle controller + 5-minute feed poll + notifications. |
| | `Updates/Diagnostics.swift` | The Checks list, one-click permission fixes, the copyable report. |
| | `UI/MenuBarGlyph.swift` | The menu bar icon: the Wrangler as an 18 × 18 template image (idle, update, three lasso frames while recording). |
| | `UI/SetupView.swift` | Setup: checks, connections and keys, on-device models, Appearance (Auto / Daylight / Sundown), updates. |
| Tools | `Tools/` | Icon renderer (`make_icon.swift` paints the 32-px pixel mark into every iconset size), update-key generator, appcast writer, `jev.sh` (Jev from the shell). |

## How a track runs

```
hotkey press/release ──► AppState.handleTrigger
        │  capture in progress for this track? → toggle press / hold release ends it
        │  this track is speaking? → pause / resume (or cancel while still loading)
        ▼
AppState.start(track)
        │  first step Microphone? → beginCapture       otherwise → runSteps(from: 0, payload: .none)
        ▼
beginCapture: remember the paste destination, start audio, register Esc, prepare OpenRouter and Fix words as needed
              if step 2 is Parakeet in chunk/stream mode, a LiveTranscriber is fed audio while you talk
        ▼  (release / second press)
finishCapture: stop mic; ignore < 0.25 s; live transcriber → finish (falls back to whole-clip if it fails/empty)
        ▼
runSteps: for each step, execute(kind, payload) → payload   (Payload = .none | .audio([Float]) | .text(String))
          per-step timings → HUD + History; a failing step stops the run (LLM can pass its input through) and its
          text so far still goes to History. Each run has an id, set as the task-local `RunScope.id`; steps touch
          `app.run` only while it's still theirs (`owns(track)`), so a run stopped from the HUD's × (`stopProcessing`
          cancels the current step) or one that hangs and answers late can't paste or show over the next. Triggers
          are ignored while a run is processing.
```

Steps are typed by `StepKind.input` / `.output` (`DataKind`), and `Track.validationError` rejects a mismatched
chain before it runs. Output steps (paste, copy, HUD) return their input so tracks can keep going.

## Speech-to-text

- **Parakeet** (`ParakeetService`): FluidAudio `AsrManager` with Parakeet TDT 0.6B v3, loaded at launch if any track
  uses it. Each call gets a fresh `TdtDecoderState`; clips under 1 s are zero-padded.
- **Modes** (`ParakeetMode`, stored optional so pre-0.2 tracks decode as *On release*):
  - *On release* — transcribe the whole recording; 40–140 ms for 4–33 s of speech on an M5 Max.
  - *Chunk at pauses* — `PauseChunker` cuts at pauses (threshold from 10th/90th-percentile frame levels over the
    last 3 s; chunks ≥ 3 s, ≤ 14 s); `ChunkedTranscriber` transcribes chunks in order while recording.
  - *Streaming* — FluidAudio `SlidingWindowAsrManager` (11 s windows, 2 s context) on the already-loaded models.
- **OpenRouter** (`OpenRouterClient.transcribe`): WAV upload, multipart, on release.

Measurements made *On release* the default.

## Text-to-speech

`Speaker` plays three engine families with one control surface (state, progress, pause/resume, clear):

| Engine | How it plays |
|---|---|
| macOS voices | `AVSpeechSynthesizer`; progress from word callbacks. |
| OpenRouter | Text split into passages (first ≤ 240 chars for a fast start, then ≤ 1,200); each fetched as MP3 while the previous one plays (`AVAudioPlayer`, rate for speed). |
| On-device (Pocket TTS, Supertonic-3) | Generated audio is scheduled on an `AVAudioPlayerNode` → `AVAudioUnitTimePitch` (speed) as it arrives; Pocket streams 80 ms frames, Supertonic returns a passage at a time. The run waits for the last buffer to play. |

Speed is applied at playback for every engine, because only some providers honour a `speed` parameter.

## Vocabulary

- `VocabularyStore` prepares a reusable `FixWords` matcher off the main thread during recording or on first use.
  Edits and successful file reloads invalidate it. The case-insensitive regex includes every Heard-as phrase (and each spelling
  itself), longest first, with Unicode letter/number lookarounds for whole-word matching and `\s+` between words.
  Matches are mapped back to their entry and replaced with the spelling; an all-lowercase spelling is capitalised
  after a sentence end unless *always exact*.
- `VocabularyTrainer`: Parakeet is deterministic, so variety comes from the audio — 30 variants per take
  (speed by resampling, gain, seeded noise, lead-in silence), plus optional Pocket/Supertonic renditions resampled
  to 16 kHz. Results are normalised (lowercase, punctuation stripped), counted, and compared with the spelling.
- `JevClient.judgeReplacements` sends each candidate as a Jev *noul* (yes/no) question, 25 per request, requests
  in parallel; `≥ 0.6` is pre-ticked.

## Routing

A `route(routes:)` step sends the text to Jev as one `choice` question: each route's name is an option and its
*Use when…* text that option's criteria. The chosen route's model and prompt then run through the same call as an
LLM step (glossary included). The step's title in the live run is replaced with the pick and Jev's time, so the HUD
and History show it. If Jev fails (no key, network), the first route runs.

## Persistence and migrations

`TrackStore` decodes `tracks.json`; enums with associated values use Swift's synthesized `Codable`
(`{"parakeet": {"chunkOnPauseMs": 500, "mode": "onRelease"}}`). New associated values are added as **optionals**
so old files still decode. If decoding fails, the file is moved aside, never overwritten.

One-time migrations run at load, each guarded by a `UserDefaults` flag:

| Flag | Version | Change |
|---|---|---|
| `migration.readAloudPocket.v1` | 0.5.1 | "Read aloud" Speak step → Pocket TTS (speed kept) |
| `migration.fixWords.v1` | 0.6.0 | Insert Fix words after the first transcription step |

## Windows, focus and permissions

- The app is `LSUIElement` (no Dock icon). While the main window is open it switches to `.regular` so it's in the
  Dock and ⌘Tab, and back to `.accessory` when it closes; the window never hides on deactivate.
- The HUD is a borderless, non-activating `NSPanel` at `.statusBar` level. It accepts clicks while its buttons show,
  including **Copy to clipboard** for an unconfirmed paste.
- Paste and selection capture post synthetic ⌘V/⌘C from a **private** event source after the trigger's modifiers
  are released, using the key code that types `v`/`c` in the current layout. They require Accessibility; without
  it, paste throws a visible error and leaves the text on the clipboard.
- A dictation with a Paste block remembers the front app and asks for its focused field asynchronously.
  A missing response gets a short retry. Editors supporting `AXManualAccessibility` get up to three seconds
  to expose their field while the user speaks. A known button, password field or disabled control stops immediately.
  Before posting to that app, check the destination again. When the app or known field has changed, keep the
  result on the clipboard. An editor with no Accessibility information can still receive ⌘V. Each paste has its
  own `PasteReceipt`. Confirm it in the background only if the caret moved as expected and the inserted range
  matches. Otherwise offer Copy on the HUD. Clipboard restoration checks the pasteboard change count so a later
  copy wins, and consecutive pastes share the original snapshot.
- Global hotkeys use Carbon and need no permission. Esc is registered only while recording.

See [Gotchas](gotchas.md) for why each of these is the way it is.

## Checks

`Diagnostics.run` produces the Checks list on demand (panel open, Setup, key changes, model state changes):
microphone and Accessibility status, Parakeet and on-device voice state, OpenRouter key validity (`/api/v1/key`),
hotkeys taken by other apps, duplicate hotkeys, track validation errors, tracks without triggers. A permission
**Fix** opens the welcome window. Only a click requests microphone access. The Accessibility button opens
the specific System Settings pane with a nonactivating floating panel. The panel offers a file URL drag,
a Finder fallback and instructions for adding the app with **+**. Recheck when activated and while the window
is open. A permission fix never clears an existing grant.

`vp setup` starts the installed copy. `vp setup --check` sends the same request without launching or focusing
the app. `DictationSetup` selects a local microphone → Parakeet → zero or more Fix words → Paste track.
It checks the actual registered trigger, input resolution, config errors and model state. No cloud keys or
speech models gate the optional practice field. Fresh installs remember `choose_shortcut` across restarts
until the person confirms the binding. Existing installs can revisit it through **Run setup again…**.
The optional practice check matches a completed local run with the text inserted in the welcome window.

## Installation and skills

`Tools/install.sh` verifies the disk image’s app and staged copy, using the release identity, bundle ID and
Gatekeeper. The app provides both command aliases. `CLIMaintenance` runs only for installed copies, repairs
writable stale links and refreshes opted-in skills. The CLI and app share ownership checks. Claude Code
uses `~/.claude` and Codex discovers `~/.agents`. A second file in `~/.codex` registers a duplicate. Migrate only
known generated text after the shared copy succeeds. A digest footer distinguishes unedited generated text
from user changes. It is an ownership hint, not an authenticity check. Keep symlinks, custom files and unrelated
hook entries intact. The Claude Code hook is opt-in.

## Testing approach

Run `python3 Tools/check_setup.py` after a local app build for offline CLI and installer checks. For native logic with the Command Line Tools, use temporary harnesses to compile
the relevant source files with a `main.swift` (e.g. `FixWords` cases, `PauseChunker` on synthetic audio,
`TrackStore` migrations on a *copy* of the real `tracks.json`), or a scratch SwiftPM package that depends on the
local FluidAudio checkout for model benchmarks. Views can be checked by rendering an `NSHostingView` off-screen.

## Look

The UI follows the Voice Pipes design system (Sundown palette, SF Mono, the pixel organ-pipe mark, the Wrangler);
`UI/Theme.swift`, `UI/HUD.swift`, `UI/MenuBarGlyph.swift` and `Tools/make_icon.swift` implement it.

### Menu bar interactions

The microphone list lives inside the `MenuBarExtra` window so opening it keeps keyboard focus in the panel.
`InputDevices` observes Core Audio device and default changes without starting capture. Its name-based choices
include a disconnected saved input. `MicrophoneStatus` uses the active session or recorder during a take.
The dropdown writes `TrackStore.input` and `TrackStore.microphone`, the same settings as Setup. It leaves
per-block choices and the current capture alone.

`AppState.choosingInput` lets both SwiftUI and the global recording hotkey dismiss the list on Escape.
Closing the panel resets it. Test both keyboard paths, outside clicks over tracks and Quit, hot-plugging a
selected device, keyboard scrolling, and changing the app default during a recording. Use a temporary
`TrackStore` and history database for fixtures. Check both appearances with the native panel, especially
shortcuts with several modifiers and multiple triggers.

## Driving the UI from vp

`UI/UINav.swift` holds one-shot requests (`editor`, `history`, `vocabulary`, `setupSection`,
`openRoute`, `focus`) and a `flash`. `vp open` (AgentAPI `openWindow`) validates against the model, sets a request
and opens the window; the page that owns the state takes the request on appear or when it changes, scrolls with a
`ScrollViewReader`, and the element's `.vpFlash(key)` outlines it. Fields opt in with `.focusKey(name)` (config
names). Pages report back (expanded step, open routes, focused field, filter, sheet) for `vp ui`. The menu bar panel
is opened by clicking the status item's button (`MenuBarPanel`). A config reload keeps step/route/trigger identities
(`Track.adoptIdentities`) and reports what changed, which `showExternalChanges` turns into flashes and an editor
request.

## Branches

`StepKind.branch(question:branches:)` holds `[Branch]`, each with its own `[Step]`, so a track is a tree.
`AppState.execute` asks Jev (`JevClient.choose`) and runs the chosen branch's steps with the same `execute`
(nested: true keeps the top-level step title and History detail, `ActiveRun.branchDetail`). Output type is the
branches' common output (`none` when they differ, valid only as the last block); `Track.chainError` type-checks
branches from text, recursively. Config: `[[track.step.branch]]` / `[[track.step.branch.step]]`, written by
`ConfigFile.write(_:table:indent:)` recursively. Reloads keep branch and nested step identities
(`Track.adoptIdentities`); `StepKind.normalized` blanks ids for comparisons. `Track.allSteps` flattens for checks.

## Model download progress

`ModelDownloads` measures each model's folder on disk (FluidAudio streams into `<file>.partial` there) three times
a second while it loads: a forward-only fraction against measured totals, MB/s, and "preparing" once bytes stop
near the end. FluidAudio's own progress callbacks restart per internal operation, so they aren't used for the bar.

## Model pickers

`ModelBrowser` (in `AnchoredPanel`, shared with the step picker) ranks models with `ModelInsights`: paragraph cost
from catalogue prices only in a known unit (per char for speech, per second or per hour for transcription with a
1-cent threshold, tokens for LLMs; a curated `unit` overrides), exact transcription cost from run logs when present;
speeds as the median of the last 20 log entries for the model (`LogEntry.model`, `firstSoundMs`); quality from
`Resources/model-ratings.json` (Artificial Analysis, bucketed; refresh per release). `ModelInsights.value` is the one
Best value formula; unknown cost and unrated sink. On this Mac is pinned on top in every sort.
