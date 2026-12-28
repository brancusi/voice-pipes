# Install Voice Pipes on this Mac

Use this guide when the user asks to install Voice Pipes from https://voicepipes.app.
Claude Code, OpenAI Codex or another agent needs a shell in the user's Mac login session.
If you only have a remote sandbox or chat, send the user to [the Mac walkthrough](https://voicepipes.app/setup).
Do not install on a remote runner. Requires Apple silicon and macOS 14 or later.
The first launch downloads about 1 GB of local models in the background. No account or key needed.

## Install once

If the current app is already installed, use its `setup` command below. For a new install, an older app without
`setup` or a requested repair, run this in a local shell. Wait for it to finish. Respect your host's approval prompts.

```sh
(
  set -e
  installer="$(/usr/bin/mktemp -t voice-pipes-install)"
  trap '/bin/rm -f "$installer"' EXIT
  /usr/bin/curl --proto '=https' --proto-redir '=https' -fsSL https://voicepipes.app/install.sh -o "$installer"
  /bin/bash "$installer"
)
```

This downloads the release installer from [brancusi/voice-tools-releases](https://github.com/brancusi/voice-tools-releases/releases/latest).
It verifies the signed Voice Pipes app (Developer ID team `7F3RGY9LG8`, bundle `io.github.brancusi.voice-tools`)
and checks Gatekeeper before replacing a copy. On error, report the error and hint. Never bypass these checks.
The default install links `vp`, adds the agent skill, starts the app and opens any missing setup steps.
Honor existing settings, a skill opt-out and linked or edited skills. No sudo, shell edits or session hook needed.

## Verify

Use the path on the installer's `check:` line, even if another program is named `vp`.
For an existing install use the app's command directly. The default is:

```sh
"/Applications/Voice Pipes.app/Contents/MacOS/VoiceTools" --cli setup --json
```

Use `"$HOME/Applications/Voice Pipes.app/Contents/MacOS/VoiceTools"` if installed there.
`vp setup --json` opens setup only when needed. To recheck quietly, run `vp setup --check --json`
(or the same absolute command with `--check`). A successful command can still return `ready: false`.

- If `state` is `microphone` or `accessibility`, tell the user the single action in `next`.
  They must allow Microphone and switch on Voice Pipes in Privacy & Security → Accessibility.
  If missing, they can drag the icon from the helper into the list or click + and choose Voice Pipes in Applications.
  Never grant, reset or automate permissions. For `restricted`, explain the restriction.
- For `choose_shortcut`, ask the user to keep the displayed shortcut or click **Change…** and press
  their preferred keys, then click **Continue**. Fast dictation defaults to holding Option–Space.
  For `shortcut`, ask them to finish editing or choose an available shortcut. Leave the choice to them.
  Recheck with `vp setup --check --json`.
- While `loading`, leave the app open. Poll quietly every few seconds for up to two minutes.
  If still pending, report what's left and how to resume. Recheck when the user returns.
- If `input_available` is false, the Mac has no usable mic for this track. Connect one or select
  an input in System Settings → Sound. `vp inputs` lists available choices without recording.
- For other blockers, follow `next`. Do not change tracks, credentials or settings without approval.
  If the app was closed, use `vp setup --json` to reopen. A local voice still loading does not block dictation.
- Only report dictation ready when `ready` is true. Relay the actual shortcut in `next`.
  Practice is optional. The welcome window shows **Dictation worked.** when their sentence arrives.

On a pinned release before 1.25, `setup` may be unavailable. Use `vp status --json` and
`vp open onboarding --step permissions`. Report only what you can verify. Do not loop through reinstallations.

No account, API keys, cloud tracks, extra models, notification access or test recording are required.
Never listen, type, read selections or speak to test an install. `vp agents status --json` checks skill discovery paths.
For an existing session, `vp agents print` shows the bundled instructions. [More help](https://voicepipes.app/docs/agents).
