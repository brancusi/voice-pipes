# Voice Pipes

Hold **Option–Space**, talk and release to paste at your cursor. Select text and press **Option–R** to hear
it. Both work on your Mac without an account or an API key. Apple silicon and macOS 14 or later required.

## Install

**With Claude Code or OpenAI Codex**, paste this into a local Mac session:

```
Install Voice Pipes on this Mac using https://voicepipes.app/install.md and check dictation setup.
```

The [agent guide](website/public/install.md) works from the website before the agent has the skill.
Only a session with access to your Mac can install the app.

**With Finder**, [download the disk image](https://github.com/brancusi/voice-tools-releases/releases/latest/download/Voice-Pipes.dmg),
drag **Voice Pipes** to **Applications** and open it from there.

**With Terminal**, install the signed app, `vp` command and skill in one go:

```sh
curl -fsSL https://voicepipes.app/install.sh | /bin/bash
```

### First launch

1. Choose **Set up microphone** and click **Allow**. The system input stays ready with a half-second buffer
   in memory. Bluetooth mics open on demand. Choose **Keep microphone ready → Off** to release the mic between takes.
2. Choose **Open Accessibility**. Turn on **Voice Pipes** so it can paste and read selections. If it’s missing,
   drag the helper’s icon into the list or click **+** and select Voice Pipes in Applications.
3. Keep **Option–Space** for Fast dictation or click **Change…** and press your preferred shortcut.
   Choose **Continue**.

The first launch downloads about 1 GB for Parakeet and Pocket TTS in the background.
Try your shortcut in the practice box. When your sentence appears, the guide confirms **Dictation worked.**
Choose **Done** to finish or skip practice. Check with `vp setup --check --json`. See the [illustrated walkthrough](https://voicepipes.app/setup)
and [install options](docs/user-guide.md#install-from-a-terminal).

A track is a shortcut and a series of steps. Start with local dictation or speech, change individual blocks,
or build your own. New installs leave **Clean dictation** and **Quick answer** off. Add an OpenRouter key
and enable those shortcuts only if you want cloud models. Existing tracks keep their settings.

## Config and the command line

Tracks, hotkeys and settings live in `~/.config/voice-pipes/config.toml` (commented TOML with a JSON Schema; saves
apply within a second), the vocabulary in `vocabulary.toml` beside it. `vp`, the command-line tool (Setup → Command line and agents), runs tracks, speaks, listens, transcribes and manages keys, config and history, agent-first
(TOON output, `help[]` hints). An agent skill teaches Claude Code, Codex and others to use it. See the
[user guide](docs/user-guide.md#the-config-file).

## A quick tour

- **[Menu bar panel](docs/user-guide.md#the-menu-bar-icon)** — hover over the icon to see your mic. Click the
  mic beside **Tracks** to pick an input and decide how long it stays open. Run a track, control playback or
  copy a recent result. Click the version for About and release notes. See the
  [illustrated microphone guide](https://voicepipes.app/docs/menu-bar).
- **Open main window** — **Tracks** (build and edit pipelines), **History**
  (every run's text, kept on disk, searchable and copyable), **Vocabulary** (words transcription gets wrong, with training), **Setup**
  (checks, keys, on-device models, updates). While it's open the app is in the Dock and ⌘Tab.
- **HUD** — a small translucent tag at the bottom of the screen: `■ REC 00:04`, `PROC 312ms`, `OK 186ms`,
  `READ 42%`. It never takes focus. While something is read aloud it has pause, stop and a read-along card, and
  takes the keys (Esc, Space, j/k, h/l) without bringing Voice Pipes forward.

## Documentation

| | |
|---|---|
| [User guide](docs/user-guide.md) | Tracks, triggers, every building block, Vocabulary and training, the HUD, Setup |
| [Architecture](docs/architecture.md) | How the code is organised and how a track runs, file by file |
| [Building and releasing](docs/releasing.md) | Local builds, signing, the release pipeline, secrets and keys |
| [Gotchas](docs/gotchas.md) | macOS, OpenRouter, FluidAudio and Jev lessons learned the hard way |
| [Website](website/README.md) | The voicepipes.app site: build, deploy, writing docs and blog posts |
| [Release notes](RELEASE_NOTES.md) | What changed in each version |

## Build

```sh
DEV=1 ./build.sh           # → build/Voice Pipes.app, for local iteration
python3 Tools/check_setup.py # offline smoke tests in a disposable home
./build.sh                 # → dist/Voice-Pipes-<VERSION>-arm64.zip
```

Needs macOS 14+ and Swift 6; the Command Line Tools are enough (no Xcode). Releases are cut by pushing a
`v<VERSION>` tag — see [Building and releasing](docs/releasing.md).

A local build isn't signed with the release Developer ID, so macOS treats it as a different app: it asks for
Microphone and Accessibility again and has its own Keychain entries.

## Repositories

- [`brancusi/voice-pipes`](https://github.com/brancusi/voice-pipes) — this source.
- [`brancusi/voice-tools-releases`](https://github.com/brancusi/voice-tools-releases) (public) — signed app ZIPs, disk images,
  terminal installer and update feed.

## License

MIT — see [LICENSE](LICENSE). Bundled dependencies and fonts keep their own licences, listed in
[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md). 
## Third-party models

Voice Pipes downloads models for the enabled starters at launch and others on demand. No models are bundled. Parakeet TDT v3 (NVIDIA, CC-BY-4.0),
Pocket TTS (Kyutai, CC-BY-4.0) and Supertonic-3 (OpenRAIL++), via [FluidAudio](https://github.com/FluidInference/FluidAudio)'s
Core ML conversions. Check each licence before commercial use.

### Eastern Armenian on Apple silicon

In **Setup → On this Mac**, load Lapillus and Gor, or paste a supported Hugging Face repository URL and click **Install**. In a track, choose **Lapillus v2** for Transcribe (on release) or **Gor** for Speak. Both run locally. Any later HTTP or cloud steps still send their configured data.

```sh
vp models local
vp models install https://huggingface.co/kuberstar-com/lapillus-v2-coreml
vp models install gor
vp transcribe recording.wav --model lapillus
echo 'Բարև։ Ինչո՞վ կարող եմ օգնել ձեզ։' | vp say --model gor
```

Lapillus requires macOS 15+. Gor needs [uv](https://docs.astral.sh/uv/) for its one-time Python 3.12 and Piper setup. Allow roughly 1 GB of free space plus Python. Model files live in `~/Library/Application Support/VoiceTools/Models`. To repair a corrupt installation, quit the app, move the affected model folder aside and repeat the install. **Supported languages** shows the tested catalog and checks the installed files. **Available** means a model is listed for download. **Verified** means every model file on this Mac matches the pinned hashes. **Verification failed** means files are missing or changed. Use **Check files** or `vp models show gor` to recheck. The signed manifest in `Sources/VoiceTools/Audio/SupportedModels.swift` records revisions, files and SHA-256 digests. Update those pins only after testing the model.

### Trying your own models

Use only sources you trust. In Setup select **Try Piper** or **Try Lapillus**, enter an absolute path or a Hugging Face link and click **Try model**. Imports stay separate under Custom. They carry an **Experimental** label and a local fingerprint to detect later changes. Quality may vary.

- `vp models install /path/to/voice.onnx --try piper` accepts a 22,050 Hz Piper file with adjacent `.onnx.json`, or a Hugging Face link to the ONNX file. Choose Piper and the imported voice in Speak, or use `vp say --model piper --voice <custom-id> "Hello"`.
- `vp models install /path/to/model --try lapillus` accepts a local folder or repository matching the Lapillus v2 Core ML layout and decoder. Choose it in Transcribe, or use `vp transcribe recording.wav --model <custom-id>`. Other architectures need additional adapters.

A session ID passed to `vp say --session <id>` lets an app interrupt just its own playback with `vp stop --session <id>`.

- [Lapillus v2](https://huggingface.co/kuberstar-com/lapillus-v2-coreml) by Davit Ghazaryan, derived from NVIDIA stt_hy_fastconformer_hybrid_large_pc, converted by KUBERSTAR. Unmodified weights, [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/).
- [Gor v3](https://huggingface.co/davit312/piper-TTS-Armenian) by davit312 (GPL-2.0), run by [Piper](https://github.com/OHF-Voice/piper1-gpl) as a separate local process. Model and runtime are downloaded separately.
