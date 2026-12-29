---
title: "Voice Pipes docs"
nav: "Overview"
description: "Install Voice Pipes on your Mac, check permissions and use local dictation with Claude Code or Codex. Guides to the menu bar, voice tracks, reading, config files and vp."
order: 0
---

Voice Pipes is a Mac menu bar app that runs **tracks**: hotkey-triggered pipelines of blocks that transcribe, fix
your words, ask a model, branch on what the text is, paste, speak or call your own endpoint. These docs cover the
[menu bar panel](/docs/menu-bar), installation, the `vp` command-line tool, config files, reading aloud and
the skill for coding agents. They match Voice Pipes **1.27.1**.

## Get started

[Drag Voice Pipes into Applications](/setup) or give a local agent the [plain-text install guide](/install.md):

```
Install Voice Pipes on this Mac using https://voicepipes.app/install.md and check dictation setup.
```

Allow Microphone and Accessibility. Keep **Option–Space** or choose your own shortcut, then click
**Continue**. By default, hold the keys to speak and release to paste.
The two local starters work without keys. To check setup in Terminal:

```sh
vp setup
```

## Pages

| Page | What's in it |
| --- | --- |
| [Menu bar and microphones](/docs/menu-bar) | Check the active input, switch mics, set readiness, read shortcuts and find the main window |
| [Install](/docs/install) | Requirements, the one-line installer and its options, permissions you grant yourself, linking `vp` to an app you already have, updates and uninstalling |
| [CLI reference](/docs/cli) | Every `vp` command with its options and output, TOON and JSON, errors and exit codes, and how `vp` talks to the app |
| [Config file](/docs/config) | `config.toml` and `vocabulary.toml`: tracks, hotkeys, every block including Branch, the settings, choosing a model, checking, backups and secrets |
| [Reading aloud](/docs/reading) | The read-along card, jumping between sentences, live speed, the HUD's keys and when it takes them, from the app, `vp` or the config |
| [Agents](/docs/agents) | The skill for Claude Code, Codex and others, what agents read aloud to you, building tracks from plain language, the optional session hook, and patterns |

## What vp needs

- **The app.** `vp` is the Voice Pipes app's own binary, linked onto your `PATH`, so it needs the app installed
  and is always the same version. Commands that read or edit files work while the app is closed; see the [CLI reference](/docs/cli#how-vp-works-with-the-app) for commands that start it.
- **A Mac** with Apple silicon and macOS 14 or later.
- **Your permission** for the microphone and Accessibility, granted once in the app's first-run window. macOS
  doesn't let a script grant them.
- **Keys only for cloud blocks.** Transcription with Parakeet, Fix words and the Pocket TTS and Supertonic voices
  run on your Mac with no account, once their models have downloaded. OpenRouter and TypeSafe (Jev) keys unlock
  the cloud blocks, including Jev's Route and Branch picks: [what needs a key](/setup#what-needs-a-key).

[Setup](/setup) shows the permission helper and how to add optional cloud connections.
