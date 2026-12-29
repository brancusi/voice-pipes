# VoicePipesCore

Link the SwiftPM library product to run local speech inside a macOS app. It has no HUD, hotkey registration, paste access, menu item, account or RPC service. The app controls when to listen and what to do with a transcript.

In the client's package manifest, add `.package(name: "VoicePipes", path: "../voice-pipes")` to dependencies and `.product(name: "VoicePipesCore", package: "VoicePipes")` to the app target. For a published revision use a URL and a pinned revision instead. No copying of Swift source is required.

## Integration

Include a microphone usage description, the audio-input entitlement for hardened builds and a host permission request. Create a microphone and reader on the main actor, keep them alive and prepare the selected recognizer ahead of the first take.

```swift
import VoicePipesCore

@MainActor final class Dictation {
    let microphone = Microphone()
    let reader = ReadAloud()

    func begin() throws {
        reader.stop()
        try microphone.start()
    }

    func finish(language: SpeechLanguage) async throws -> String {
        let audio = microphone.finish()
        guard !audio.isEmpty else { return "" }
        return try await Speech.transcribe(audio, language: language)
    }
}
```

Pause other media at the trigger before calling begin. On release call finish with the language selected when the take began. For click-to-talk, poll `heardSpeech` and `finishedSpeaking` with a no-speech timeout and a maximum duration. Use `cancel()` on abandoned takes. The default microphone uses the system input and closes between takes. Pass a device name to `Microphone(input:)` for a preferred input.

- `try await Speech.prepare(.english)` loads Parakeet TDT v3 via FluidAudio. Input is mono Float32 at 16 kHz.
- `try await Speech.prepare(.easternArmenian)` verifies Lapillus and Gor. Lapillus needs macOS 15+. The first Gor install uses uv, Python 3.12 and a hash-pinned Piper runtime.
- `try await reader.speak(text, armenian: false)` uses macOS English speech. Set armenian to true for Gor or call `Speech.synthesize` for raw mono 22,050 Hz output. Stop the reader when interrupting playback.

## How Voice Pipes uses the target

VoiceTools imports this same target. It uses the package-level recorder, HAL input, silence gate, Parakeet service, streaming and chunked transcribers, word timings, model catalog, Lapillus and Gor. It keeps track routing, readiness preferences, history, UI and advanced playback in the executable. Client processes share files on disk and manage their own live audio and inference sessions. The `vp` CLI remains the interface to the running Voice Pipes app for clients that need configured tracks.

Run `swift test`, `DEV=1 ./build.sh` and `python3 Tools/check_setup.py` at the repository root. Test client apps against the same checkout. No microphone is opened by the library tests.
