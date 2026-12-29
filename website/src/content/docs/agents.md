---
title: "Agents"
headline: "vp for agents"
nav: "Agents"
description: "The Voice Pipes agent skill for Claude Code, Codex and other agents: what it teaches, what agents read aloud to you unasked, building tracks from plain language, the optional Claude Code session hook, and patterns. Matches Voice Pipes 1.27.1."
order: 6
---

## Install everything from an agent

Open **Claude Code** or **OpenAI Codex** in a session that can run commands on your Mac and paste:

```
Install Voice Pipes on this Mac using https://voicepipes.app/install.md and check dictation setup.
```

You can also share [voicepipes.app](https://voicepipes.app) and ask the agent to install it.
The [agent guide](/install.md) gives it a single installer, a way to find the command outside `PATH` and a
readiness check. If the agent only has a cloud environment, [use Finder](/setup).

The agent runs `vp setup --json` for an existing app and reads `next`. You grant **Microphone** and
**Accessibility**. When `state` is `choose_shortcut`, keep the shortcut shown or click **Change…** and
press a new one, then click **Continue**. The agent checks `vp setup --check --json` without raising the
window again. `ready: true`
means a local dictation shortcut can run. A missing API key or a voice still loading is fine.
If `input_available` is false, connect a mic. The [full list of states](/docs/cli#vp-setup) covers repairs.

Installation is complete without a recording, a spoken message, a session hook or any cloud credentials.
To try it, follow the shortcut above the practice box. The default is to hold **Option–Space** while speaking.
The guide confirms **Dictation worked.** when the sentence appears. You can also skip practice.

## Install the skill

The installer sets up the skill automatically. A Finder install refreshes it for agents already on your Mac,
including any added since the previous launch. A manual install also works with the app closed:

```sh
vp agents status --json
vp agents install
vp agents print
```

| Agent | Personal skill file |
| --- | --- |
| [Claude Code](https://code.claude.com/docs/en/skills) | `~/.claude/skills/voice-pipes/SKILL.md` |
| [OpenAI Codex](https://developers.openai.com/codex/skills) and agents using the shared directory | `~/.agents/skills/voice-pipes/SKILL.md` |

Codex also discovers the older `~/.codex/skills/voice-pipes/SKILL.md` path. Voice Pipes moves unmodified
managed copies to the shared path to avoid duplicate entries. A personal legacy copy stays in place.

`vp agents status` shows each path, whether a file exists and who manages it. `managed` copies follow the app.
`linked` and `custom` copies stay untouched on install, update and removal. A broken link is still preserved.
To compare your copy with the current guide, run `vp agents print`. Restart your agent session if it hasn’t
discovered the skill yet. The app works even without a skill.

`vp agents uninstall` removes managed copies and the Voice Pipes hook and disables automatic skill installation.
`vp agents install` opts back in. The `--no-skill` installer option also pauses automatic installation.
Automatic app maintenance runs from `/Applications` or `~/Applications`.

The skill ends with the full block and settings reference, generated from the same source as the one at the end of
config.toml, so the two always match.

## The Claude Code session hook (optional)

```sh
vp agents install --hook
```

Adds a `SessionStart` hook to `~/.claude/settings.json` that runs `vp agents context`, so each Claude Code session
starts with one line of Voice Pipes state: whether the app is running, the config's health, your track ids and
[what you want read aloud](#what-agents-read-aloud). It never starts the app. Your `settings.json` is backed up first, as `settings.json.voice-pipes-<date>.bak` beside it,
and everything else in it is kept; a file that isn't a JSON object is left alone with an error.

The hook runs `vp` by its full path. If you move the app, Voice Pipes repoints the hook, and any `vp` links to the
old location, the next time it starts. A link in a folder it can't write to (usually `/usr/local/bin`) shows up in
Setup → Checks as "vp points at a moved app", with **Fix…** to retry once it is writable.

`vp agents uninstall` removes managed copies and the hook. The hook doesn't speak: it only prints that one line.

## What the skill teaches

- **Start from live state.** At the start of a session: `vp` (the app, the config's health, your tracks) and
  `vp agents read-aloud` ([your standing preference](#what-agents-read-aloud)), followed for the whole session.
- **Talk to you.** `vp say "Tests passed; 3 files changed."` speaks and waits until it's done. Keep it short and
  plain: no markdown, code or URLs.
- **Ask you.** `vp ask "Deploy to staging or production?"` speaks the question, records your reply until you stop
  talking, and prints `answer:`. Use it only when you want to answer by voice.
- **Read you what you want to hear.** When you ask ("read this to me", "read me the summary"), and unasked as far as
  your read-aloud preference says. The agent writes a version for listening (plain spoken sentences and short
  paragraphs; no markdown, bullets, tables, code, file paths or URLs), runs `vp open reading` to show the
  follow-along card, pipes the text to `vp say`, and waits for it to return before speaking or asking anything else.
  You steer from the HUD and its keys ([Reading aloud](/docs/reading)); the agent can too: `vp next`, `vp prev`,
  `vp speed <0.6–2.0>`, `vp pause`, `vp resume`, `vp stop`, and `vp close reading` hides the card for later readings.
- **Check the microphone.** `vp inputs` shows the saved default and device names. `vp open menu` shows the
  [panel](/docs/menu-bar), where **REC** identifies the active mic. A track can override the app default.
  Changes to that default take effect on the next recording.
- **Record a voiceover.** `vp record-vo --script script.txt --out take.wav` lets you read, retake and review.
  If you keep the take, `vp play take.wav --transcript take.timings.json` plays it with the text in sync.
  The [CLI reference](/docs/cli#vp-record-vo) covers markers, countdowns and input overrides.
- **Run your tracks.** `vp tracks`, then `vp run <id> --text "…"`, which prints the final text. Tracks that end in
  Paste paste at your cursor, so the skill tells agents to prefer tracks without Paste unless you ask. The app runs
  one thing at a time: while a run is going, `vp run` fails with `busy`, and `vp stop` stops a run that hangs, as
  the HUD's **×** does.
- **Look back through everything you've said.** `vp history` reaches back to your first run, app open or not:
  `--search`, `--track`, `--since 3d`, `--all`; `vp history show <n>` is one run's log, including which block
  failed and whether it stopped the run or passed its input on; `vp history export` gives whole runs as JSON lines,
  and `vp history archive [--to <folder>]` writes them all as Markdown, a file a day.
- **Build or change a track from a plain-language request**, by editing config.toml ([below](#build-a-track-from-plain-language)).
- **Change how Voice Pipes reads to you, when you ask.** "Only read me long stuff" → `vp agents read-aloud long`;
  "don't take my keys" → `vp reading keys hover` (or `click` or `never`); "always take them" → `always`. The skill
  says these are your preferences: change them only when you ask, then confirm in a sentence.
- **Show you, without screen access.** `vp open track <id> --step <n> --field prompt` opens the editor at that block
  with the cursor in the field, and it flashes. When an agent then edits config.toml, the open editor flashes what
  changed and opens the new or changed block, so you can watch a track being built.
- **Keys.** `vp status` and `vp auth` show keys only masked. Agents must never print, echo or log key values, or put
  them in config.toml (`vp secret set <name>` and `${secret:<name>}` instead). `vp auth login openrouter` needs you,
  in a browser.
- **Install.** If `vp` isn't found, the skill gives the one-line installer, and reminds the agent that you still
  have to grant Microphone and Accessibility yourself.

## What agents read aloud

Agents don't remember between sessions, so what you want read to you unasked is saved in config.toml
(`[settings.agents]`) and every agent and session reads it. Set it by telling an agent ("read me anything that needs
my attention", "stop reading things to me"), with `vp agents read-aloud <mode>`, or in **Setup → Command line and
agents → Agents read to me unasked**:

| Mode | Setup calls it | Agents read aloud |
| --- | --- | --- |
| `off` | Off | Only when you ask |
| `long` | Long replies | Long, rich text: a summary, report, plan, explanation or review longer than `long_text` characters (600 by default). Not short answers, code, diffs or logs |
| `attention` | When they need me | Everything `long` reads, plus anything that needs you: a question or decision they're waiting on, a finished task, a failure or blocker, in a sentence or two. **The default** since 1.8.1 |
| `all` | Everything | Every reply, as a short spoken version |

```sh
# What it is now
vp agents read-aloud

# Change it for every agent and session
vp agents read-aloud attention
vp agents read-aloud long --long-text 1000
```

The skill tells agents to read a spoken version, not the raw reply: what matters, in plain sentences, leaving code,
paths, diffs, tables and links on screen. They still write the full reply as text, and read one thing at a time.

This is guidance the agent follows, not something Voice Pipes enforces: the app doesn't watch your agent's replies.
Whether a reply counts as long, or needs you, is the agent's call. Once it decides, `vp say` reads exactly the text
it's given. For a rule that must fire every time (say, when a job ends), use a hook in your harness that pipes text to
`vp say`; Voice Pipes doesn't install one that speaks.

## Build a track from plain language

Ask for what you want ("make me a track that cleans up my dictation and posts it to my notes", "read hard text with
a cloud voice") and the skill walks the agent through it:

1. Work out what goes in (your voice, selected text, the clipboard), what should happen to it, where it goes
   (pasted, copied, spoken, posted somewhere) and the hotkey: hold, toggle, or once (each press runs it from the
   start).
2. Look at what's there: `vp tracks`, `vp tracks show <id>` and config.toml itself. When changing a track, edit only
   what you asked for.
3. Write the blocks in config.toml, with a unique `id` and a hotkey nothing else uses. The skill carries every block
   and setting.
4. `vp config check`, and fix what it reports.
5. `vp open track <id>`, so you see each save flash in the editor.
6. Check all branches before testing. `vp run <id> --text "sample"` skips audio input, but paste, clipboard,
   speech, HTTP and paid steps still run. Stop at `vp config check` unless you’ve agreed to those effects.
7. Tell you, in a sentence or two, what it built and its hotkey.

The skill also tells agents which block fits: [`branch`](/docs/config#branch-one-track-several-paths) when different
input needs different handling, `route` when only the answering model changes, `on_failure = "pass-through"` so an
LLM step can fail without stopping the track, a `text` block with `sources = ["selection"]` or `["clipboard"]`
(the app's Selected text and Clipboard blocks) to start from text, `vocabulary = false` on an LLM step or route that
doesn't need your word list (or `{{vocabulary}}` to place it), and `input` on a microphone block for a particular mic
(`vp inputs`). It asks before changing or removing your existing tracks or hotkeys; adding a new track is fine, and
`vp config backups` and `vp config restore <n>` undo. To try a variant, an agent can `vp tracks duplicate <id>`: the
copy starts switched off, so it doesn't fight the original for its hotkey, and `vp tracks enable` refuses a hotkey
clash unless told `--force`.

## Patterns

Start every session from live state and the user's read-aloud preference:

```sh
vp
vp agents read-aloud
```

In a script, read the preference as JSON:

```sh
mode=$(vp agents read-aloud --json | jq -r '.read_aloud')
```

Tell the user something when a long job ends:

```sh
npm test && vp say "Tests passed." || vp say "Tests failed. Check the terminal."
```

Read a long summary to the user, with the follow-along card. Write `$SUMMARY` for listening first:

```sh
vp open reading
printf '%s' "$SUMMARY" | vp say
```

`vp say` returns when the reading ends: finished, stopped from the HUD or with `vp stop`. Clicking a sentence in the
card carries on from there within the same `vp say`.

Get a decision out loud and use it. `--json` and `jq` keep it robust:

```sh
answer=$(vp ask "Deploy to staging or production?" --json | jq -r '.answer // empty')
```

Check the exit code, not just the text: `0` worked, `1` failed, `2` was bad usage. On failure stdout holds an
`error` object with `code`, `message` and `hint`:

```sh
if ! out=$(vp run clean-dictation --text "$draft" --json); then
  echo "$out" | jq -r '.error.code, .error.hint'
fi
```

Build a track while the user watches:

```sh
# 1. Add the [[track]] to ~/.config/voice-pipes/config.toml with its id, name and first block, then:
vp config check
vp open track voice-note
# 2. Add the remaining blocks; each save flashes in the open editor.
vp config check
# Only after approval to send this test to the notes endpoint
vp run voice-note --text "remember to renew the cert"
# 3. How it ran, step by step, with what it cost
vp history show 1
```
