# User guide

## Install on your Mac

Voice Pipes runs on Apple silicon with macOS 14 or later. Connect a microphone for dictation.
Choose one way to install.

- **Agent.** In Claude Code or OpenAI Codex running on the Mac, ask “Install Voice Pipes on this Mac using
  https://voicepipes.app/install.md and check dictation setup.” You can share https://voicepipes.app directly.
  A hosted chat without Mac access can only guide you.
- **Finder.** Open the [disk image](https://github.com/brancusi/voice-tools-releases/releases/latest/download/Voice-Pipes.dmg),
  drag **Voice Pipes** into Applications and open it from there. If you open the icon on the disk instead,
  choose **Install and Open**. If there’s already a copy, **Show in Finder** locates it.

## Install from a terminal

```sh
curl -fsSL https://voicepipes.app/install.sh | /bin/bash
```

The installer verifies the app’s Developer ID and Gatekeeper approval before replacing a copy. It links
`vp`, sets up the skill, starts Voice Pipes and prints a `check:` command that works even outside `PATH`.
No administrator password, shell edits or session hook needed. Run it again to repair the app.

Pass options after `/bin/bash -s --`. `--apps-dir <dir>`, `--bin-dir <dir>` and `--version <x.y.z>` choose
locations and version. `--no-launch` leaves the app closed. `--no-skill` skips the skill and pauses updates
until `vp agents install`. `--uninstall` removes the app, its command links, managed skill and optional hook.
It keeps configuration, History, vocabulary, keys, downloaded models and macOS grants. See the
[install reference](https://voicepipes.app/docs/install).

## First launch

**Welcome to Voice Pipes** shows what remains in one window. Parakeet and Pocket TTS download in the
background. The first download needs internet access and totals about 1 GB. No account or API key is required.

1. Click **Set up microphone** and **Allow**. Already declined? Choose **Open Settings…** and switch on Voice
   Pipes in **Privacy & Security → Microphone**. If access is restricted, check Screen Time or contact the Mac
   administrator. **System** follows the Mac’s input. By default the mic stays open with a half-second buffer in
   memory, except on Bluetooth. To close it between takes, click the mic beside **Tracks** and set
   **Keep microphone ready → Off**.
2. Click **Open Accessibility**. Switch on **Voice Pipes** for paste and reading selections. If missing, drag
   the helper’s app icon into the list or click **+** and choose Voice Pipes from Applications.
   Only you can approve these permissions. The helper closes when access changes.
3. Choose your Fast dictation shortcut. Keep **Option–Space** with **Press & hold** or click **Change…**
   and press your preferred keys. Press Esc to cancel an edit. Setup shows your existing shortcut if you
   already have one. Click **Continue**.

Try the shortcut above the practice box. When your sentence appears, the guide confirms **Dictation worked.**
Click **Change shortcut…** to try another binding or **Done** to finish or skip practice.
You can dictate in another app while the local voice is still loading.
Dictations are saved to local History. Setup offers **Retry** if the model fails to load.

**Not now** closes the guide. Reopen it with **Open main window → Setup → Run setup again…**.
`vp setup` opens only unfinished setup. `vp setup --check --json` checks without starting or focusing the app.
A successful check can still say `ready: false`. Follow `next`. For `choose_shortcut`, confirm your choice
in the welcome window. `vp open onboarding --step shortcut` reopens that step. `input_available: false` means the selected mic
and the system fallback are unavailable. Connect one or select an input in macOS **Sound**.

## Tracks

A **track** is a pipeline: an input, any number of steps, and an output, started by one or more hotkeys. You
build tracks in **Open main window → Tracks**. Of the four starters, **Fast dictation** and **Read aloud**
are enabled on a new Mac. **Clean dictation** and **Quick answer** start off. Add an OpenRouter key under
**Setup → Connections** and enable them to use the cloud shortcuts. Existing tracks keep their settings.

| Track | Trigger | Pipeline |
|---|---|---|
| Fast dictation | ⌥ Space, hold | Mic → Transcribe (Parakeet v3, on this Mac) → Fix words → Paste |
| Clean dictation | ⌥ ⇧ Space, toggle | Mic → Transcribe (MAI-Transcribe-2) → Fix words → LLM (Claude Haiku cleanup) → Paste |
| Read aloud | ⌥ R, toggle | Text (selection → page → clipboard) → Branch · Jev (easy / medium / hard) → Speak (Pocket TTS) |
| Quick answer | ⌥ Q, hold | Mic → Transcribe (Parakeet v3) → Route · Jev (quick: Claude Haiku · web: Perplexity Sonar · deep: Claude Sonnet) → Speak (Pocket TTS) |

Quick answer needs an OpenRouter key; without a Jev key its first route (quick) answers every question. A track
that needs a key you haven't added shows **NEEDS KEY** in the sidebar, and its editor links to Setup. Setups from
before 1.15.0 get Quick answer added once, after Read aloud, unless they already have a track called Quick answer
(left as it is); if another track uses ⌥ Q, it comes without a hotkey.

Click a track in the menu bar panel to run it once without its hotkey. **Run now** in the editor does the same.

### Triggers

A track can have any number of hotkeys, each one of:

- **Toggle** — press to start, press again to stop.
- **Press & hold** — records while held; releasing stops it.
- **Once** — each press runs the track once, from the start. A microphone track records until you pause (about
  1.2 s of quiet; a second press ends it sooner, and it gives up if you say nothing for 8 s). A track that starts from
  text (read the page aloud, summarize what's selected) runs again on each press: pressing while it reads stops that
  and starts over with whatever is selected now, where Toggle would pause.

Esc cancels a recording. If the microphone list is open, the first Esc closes the list.
While a run is processing, other triggers are ignored so they can’t land in the middle of it (the HUD says *busy*); click **×** on the HUD (or run `vp stop`) to stop it. A stopped run still goes into History
with the text it had, marked *Stopped*. Pressing a track's trigger while it's **speaking** pauses, and again resumes from the
same word. A trigger that another app already owns, or that two tracks share, shows a warning in the editor (naming
the other track) and in Setup → Checks. Modifier-only keys (like Right ⌘ alone) aren't supported.

### Duplicating, turning tracks on and off

Right-click (or Control-click) a track in the sidebar for **Run now**, **Duplicate**, **Enable**/**Disable** and
**Delete…** (↑↓ and Return work too); the same
are in the **Track** menu in the menu bar (**Duplicate** is ⌘D, **Run Now** ⌘R), and the editor has **Duplicate**
beside **Delete track**. A copy is named "… copy", sits right below the original, and starts **off**, so its hotkeys
don't clash with the original's: give it its own hotkey, then switch it on. Turning on a track whose hotkey an enabled
track already uses asks first, naming both: turn the other one off, or leave this one off. A track that's off is
dimmed in the sidebar and its hotkeys do nothing. From a terminal: `vp tracks duplicate <id> [--name "…"]`, and
`vp tracks enable <id>` refuses a clash (`hotkey_clash`, naming the other track) unless you add `--force`.

### Building blocks

Every block declares what it takes and gives (`audio`, `text`, or nothing); the editor flags a block whose input
doesn't match the previous block's output. **+ Add step** opens a picker: the blocks that fit after the previous
step first, by category, each with a one-line description; the rest under "Doesn't fit", with the reason. Type to
filter (names and descriptions), ↑↓ and Return to add, Esc to close. Drag a step by its ☰ handle to reorder.

| Block | Takes → gives | What it does |
|---|---|---|
| **Microphone** | — → audio | Records the default input at 16 kHz mono. Must be first. |
| **Text** | — → text | Uses the first source that has text: **Selected text** (via Accessibility, falling back to a ⌘C round trip for apps like Chrome), **Current page** (the focused window's web content), **Clipboard**, **Previous clipboard**. The ⌘C fallback puts your clipboard back afterwards. Add step also offers **Selected text** and **Clipboard** on their own: the same block with just that source ticked. |
| **Transcribe** | audio → text | One block, one model list: **Parakeet v3** or **Lapillus v2** on this Mac, or any OpenRouter transcription model. Parakeet has a **Mode** — *On release* (default, most accurate), *Chunk at pauses*, *Streaming*. |
| **Fix words** | text → text | Instant find-and-replace from your **Vocabulary** (below). |
| **LLM** | text → text | Any OpenRouter language model with your instructions. `{{input}}` in the instructions places the text (the **Insert {{input}}** button under the field puts it at the cursor; drag the field's bottom edge to make it taller, and it remembers the height); otherwise the text is sent as the user message. Your Vocabulary is added as a glossary; set **Vocabulary** to **Off** to leave it out (a strong model usually spells names right anyway), or put `{{vocabulary}}` in the instructions to place the list exactly where you want it. **If this step fails**: pass the input through, or stop. |
| **Route · Jev** | text → text | Jev reads the text and picks one of your **routes** (about 0.3 s); that route's model answers with that route's instructions, like an LLM step. Each route has a name, a **Use when…** description (what Jev chooses by), a model, instructions and its own **Vocabulary** setting, like an LLM step. Starts with *quick* (Claude Haiku 4.5), *web* (Perplexity Sonar) and *deep* (Claude Sonnet 5.5). The HUD and Activity show the pick, e.g. `Jev 260 ms → web 100% · sonar`. Without a Jev key, the first route answers. |
| **Branch · Jev** | text → what the branches give | Jev answers your **question** about the text (about 0.3 s) and picks one **branch** by its **Use when…** description; that branch's own steps run (any blocks, even another branch), then the track carries on. A branch with no steps passes the text through. If branches end differently (one speaks, another gives text), the Branch must be the last block. Without a Jev key, the first branch runs. History lists the pick and each step the branch ran. |
| **HTTP request** | text → text | GET/POST/PUT/PATCH anywhere. `{{input}}` (URL-encoded in the URL) or `{{input_json}}` (a JSON string) in the URL or body; optional dotted path into a JSON response, e.g. `data.text`. |
| **Text template** | text → text | `{{input}}` / `{{input_json}}` substitution (buttons under the field insert either at the cursor). |
| **Paste at cursor** | text → text | Waits for you to release the shortcut, sends ⌘V and optionally restores your clipboard. If dictation loses its destination, the text goes to the clipboard and the HUD says **COPIED**. |
| **Copy to clipboard** | text → text | Leaves the text on the clipboard. |
| **Speak** | text → — | One block, one model list: **Pocket TTS**, **Gor** or **Supertonic-3** on this Mac, **macOS voices**, or any OpenRouter speech model; then a voice (each with ▶ preview) and a speed. Long text is read in passages. |
| **Show in HUD** | text → text | Shows the text for a few seconds. |
| **Teleprompter** | text → text | Shows the text as a script in a large panel, counts down, and records you reading it while the script follows your voice (transcribed on this Mac). Then **R** retakes (or click a sentence to record again from there), **Space** plays the take back, **Return** keeps it, **Esc** cancels (which stops the track). `[3]`-style markers in the text are hidden and timed. Saves the take untouched (WAV 24-bit or Apple Lossless, at the mic's rate) in **Folder** with a `.timings.json` beside it, and **passes on** the timings JSON, the transcript or the file's path. `vp record-vo` runs the same thing from the command line. |
| **Save audio** | audio → audio | Saves what the microphone recorded as **WAV** (24-bit), **FLAC** (lossless, about half the size), **M4A** (AAC, small) or **MP3**, mono at the mic's own rate, in **Folder** (default `~/Music/Voice Pipes`), named after the track and the time. It **passes on** the audio, so Transcribe can follow and you keep both the file and the words, or the file's path as text. Microphone + Save audio on its own is a quick recorder. MP3 needs LAME or ffmpeg installed (`brew install lame`), since macOS has no MP3 encoder. |

Output blocks pass their text on, so a track can paste *and* POST, for example.

**Branching.** A Branch block turns a straight pipeline into a fork. Read aloud starts with one: Jev asks *"How
hard is this text for a text-to-speech voice to read aloud correctly?"* and picks **easy** (read as it is),
**medium** (a fast model, Gemini Flash-Lite, first spells out numbers, prices and dates, about 0.6 s) or **hard**
(Claude Haiku rewrites code, paths, URLs, markdown and tables into speakable sentences). Change any of it: give a
branch a cloud voice of its own, add a branch, or ask a different question (what the text is about, its
language, how long it is) and send each kind somewhere else.

### Choosing models


The model pickers show, for each model: what a typical job ("a paragraph": 600 characters spoken, 150 tokens in and
out, or 30 s of audio) costs in its billing unit ("—" when OpenRouter's unit is ambiguous), its speed measured on
this Mac (median of your last 20 runs; on-device models show our benchmark until then), and a 1–5 quality rating
from Artificial Analysis's leaderboards (`Resources/model-ratings.json`, with the bucket rules; "not rated" when they
don't cover it). Sort by Best value, Quality, Speed or Cost; On this Mac stays on top. Tags name capabilities (voice
cloning, multi-speaker, vision, rate-limited free tiers), never speed or price.
Transcribe, LLM and Speak have one **Model** picker: **On this Mac** first, then OpenRouter's live list for that
job (searchable, with prices; refreshed daily or from Setup). Switching a Speak model keeps your speed and keeps
the voice if the new model has it. You can also type any OpenRouter model id.

Voice Pipes prepares the models used by enabled tracks at launch. Other models download on demand.

| Model | Kind | Size | Notes |
|---|---|---|---|
| Parakeet v3 | transcription | ~483 MB | ~50–150 ms after you stop speaking |
| Pocket TTS | speech | ~530 MB | Streams: first sound in ~20 ms. 26 voices. CC-BY-4.0 (Kyutai). |
| Supertonic-3 | speech | ~169 MB + voices | ~80× faster than real time. 10 voices (Female/Male 1–5). OpenRAIL++. |
| Lapillus v2 | transcription | ~503 MB | Eastern Armenian on release, macOS 15+. |
| Gor | speech | ~64 MB + Piper | Armenian. Install uv once before setup. |

You can paste a supported Hugging Face repository URL into **Setup → On this Mac** and click **Install**.
Run `vp models local` to see the supported links. For example, `vp models install gor` fetches and verifies
the pinned Gor files and prepares a private Piper environment. Choose Gor in a Speak block to use it.

In **Supported languages**, click **Check files** to check the local model files against the signed catalog.
Only matching installations show **Verified**. Choose **Try Piper** for a local 22,050 Hz ONNX voice or Hugging Face file URL,
or **Try Lapillus** for a compatible Core ML folder or repository. Use only trusted sources. Imports remain experimental
and appear in the track editor without changing existing tracks.

## Vocabulary and Fix words

**Open main window → Vocabulary** holds words transcription keeps getting wrong. Each row:

- **Write** — the spelling you want, e.g. `Claude Code`.
- **Heard as** — what comes out instead, comma-separated, e.g. `cloud code, clawed code`. The count button beside it
  (`13 ⤢`) opens the whole list: alphabetical, searchable, one per row with its own ×, and a field to add one.
  Spellings in another script (a Latin word heard as Cyrillic) and ones made only of English dictionary words (which
  could change text you meant) are marked, and **Remove them** clears the other-script ones at once.
- **Always exact** — for all-lowercase spellings that must never be capitalised (`kubectl`).

**Fix words** replaces them mechanically — no model, nothing leaves the Mac, effectively zero time:

- Whole words only (`cloud coder` is left alone), any capitalisation, extra spaces tolerated, punctuation and
  possessives kept (`Claude Code's`). The longest listed phrase wins where entries overlap.
- Matching ignores case; your text is never lowercased — only the matched span is replaced.
- A spelling with any capital (`OpenRouter`, `macOS`) is always written exactly. An all-lowercase spelling gets a
  capital first letter at the start of a sentence, unless **Always exact** is on.
- It can't tell intent: if you list `cloud code` and genuinely mean "cloud code", it's still replaced. List only
  phrases you never mean literally.

The **Try it** box shows the result as you type. LLM steps receive the list as a glossary, so cleanup keeps your
spellings too. The list lives in `~/.config/voice-pipes/vocabulary.toml`.

### Training a word

**Train…** on a row collects the ways transcription mishears that word:

1. **Start takes**, say the word; **Next take** (Space) ends that take and starts the next with the microphone
   still open; **Finish** (Return) ends the last. Stumbled? **Redo take** (R) starts the take over with the same
   sentence, and **Discard take** (Esc) stops without keeping it; × on a finished take removes it. About five takes,
   varied a little, works well. A level meter shows it's hearing you; silent or too-short takes are rejected.
   Each take shows a short sentence with the word in it: read it out the way you'd dictate it. With an OpenRouter
   key, the sentences are written for the word when the sheet opens (Claude Haiku 4.5, about 2 s), so they read
   naturally and use it the way you do; your other vocabulary tells the model what you mean, and **What is it?**
   (optional) settles a word with several meanings. **New sentences** writes another set. Without a key, built-in
   sentences are used. Words are misheard
   differently in a sentence than on their own (on its own, a word often comes back in another language), so only
   the part of the transcript where the word was is kept. The transcript is lined up with the sentence word by word,
   and only what lies between the correctly heard words on either side of the term counts, so a stumble or a misread
   word elsewhere in the sentence doesn't end up in the results. When the words right next to it were misheard too,
   or most of the sentence was, that transcript is set aside rather than guessed at (the summary says how many).
2. Optionally have other voices say it too: the on-device voices and the Mac's English voices, two sentences each.
3. **Train**: each take is replayed about 30 ways (5 speeds × 2 volumes × 3 noise levels) through Parakeet; every
   distinct result is listed with how often it came up, and you see how often it was already right. With the voices,
   about 30 seconds. Results in another script (Cyrillic for an English word) are left out.
4. With a **TypeSafe Jev** key (Setup), each result is judged: how safe is it to replace everywhere? Garbled
   versions of the word score higher; real words, other names and specialist terms score lower. **Tick what Jev rates
   at least** (a slider, 30% to start, remembered) ticks everything from there up; change any row after. Without a
   key, results that came up twice and aren't ordinary dictionary words are pre-ticked.
5. **Add to Heard as**. Results already in the word's list show a dimmed tick and "already in your list", and the
   count above the list says how many. The results list ticks a row with one click anywhere on it; hover a row for where each result
   came from (your takes or the voices).

Tip: if your first name comes out right and the surname doesn't, add and train the surname as its own entry too.

## The menu bar icon

The Wrangler, the Voice Pipes cowboy, in his hat. While you're recording he raises an arm and swings a lasso over
his hat. A dot appears when an update is waiting, a speaker shows while something is read aloud, and a warning
triangle means Setup needs attention.

Hover over the icon to see the current input. Click the icon (or run `vp open menu`) for the launcher.
Click a track to run it. A hollow square and muted shortcut mean its hotkeys are off. Hover over any track
to see its steps and every shortcut spelled out, including those behind a `+N` count.

### Choosing the microphone

Click the mic name beside **Tracks**. The list follows **Sundown** or **Daylight** and updates as you connect
devices. Choose **System default** to follow your Mac. The second line names that input. Choose a named mic to
use it only in Voice Pipes. The checkmark marks your saved choice.

- **Fallback** names the mic in use while your choice is **Offline**. Voice Pipes switches back when it returns.
- **REC** names the mic recording now. A track’s own Microphone or Teleprompter block can override the app
  default. Changing the default leaves that override and the current take alone. Vocabulary training uses the
  new choice at the start of a new series.
- With the list open, use ↑ and ↓ or type the first letter to highlight a choice. Return or Space selects it.
  Esc or a click elsewhere in the panel closes the list. ← and → change readiness immediately.

Under **Keep microphone ready**, choose **Always** for instant starts, **After use** to keep the mic open for
five minutes after a take, or **Off** to release it between takes. A closed mic takes a moment to start.
Bluetooth mics close between takes in every mode. macOS shows its own orange microphone control while an app
is using the mic. These settings are also in **Open main window → Setup → Microphone**.

### Opening the full app

**Open main window** takes you to the track editor, History, Vocabulary and Setup. The panel’s History copy
buttons copy just that result and briefly show a checkmark. Click the version for About or **Check now** to
look for an update. When an update is ready, **Install…** appears at the top of the panel.

**Appearance** (Setup → Appearance): **Auto** follows your Mac, **Daylight** is always light (bone paper and ink),
**Sundown** is always dark (desert earth, sunset accents). The HUD stays dark either way.

## The HUD

A slim tag at the bottom of the screen. It lets clicks through when it has no buttons.

| Tag | Meaning |
|---|---|
| `MIC waking up` | Wait for **REC** before speaking. The mic has yet to deliver sound. |
| `■ REC 00:04` + level bars | Recording |
| `■ REC 00:11 …your words▌` | Recording with a streaming or chunked Parakeet mode: the words so far, with a cursor |
| `PROC 312ms` **×** | Processing since you let go; **×** stops the run |
| `OK 186ms` | Done — total processing time; fades in under a second |
| `COPIED` | The text is on your clipboard. Click the field you wanted and press **⌘V**. |
| `SENT` **Copy to clipboard** | Voice Pipes sent ⌘V but couldn't verify the result. If the words are missing, click **Copy to clipboard** within a few seconds, then paste where you want them. |
| `READ 42%` / `PAUSED 42%` / `VOICE ···` | Reading aloud / paused / preparing the voice, with **⏸/▶** and **⏹** buttons (pressing the track's hotkey again also pauses and resumes) |
| `ERR …` **details ›** | What went wrong, first line (stays 8 seconds); **details ›** opens the run in History with the whole error |
| `OK … · <model> failed, passed through` **details ›** | The run finished, but an LLM step failed and handed its input on unchanged |

**When focus moves.** Start dictation in the field you want to use. If another app takes focus, the original
field changes or disappears, or the shortcut stays held, Voice Pipes skips the keystroke and copies the text
automatically. This replaces your previous clipboard, even with **Restore previous clipboard after pasting** on.
After sending ⌘V, Voice Pipes checks the inserted text when the editor allows it. Some editors hide that information
or change the formatting. Check the field before pasting again. A newer copy always takes priority over restoration.

**Follow along.** While anything is read aloud, the tag's third button (☰) opens a card above it with the whole
text, a sentence per line: the one being read is lit with a lavender bar, finished ones dim, and the card scrolls
with the voice, with a thin underline running under the word being spoken (exact with macOS voices, estimated with
the others). Click any sentence to read from there. Hold the pointer over the card to scroll ahead; it follows the
voice again when the pointer leaves.
**−** and **+** change the speed live (0.6–2×, for this reading only; the track's speed stays as set). The card
stays open for later readings until you close it (˅). From a terminal: `vp open reading`, `vp close reading`,
`vp speed 1.4`.

**Keys while reading.** The HUD takes the keyboard without bringing Voice Pipes forward: by default as soon as
reading starts; **Setup → Reading** (or `vp reading keys …`) sets *Always*, *Point or click* (it doesn't count if
the HUD appears under a resting pointer), *Click* or *Never*, and whether clicking away keeps reading or stops. While it has the keys (**KEYS ON** shows in the HUD): Esc stop, Space pause, j/↓ next sentence,
k/↑ previous, h/− slower, l/= faster, g start, G end. Change any of them there or in config.toml
`[settings.reading]` (or `vp reading key <action> <keys>`); `[settings.reading.global]` (`vp reading shortcut`) adds shortcuts that work in any app, only while something is
read (none by default; include ⌃, ⌥ or ⌘). A ⌘ shortcut gives the keys back. `vp next`, `vp prev`, `vp speed`
do the same from a terminal.

Under the tag, a second line names the model answering, once an LLM or Route step has run: for Route · Jev, the
route, its model, and Jev's time and confidence, e.g. `quick → claude-haiku-4.5 · Jev 262 ms 100%`.

The full text and per-step timings of every run are in **History**.

## History

Everything a track produces is kept, so a dictation that went nowhere (you clicked away, the paste had no text
field) is never lost. The menu bar panel shows the last three runs with a copy button each; **All N →** opens
**History** in the Voice Pipes window, where you can search everything, copy any run back to the clipboard, and see
each step's time. A run that failed partway keeps the text it had, marked with what went wrong. When later steps
changed what you said (a question and its answer, dictation and its cleanup), what transcription heard is shown
above the result. Runs are grouped by day; the chips next to the search box filter by track (**Errors** shows only runs that stopped on an error or had a step pass its input through), and each run's steps
are listed in order with their times, coloured by kind (transcription blue, transforms lavender, outputs green).
Every run is kept, for good (in a small database; the window loads older runs as you scroll); **Clear history…** removes them all.


**Run log.** Click **▸** (or the run's header) to open its log: each step with its time and output (**more**
shows the full text), Jev's pick for a Branch or Route with the ones not taken, and what each step used: tokens
and exact cost for LLMs, seconds and cost for cloud transcription, characters and an estimate (≈) for cloud speech,
"on this Mac" for everything local. A step that failed shows what went wrong and what the next step got instead.
For hotkey dictation, the Microphone row shows whether the mic was already live or how long it took to hear
sound. Processing time starts when you finish recording. For live transcription the transcription row shows
how long you waited for the last words after release.
**Copy log** copies it all as text. The strip at the top totals today and the last 7 days. `vp history show <n>`
prints a run's log; `vp history usage` the totals for today, 7 and 30 days. Runs from before 1.7.2 have no log.
## About

Click the version at the bottom of the panel or choose **About Voice Pipes** in the app menu while the main
window is open. About shows the version, your first few hotkeys, **Release notes** and **Check for updates**.

## Setup

- **Checks** — Microphone, Accessibility, Parakeet, on-device voices, OpenRouter key (validated live), shortcut
  clashes, track errors. **Fix…** opens the live permission guide and leaves existing grants in place. **Copy diagnostic report** in the Setup toolbar copies the Mac name,
  app and macOS versions, check results, track names, shortcuts and block types. The button confirms the copy.
  Review the report before sharing it.
- **Connections** — OpenRouter and TypeSafe (Jev), each with what it's used for and a status (OpenRouter's key is
  checked live). A saved key shows masked, e.g. `sk-or-v1-••••••••••••3f9a`. To replace it, paste (⌘V, or the
  **Paste** button, which fills the field from the clipboard) or type the new key: it stays in the field, with a
  masked preview and its length, until you click **Save** or press Return. **Revert** or Esc drops it. If the
  Keychain refuses a key, the reason shows in red under the field and the key stays there to try again. **Remove key** deletes it. OpenRouter's model list and **Reload models** sit here too. Jev
  is used by Route and Branch steps and vocabulary training.
- **On this Mac** — status of local transcription and speech models, with **Load now**.
- **Microphone** — **Input**: which mic tracks record from, *System* (follows macOS's input) or a mic by name.
  A track can record from another mic: open its **Microphone** block and pick one (*App default* follows this
  setting). A named mic that isn't plugged in records from the system input until it's back. **Keep the microphone ready**: *Always* (the default), *After use* (5 minutes after each take)
  or *Off*. While the microphone is open, a take starts instantly and includes the half second before you pressed,
  so your first word isn't clipped. macOS indicates microphone use while it's open. With *Off*, the mic opens when
  you press: 0.15–0.5 s later, depending on the mic. Bluetooth headsets are never kept open, because that would put
  them in call mode, so a track set to a headset starts a moment after you press; a track on the laptop's mic stays
  instant. Readiness applies to the inputs used by enabled tracks. Same as `input` and `microphone` under `[settings]` in
  config.toml, and `input = "…"` in a track's microphone block; `vp inputs` lists the names.
  **Pause music while recording** (off by default): Apple Music and Spotify pause while you record (a hotkey take,
  `vp listen`, `vp ask`) and resume when the recording ends; a player that wasn't playing is left alone. macOS asks
  once to let Voice Pipes control each player (when you switch it on, or after the first take with that player
  open). Browsers and other players aren't paused. Same as `pause_music` under `[settings]`.
- **Archive** — **Save every run as text** keeps a plain-text copy of every run beside History: one Markdown file
  per day, by year and month (`2026/10/2026-10-09.md`), in the folder you choose (**Choose…**; default `~/Documents/Voice Pipes`). Each run gets
  its time and track, the microphone, the app in front when you pressed, how long you spoke, how long it took, the
  models it used, then the text, and what transcription heard when a later step changed it. Off by default; turning
  it on starts from that moment, not from the start of History. Runs are written as they finish. If the folder can't
  be written (a drive unplugged, say), the status line says so and the missed runs are written once it can, within a
  minute. Same as `[settings.archive] enabled` and `folder` in config.toml. **`vp history archive`** writes the
  whole of History into the archive folder the same way (each day's file whole, so it's safe to run again);
  `--to <folder>` writes a copy anywhere else, app running or not.
- **Updates** — version, **Check now** and optional **Enable notifications…**. No notification request at first launch. The bar along the bottom of the main window shows the same: the version,
  *up to date* (hover for when it last checked) with **Check now**, or *x.y.z available* with **Install…**.
  The panel shows the status at the bottom and offers **Install…** at the top when an update is ready.

## The config file

Everything you build lives in **`~/.config/voice-pipes/config.toml`** (tracks, hotkeys, settings) and
**`vocabulary.toml`** beside it, readable and commented, with JSON Schemas (`config.schema.json`,
`vocabulary.schema.json`) so editors such as VS Code with Even Better TOML check them as you type. The full block
reference is at the end of `config.toml` (and `vp help config`).

```toml
[[track]]
id = "fast-dictation"            # how `vp run` and agents name it
name = "Fast dictation"
color = "apricot"
hotkeys = [{ keys = "option+space", mode = "hold" }]

  [[track.step]]
  type = "microphone"

  [[track.step]]
  type = "transcribe"
  model = "parakeet"
```

- **Saves apply within a second.** A file that doesn't check out is not applied: the last good version keeps running,
  and Setup → Checks (and the panel) say what's wrong, with the line and a "did you mean" where it can.
  `vp config check` checks without applying.
- **Edits in the window write the file back** in the same layout and comments. Comments you add yourself aren't kept.
- **Backups:** every change keeps the previous version in `backups/` (the newest 50 of each file);
  `vp config backups` and `vp config restore <n>`.
- **Secrets never go in the file.** Provider keys: `vp auth`. Your own tokens for http blocks:
  `vp secret set <name>`, then `${secret:<name>}` in a url, header or body (`${env:NAME}` reads the app's own environment, which is launchd's, not your shell's: set it with `launchctl setenv` or use a secret).
- Upgrading from 1.5 moves your tracks and vocabulary into these files once; the old JSON files stay as last-good copies.

## The command line: `vp`

An installed copy links `vp` and `voicepipes` automatically. Finder uses `~/.local/bin` on first launch.
The installer reuses an existing link directory or picks a writable `/usr/local/bin` or `~/.local/bin`.
**Setup → Command line and agents** shows where. Choose **Reinstall** to repair the links. The skill has its own button.
If another program owns either name, both names are left alone. Run the bundled command directly:

```sh
"/Applications/Voice Pipes.app/Contents/MacOS/VoiceTools" --cli setup --json
```

Run `vp` alone for live state. Output is TOON by default (compact, for agents; `--json` for JSON), long text is
truncated unless `--full`, errors print on stdout with a code and a hint, and exit codes are 0 (ok), 1 (error),
2 (bad usage). File commands work offline. Most live commands start the app when needed. See the
[CLI reference](https://voicepipes.app/docs/cli).

| Command | Does |
|---|---|
| `vp` | Live state: the app, config health, tracks, what to run next |
| `vp inputs` | List the app default, the Mac’s current input, device names and microphone tracks. To see the mic recording now, run `vp open menu` and look for **REC**. |
| `vp setup [--check]` | Check local dictation and open missing steps. `--check` leaves the app and windows alone. |
| `vp status` | Permissions, dictation readiness, models, keys (masked), problems |
| `vp tracks` · `tracks show <id>` · `tracks enable/disable <id>` · `tracks duplicate <id>` | List, inspect, switch tracks on or off (enable refuses a hotkey clash without `--force`), copy one (starts off) |
| `vp run <id> [--text "…"]` | Run a track. Text (or piped text) starts at its first block that takes text; a microphone track without text records until you stop talking. Prints the final text |
| `vp say "…" [--model --voice --speed]` | Speak (default Pocket TTS on this Mac) |
| `vp play <file> [--transcript <json>] [--speed]` | Play an audio file with its text in the follow-along card (ElevenLabs alignment or a word list; without one, Parakeet transcribes it) |
| `vp record-vo --script <file\|-> --out <take.wav\|.m4a> [--input --countdown --title --note]` | Teleprompter: the script in the HUD follows you as you read; retake, play back, keep. Writes the take and `<take>.timings.json` (word, sentence and `[marker]` times) |
| `vp listen` · `vp ask "<question>"` | Record until you stop talking and print the transcript; `ask` speaks the question first |
| `vp transcribe <file>` | Transcribe an audio file on this Mac (or `--model <openrouter-id>`) |
| `vp stop` · `pause` · `resume` | Control speech and recording; `vp stop` also stops a run that's processing |
| `vp speed <0.6–2.0>` · `vp next` · `vp prev` | Steer what's being read aloud |
| `vp reading [keys / click-away / key / shortcut / reset]` | When the HUD takes the keys while reading, and which keys |
| `vp history [--limit n \| --all] [--track --search --since]` · `history show <n>` · `history usage` · `history export` | Any run ever with its cost; one run's log; totals; whole runs as JSON lines |
| `vp vocab [add/remove/test/train]` | The Fix words list |
| `vp config [check/schema/backups/restore/reload/open/path]` | The config file |
| `vp models --capability text\|transcription\|speech` · `vp voices --model <m>` | What you can pick |
| `vp auth [login openrouter / set <provider> / remove <provider>]` | Keys (Keychain). `login openrouter` signs in through the browser; `--headless` then `--code <code>` without one |
| `vp secret [set/remove]` | Your own secrets for http blocks |
| `vp watch` | Stream run events as they happen |
| `vp open <target> [--step --route --field --section --track --search --run --word --add --background]` | Show any window, page, block or field: `main`, `menu` (the menu bar panel), `reading`, `track <id>`, `history`, `vocabulary`, `setup`, `onboarding`, `about`, `config`. What it points at flashes; it answers with what's on screen |
| `vp close <target>` · `vp ui` | Close `main`, `menu`, `reading`, `about`, `onboarding`, an open `sheet`, or `all`; print what's on screen |
| `vp update` | Check for updates |
| `vp install [--dir <dir>]` · `vp agents install [--hook]` | Link the command or install managed skills. The Claude Code hook is optional. |
| `vp agents status` · `vp agents print` | Check file ownership and automatic updates or print the current bundled skill. |
| `vp uninstall [--everything] [--keys] [--yes]` | Remove Voice Pipes (also Setup → Uninstall…). Keeps history, pipes, config and keys by default, so a reinstall runs first-run setup with your pipes in place; without `--yes` it only lists what would go |
| `vp agents read-aloud [off/long/attention/all]` | What agents read aloud to you unasked |

## Agents

`vp agents install` writes `skills/voice-pipes/SKILL.md` under `~/.claude` for Claude Code and `~/.agents` for
Codex and compatible agents. The terminal installer does this too. The app in Applications refreshes managed
skills at launch for agents it finds. Older, unmodified `~/.codex` copies migrate to the shared directory
to avoid duplicate entries. Edited files and symlinks stay in place. `vp agents status` reports them and
`vp agents print` gives you the bundled text for comparison. Restart the agent session if needed.

`vp agents install --hook` optionally adds a Claude Code session summary, backing up `~/.claude/settings.json`
first. `vp agents uninstall` removes managed files and the Voice Pipes hook. It leaves `.agent-skill-off`
beside config.toml to pause automatic installation until `vp agents install`. If you move the app, it repairs
writable command links and refreshes the existing hook. See [agent setup](https://voicepipes.app/docs/agents).

**What agents read aloud.** By default, anything that needs your attention. `vp agents read-aloud off|long|attention|all` (or `[settings.agents] read_aloud` in
config.toml) tells every agent what to read to you unasked: nothing, long text (summaries, reports), long text plus
anything that needs you (questions, finished tasks, problems), or every reply. `long_text` sets what counts as long
(characters, default 600). Agents read a spoken version and keep code and links on screen.

Agents can show you what they're doing without screen access: `vp open track <id> --step 3 --field prompt` opens the
editor at that block with the cursor in its instructions. When an agent edits `config.toml`, the open editor flashes
what changed and opens a single new or changed block, so you can watch a track being built.

## Your data

| Where | Contents |
|---|---|
| `~/.config/voice-pipes/config.toml` | Tracks, hotkeys, settings (see above) |
| `~/.config/voice-pipes/vocabulary.toml` | The Vocabulary list |
| `~/.config/voice-pipes/backups/` | Earlier versions of both |
| `~/Library/Application Support/VoiceTools/history.sqlite` | History: every run's text, what was heard, timings and log, kept for good. **Clear history…** empties it. (`history.json` beside it is the pre-1.9 history, imported once and kept as a backup) |
| Your archive folder (Setup → Archive) | One Markdown file a day of every run, when **Save every run as text** is on |
| `~/Library/Application Support/VoiceTools/tracks.json`, `vocabulary.json` | Last-good copies the app falls back on |
| `~/Library/Application Support/VoiceTools/models-cache.json` | OpenRouter's model list (refreshed daily) |
| `~/Library/Application Support/VoiceTools/control.sock` | How `vp` talks to the app (only you can open it) |

On-device models are cached by FluidAudio in `~/Library/Application Support/FluidAudio/Models/`. API keys and your
secrets are in the login Keychain under `io.github.brancusi.voice-tools`.
