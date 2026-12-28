---
title: "Install Voice Pipes"
nav: "Install"
description: "Use Claude Code or Codex, drag the Mac app into Applications or install from Terminal. Allow two permissions, check local dictation, repair or uninstall."
order: 2
---

Voice Pipes comes ready for local dictation and reading aloud. You need two Mac permissions and an internet
connection for the first download. Parakeet (483 MB) and Pocket TTS (530 MB) total about 1 GB.
You can skip accounts, keys, notifications, the practice sentence and every cloud feature.

## Requirements

Apple silicon (M1 or later), macOS 14 or later and a microphone for live dictation. A Mac mini may need a
headset or USB mic. File transcription and speech output work without a mic.

## Install with an agent

Paste this into **Claude Code** or **OpenAI Codex** running on your Mac:

```
Install Voice Pipes on this Mac using https://voicepipes.app/install.md and check dictation setup.
```

The [agent instructions](/install.md) cover installation, permissions, verification and repair. Your agent may
ask to run a local command. A chat or cloud runner with no access to your Mac can only give you the steps.
If you already have the app, ask the agent to check it with `vp setup --json`.

## Install with Finder

1. [Download Voice Pipes](https://github.com/brancusi/voice-tools-releases/releases/latest/download/Voice-Pipes.dmg)
   and open the disk image.
2. Drag **Voice Pipes** onto **Applications**. Open it from Applications, then eject the disk image.
   If you open the app on the disk first, choose **Install and Open**. If a copy already exists,
   **Show in Finder** locates it without replacing it.
3. [Allow Microphone and Accessibility](/setup#permissions). The app links its command-line tool and adds
   the skill for agents it finds. You can use the app without opening Terminal.

## The one-line installer

```sh
curl -fsSL https://voicepipes.app/install.sh | /bin/bash
```

Run this once from Terminal. It also works for repairs. To inspect the script first, open the
[release installer](https://github.com/brancusi/voice-tools-releases/releases/latest/download/install.sh).
The [agent guide](/install.md) downloads to a temporary file and checks for a successful download before running it.

### What it does, in order

1. Checks the Mac and the destination. Uses the existing location in Applications if possible.
2. Mounts the [release disk image](https://github.com/brancusi/voice-tools-releases/releases) read-only.
   Verifies the app signature, bundle ID (`io.github.brancusi.voice-tools`) and Developer ID team (`7F3RGY9LG8`).
   Checks Gatekeeper. Stop on a failed check.
3. Stages and verifies the copy before replacing an installed app. Restores the previous app if the move fails. A repeat install of the same build can repair the tools without restarting the app.
4. Links `vp` and `voicepipes`, installs the [agent skill](/docs/agents), starts the app and shows any remaining
   steps. The last `check:` line gives you the exact command to verify this copy.

### Options

Pass options after `/bin/bash -s --`. For example, to install without opening a window:

```sh
curl -fsSL https://voicepipes.app/install.sh | /bin/bash -s -- --no-launch
```

| Option | Effect |
| --- | --- |
| `--apps-dir <dir>` | Install in another directory |
| `--bin-dir <dir>` | Link both commands in this directory |
| `--version <x.y.z>` | Pin a release, with or without a leading `v`. For older apps, the installer pauses skill updates if agent folders already contain Voice Pipes. Run `vp agents install` after upgrading. |
| `--no-skill` | Skip the skill and pause automatic installs and updates until `vp agents install` |
| `--no-launch` | Leave the app closed, even after replacing a running copy |
| `--uninstall` | Remove the app and its links and managed skill, keeping data, models and permissions |
| `-h`, `--help` | Print the options |

Exit codes are `0` for success, `1` for failure and `2` for bad usage. Read any warnings about skipped links or skills.

### Where things go

| What | Where |
| --- | --- |
| App | `/Applications/Voice Pipes.app` or `~/Applications/Voice Pipes.app` |
| `vp`, `voicepipes` | Existing link directory, otherwise a writable `/usr/local/bin` or `~/.local/bin`. Finder uses `~/.local/bin` on first launch. |
| [Agent skill](/docs/agents#install-the-skill) | `skills/voice-pipes/SKILL.md` under `~/.claude` and `~/.agents` (Codex reads this shared directory) |
| Configuration | [`~/.config/voice-pipes/`](/docs/config) |

No administrator password or shell changes are needed for the command-line tools. If a different tool owns
either name, the existing files stay in place. Use the full command below or choose a free `--bin-dir`.

## The first launch

In **Welcome to Voice Pipes**:

1. Click **Set up microphone**, then **Allow**. If you denied it earlier, **Open Settings…** takes you to
   [Microphone](https://support.apple.com/guide/mac-help/control-access-to-the-microphone-on-mac-mchla1b1e1fe/mac).
   Turn on Voice Pipes. If the setting is restricted, check Screen Time or ask the Mac administrator.
2. Click **Open Accessibility**. Switch on **Voice Pipes** so it can paste and read selections.
   If it’s missing, drag the icon from the small helper into the list. You can also click **+** and choose
   Voice Pipes in Applications. See [Apple’s Accessibility guide](https://support.apple.com/guide/mac-help/allow-accessibility-apps-to-access-your-mac-mh43185/mac).
3. Choose your **Fast dictation** shortcut. Keep **Option–Space** with **Press & hold** or click **Change…**
   and press a new combination. If you already have a shortcut, the guide shows it. Click **Continue**.

The [walkthrough](/setup#permissions) shows the helper. Setup updates automatically. The local models download
in the background. Dictation needs Parakeet, and can start while the Pocket voice is still loading.

The Mac’s default input stays open with a half-second buffer in memory so the first word is captured. Bluetooth
mics open only for a take. To release the mic between takes, choose [Keep microphone ready → Off](/docs/menu-bar).
A dictation goes into local History. Keys and notifications are optional in **Setup**.

## Link vp to an app you already have

`vp` is the app’s own binary. If it’s off your `PATH` or the command belongs to another program, use the
full path. For a per-user install, start the quoted path with `$HOME/Applications/`.

```sh
"/Applications/Voice Pipes.app/Contents/MacOS/VoiceTools" --cli setup --json
```

**Open main window → Setup → Command line and agents** shows the link and installed skills. Click
**Install command-line tool** or **Reinstall** to repair the command. Use the separate skill button to
install or update the skill, or to enable skill updates again. To choose your own link directory:

```sh
"/Applications/Voice Pipes.app/Contents/MacOS/VoiceTools" --cli install --dir "$HOME/.local/bin"
```

Use the returned path directly. `on_path` says whether the current shell can find it by name.

## Check that it works

```sh
vp setup --check --json
```

`ready: true` means local dictation has a mic, both permissions, a usable shortcut and a loaded model.
Try the shortcut shown above the practice box or in `next`. By default, hold **Option–Space**, say a sentence
and release. When your sentence appears, the guide confirms **Dictation worked.** Click **Done** to finish
or skip practice.

- **App closed** — run `vp setup`. **Setup → Run setup again…** also opens the guide.
- **No input** — connect a mic, choose it under System Settings → Sound → Input and check `vp inputs`.
- **Still preparing** — keep the app open. If loading fails, check your connection and click **Retry**.
- **Shortcut in use** — choose another trigger in Tracks. Check `vp tracks` and `vp config check` before editing.
- **Agent can’t find the skill** — run `vp agents status`. See [agent setup](/docs/agents#install-the-skill).

The [CLI reference](/docs/cli#vp-setup) lists all states. These checks do not record, paste or spend credits.

## Updates

Voice Pipes checks every five minutes. Choose **Check now** in the panel or run `vp update`. Use **Install…**
when a release is ready. Update notifications are opt-in. `vp` follows the app’s version. At launch an installed
copy refreshes managed skills, honors opt-outs and repairs writable links that point to a moved app.

## Uninstall

For a reinstall that keeps your settings, history, keys, models and macOS permissions, use:

```sh
curl -fsSL https://voicepipes.app/install.sh | /bin/bash -s -- --uninstall
```

Use the same `--apps-dir` and `--bin-dir` for custom locations. This removes the app, its command links,
managed skill and optional Voice Pipes hook. Shared links and edited skills stay in place.

For a fresh setup including new permission prompts, review `vp uninstall` first. **Setup → Uninstall…**
or [`vp uninstall --yes`](/docs/cli#vp-uninstall) also removes cached models and resets Voice Pipes permissions.
History, tracks, vocabulary and Keychain entries stay unless you explicitly choose to remove them.
