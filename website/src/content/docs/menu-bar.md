---
title: "Menu bar and microphones"
nav: "Menu bar and mics"
description: "See which mic is recording, switch inputs for Voice Pipes, choose when the mic stays open and find the track editor."
order: 1
---

Hover over the Voice Pipes icon in the Mac menu bar to see the current input. Click the icon to open the panel,
or run `vp open menu`. The microphone is beside **Tracks**.

<figure class="panel-guide">
  <img src="/images/menu-bar.png" width="360" height="317" alt="Sundown panel with Fast dictation and Read aloud active. Clean dictation and Quick answer have outlined squares for disabled shortcuts." />
  <img src="/images/microphones.png" width="360" height="383" alt="Daylight dropdown with System default checked, three example devices and the microphone readiness control." />
  <figcaption>Voice Pipes 1.25.0 in Sundown and Daylight with example devices and the default tracks.</figcaption>
</figure>

On new installs **Fast dictation** and **Read aloud** have active shortcuts. **Clean dictation** and
**Quick answer** start off. Add an [OpenRouter key](/setup#openrouter) before enabling either cloud track.

## Choose an input

Click the mic name. **System default** follows the input selected in macOS. The name underneath tells you
which mic that is. If `vp inputs` reports `system` as disconnected, select an input in System Settings → Sound or connect a mic.
To keep Voice Pipes on a particular mic, choose its name instead. Your other apps keep their own settings.

The checkmark shows your saved choice. The label beside **Tracks** tells you what Voice Pipes is using.

| Label | What it means |
| --- | --- |
| **System** | Voice Pipes follows your Mac. |
| A device name | You picked that mic for Voice Pipes. |
| **Fallback** | Your choice is **Offline**. Voice Pipes uses the named fallback until your mic returns. |
| **REC** | This is the recording input, including a track’s own mic. Changing the default leaves this take alone. |
| **No microphone** | No input is available. Connect a mic and the list updates. |

Use ↑ and ↓ to browse, or type the first letter of a device name. Press Return or Space to choose it.
Esc closes the list without selecting a new input. During a recording, a second Esc cancels the take.
You can also click outside the list in the panel.

## Keep microphone ready

Use the three buttons below the devices, or press ← and → while the list is open. Changes apply immediately.

| Setting | Between takes |
| --- | --- |
| **Always** | Keeps the mic open for instant starts, including half a second before you press. |
| **After use** | Keeps the mic ready for five minutes after a take. The first take after a quiet spell starts cold. |
| **Off** | Releases the mic. Allow a moment for it to open before speaking. |

The orange microphone control belongs to macOS. It can appear while the mic is ready even between takes.
Choose **Off** to release the mic between recordings. Other apps can also keep the indicator on.
Bluetooth headsets open only when needed, so they can stay out of call mode between takes.

## Use a different mic for one track

Choose **Open main window**, select the track and open its **Microphone** block. Pick **App default** to
follow the panel, **System** to follow macOS or a device by name. A **Teleprompter** block can also specify
its own input. Changes to the app default preserve those overrides.

From the terminal, [`vp inputs`](/docs/cli#vp-inputs) lists device names and assignments. The panel
and **Setup → Microphone** both edit `[settings] input` and `microphone` in [config.toml](/docs/config#settings).
`vp open setup --section microphone` jumps there.

## Shortcuts, history and settings

- **Run a track** by clicking its row. A hollow square means the hotkeys are off. Hover for every shortcut
  in words, including the ones behind a `+N` count. ⌃ means Control, ⌥ Option, ⇧ Shift and ⌘ Command.
- **Copy a result** with the button on a History row. A checkmark confirms the copy. **All** opens History.
- **Open main window** takes you to Tracks, History, Vocabulary and Setup. In Setup, **Copy diagnostic report**
  copies Mac and app details, check results, track names, shortcuts and block types. Review it before sharing.
- **Click the version** for About and release notes. **Check now** checks for updates. When one is available,
  **Install…** appears at the top.
