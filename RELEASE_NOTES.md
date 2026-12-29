Voice Pipes (formerly Voice Tools): a menu bar app that runs tracks, hotkey-triggered pipelines for dictation and read-aloud.

**1.27.1**
- Voice Pipes now shares its local recorder, silence detector, English and Eastern Armenian models through the VoicePipesCore Swift library. Existing tracks and shortcuts keep working.

**1.27.0**
- Check installed models against tested checksums by language. Try your own compatible Piper and Lapillus files separately as experimental models.
- Dictate in Eastern Armenian with Lapillus v2 on macOS 15 or later. Listen to Armenian text with Gor. Both run on your Mac.
- Install these models from Setup or use `vp models install` with a supported Hugging Face link. Gor needs uv during setup.
- Apps can interrupt their own read-aloud sessions when you start speaking.

**1.26.0**
- **Choose your dictation shortcut during setup.** Keep Option–Space, or click **Change…** and press the keys you prefer. If you already have a shortcut, setup shows it.
- **See when practice worked.** Dictate a sentence in the welcome window. Once your words appear, a checkmark confirms you’re ready to use Voice Pipes.
- **Paste into newly opened editors.** Some Electron apps take a moment to make the text field available. Voice Pipes starts looking for it while you speak and keeps your text on the clipboard if the destination is lost.

**1.25.0**
- **Start dictating with two permissions.** Open Voice Pipes from Applications, allow the microphone and switch on Accessibility. A small window gives you the app icon to drag into the list. Try holding Option–Space right there, or go straight to your own app.
- **Get started with Claude Code or Codex.** Ask your agent to install Voice Pipes using `https://voicepipes.app/install.md`. The installer checks the signed app, sets up `vp` and the skill, and opens any missing steps. `vp setup --check` reports what still needs attention.
- **Keep setup local.** Fast dictation and Read aloud work without a key. New installs leave cloud shortcuts off and let you opt into update notifications later. Existing tracks, edited skills and shared skill links stay yours.

**1.24.0**
- **Pick a mic without leaving the panel.** Click the mic beside **Tracks** to see the system input, connected devices and **Keep microphone ready** together in your theme. Use ↑ and ↓ to browse, Return to choose and Esc to close the list.
- **Read shortcuts at a glance.** Larger, spaced symbols separate the modifiers from the key. An outlined square means the track’s shortcuts are off. Hover over a track to see every shortcut spelled out.
- **Find the main window and diagnostics.** Choose **Open main window** for Tracks, History, Vocabulary and Setup. Click the version for About and release notes. **Copy diagnostic report** now lives in Setup, and the copy buttons in History confirm when the text is on the clipboard.
- **Check your setup from the terminal.** `vp inputs` includes a disconnected default even if every track uses a different mic. The config schema now recognizes agent preferences and reading shortcuts.

**1.23.0**
- **Switch microphones from the menu bar.** Hover over the Voice Pipes icon to see your mic, or click the mic name beside **Tracks** to change it. Choose **System** to follow your Mac or select a mic just for Voice Pipes.
- **See which mic is recording.** **REC** shows the actual input, including a track's own choice. If your preferred mic disconnects, Voice Pipes shows the fallback and switches back when it returns. You can change the default without interrupting a recording.
- **Control when the mic stays open.** In the same menu, open **Keep Microphone Ready**. Choose **Always** for instant starts, **After use** to keep the mic ready for five minutes, or **Off** to release it between takes. macOS shows its orange microphone control while the mic is open.

**1.22.0**
- **Recover a dictation when focus moves.** If another app takes focus or Voice Pipes loses the original text field, it skips the paste and puts your words on the clipboard. When you see **COPIED**, click where you want the text and press ⌘V.
- **Copy straight from the HUD.** Some editors can't confirm a paste. If you see **SENT** and the words are missing, click **Copy to clipboard** in the HUD. Restoring the previous clipboard also respects anything you've copied since.
- **Get the first word after reconnecting a mic.** With **Keep the microphone ready** set to **Always**, Voice Pipes opens the mic when you grant permission, reconnect it or switch back from Bluetooth. History shows whether the mic was already live or how long it took to hear sound.
- **Less waiting after you let go.** Fix words prepares your vocabulary while you speak and reuses it until you edit the list. This especially helps with large vocabularies. Preparing audio for cloud transcription is faster too.

**1.21.3**
- **Record with more than two inputs.** You can leave an interface like the MixPre-6 in eight-channel mode. Dictation, Save audio and voiceovers now open the interface and use the channel carrying sound.
- **Clearer microphone errors.** The recording indicator shows what went wrong and puts the next step on a separate line. If the input format fails, you'll see the microphone name, channel count and sample rate.

**1.21.2**
- **Audio interfaces with the mic on input 2 now record.** Voice Pipes used only a microphone's first channel, so an interface that sends your mic on its second channel (a MixPre-6 with the mic plugged into input 2, for example) recorded silence, even though QuickTime heard it fine. It now uses the channel that's actually carrying sound, for dictation, Save audio and voiceovers alike. A stereo pair still records from its first side unless the other is clearly louder.

**1.21.1**
- **Choose folders in Finder.** Every setting that names where files go, the Save audio and Teleprompter blocks' folders and the archive folder, now has **Choose…**, which opens Finder's folder window (you can make a new folder there), and **Show in Finder**. You can still type a path. A folder that doesn't exist yet says it will be made on the first save, and Show in Finder opens the nearest folder above it.

**1.21.0**
- **Save audio block: record straight to a file.** Put **Save audio** after a Microphone block and the track keeps what you recorded as a WAV, FLAC, M4A or MP3 file in a folder you choose (`~/Music/Voice Pipes` by default), named after the track and the time. It saves at your microphone's full quality, not the reduced copy used for transcription. Microphone + Save audio on its own is a quick recorder on a hotkey; add Transcribe after it to keep the recording and the words. It can also pass on the file's path instead, for a block that wants it. MP3 needs LAME or ffmpeg installed (`brew install lame`), because macOS doesn't include an MP3 encoder; the block says so if it's missing.

**1.20.1**
- **Pick your hotkey while you try it.** The last setup step shows your dictation hotkey in large keys (with "option", "shift" and so on under the symbols), a **Change…** button to press a new combination, and a switch between press-and-hold and toggle. The instruction under it follows what you chose. A combination another track or app already uses is flagged, and a bare letter is refused so it can't take over your typing.

**1.20.0**
- **Uninstall from the app.** Setup → Uninstall… (or `vp uninstall`) removes Voice Pipes properly: the app, its on-device models, caches, permissions, setup state, the `vp` command and the agent skill. By default it keeps your dictation history, pipes, config and API keys, so installing again shows the first-run setup exactly as a new user sees it, with your pipes already in place. Choose "remove those too" for a full clean; it moves your data to the Trash, so Put Back undoes it.
- **Sign in with OpenRouter.** The setup window's Keys step and Setup → Connections have a **Sign in with OpenRouter…** button: your browser opens, you sign in (or sign up) and approve, and the key is saved for you. No copying keys around. Pasting a key still works, and each key has a link to a step-by-step guide.
- **Smoother permissions.** When you switch on the microphone or Accessibility in System Settings, the setup window comes back to the front by itself, and once both are on it moves on to the next step.

**1.19.1**
- **A note on the teleprompter.** `vp record-vo --note "Recording 2 of 7 · the summary"` shows a line of your own above the script, so you know which take of how many you're on and what it's for. It's only for you: it isn't read, recorded or aligned.
- **Markers stay timed when you say it differently.** A sentence reworded as you read it, or with a number written one way and heard the other ("three" and "3"), used to come back with no times, losing its markers. Numbers now match however they're written, and a sentence that still doesn't match is placed by the words you said between its neighbours, so its markers get times (its `matched` score shows how close it was).

**1.19.0**
- **Teleprompter is now a block.** Add **Teleprompter** to any track: it takes text, shows it as a script in the big voiceover panel, records you reading it, and hands the next block the timings (or the transcript, or the take's file path). So a track can, say, take selected text, record you reading it, and post the word and marker times to another app. Its settings are the countdown, the folder takes are saved in, WAV or Apple Lossless, what it passes on, and the microphone. `vp record-vo` runs the same thing from the command line.
- **The voiceover keys stay in the voiceover.** Return, Esc, R and Space used to be taken from every app while the panel was open, so typing elsewhere could stop or retake a take. Now the panel takes the keyboard itself, without bringing Voice Pipes to the front; click elsewhere to type in another app, and click the panel to take the keys back.

**1.18.1**
- **The voiceover teleprompter is big and clear now.** `vp record-vo` fills a large panel: the script in big type, the words you've read lit and the next one marked in coral, a huge 3-2-1 countdown over the script, then an unmissable red **● LIVE** bar with the clock and a wide level meter, and a red border for as long as it's recording.
- **It keeps up with you.** The card used to lag behind and lose its place; it now re-listens to the last few seconds several times a second, so the highlight stays within a word or two of your voice. A take also stops by itself once you've read the last line, as it was meant to.

**1.18.0**
- **Record a voiceover with a teleprompter.** `vp record-vo --script vo.txt --out vo.wav` shows the script in the HUD's card, counts down, and records while the card keeps your place: it listens on your Mac as you read, so the line you're on is lit and the next word marked, through ad-libs, skipped words and restarted sentences. Afterwards press R to retake (or click a sentence to record again from there), Space to hear the take with the script following along, Return to keep it or Esc to cancel. The audio is saved untouched at the microphone's own rate (WAV, or Apple Lossless .m4a), with a timings file beside it giving when each word and sentence of the script was said, and the time of any `[3]`-style markers in the script, for cueing what happens on screen.

**1.17.23**
- `vp play` given a file that isn't audio now says so plainly (`bad_audio`) instead of showing a raw Core Audio error code.

**1.17.22**
- **Play a recorded voiceover with its text following along.** `vp play <file> --transcript <json>` plays an audio file (MP3, M4A, WAV…) in the HUD's follow-along card, the sentence being heard lit and the word underlined, just like a reading. Pause, stop, next/previous sentence, speed and clicking a sentence all work on it. The transcript can be the timing ElevenLabs returns with its speech (`/with-timestamps`) or a simple list of words with start times; with none, Voice Pipes transcribes the file on your Mac first and keeps pace with the audio.
- **A "..." pause no longer splits a sentence** in the follow-along card: text written with "..." for the voice to pause on stays on one line, as written.

**1.17.21**
- **Close an error on the HUD.** When a track stops with an error (say, Read aloud finds nothing selected and nothing on the clipboard), the HUD now shows a **×** you can click to close it right away, instead of waiting for it to fade by itself. The same × closes the "failed, passed through" note on a finished run.

**1.17.20**
- **Pause music while recording.** A new switch in Setup → Microphone pauses Apple Music and Spotify while you record, and starts them again when you stop, whether you're on headphones or the laptop's mic (where music would also leak into the recording). It works for hotkey takes and for agents' `vp listen` and `vp ask`. Only a player that was actually playing is paused and resumed; one you'd paused stays paused. macOS asks once to let Voice Pipes control each player. Browsers and other players aren't covered: macOS no longer lets apps pause whatever is playing. Off by default; `pause_music = true` in config.toml does the same.

**1.17.19**
- **Keys now have a Save button, and you can see what you pasted.** The OpenRouter and TypeSafe fields used to save the moment you pasted and then clear themselves, so whether it worked or not, it looked like nothing happened. Now a pasted (or typed) key stays in the field with a masked preview and its length, like `sk-or-v1-••••••••••••cdef · 73 characters`, until you click **Save** or press Return. **Revert** or Esc throws it away. **Paste** fills the field from your clipboard. If the Keychain refuses the key, the reason shows in red and the key stays in the field so you can try again.

**1.17.18**
- **A Paste button for your keys.** Next to the OpenRouter and TypeSafe key fields (in Setup and in the welcome window) there's now a **Paste** button that saves the key on your clipboard in one click, for when pasting into the field with ⌘V doesn't take.
- **A key that doesn't save now says so.** Voice Pipes used to ignore the Keychain's answer, so a key it couldn't save just vanished from the field, which looked like the paste did nothing. If the Keychain refuses a key, the reason now shows in red under the field (and `vp auth set` reports it). Replacing a saved key also updates it in place now, rather than deleting it and adding it again.

**1.17.17**
- **Installing the app now sets up the agent skill too.** Each time Voice Pipes starts, it puts its skill into every coding agent you have (Claude Code, Codex and others that read `~/.agents`), so they know how to use `vp` without a separate install step. Agents you install later get it at the next start. If you'd rather not, `vp agents uninstall` removes it and it stays removed (`vp agents install` brings it back).
- The website's "Install with your agent" page is gone for now. Download the app, or use the one-line terminal installer; the `vp` command works as before.

**1.17.16**
- **OpenRouter and Jev keys are optional, and the app no longer looks broken without them.** If a track that uses cloud models (like the starter Quick answer) was switched on and you hadn't added an OpenRouter key, the menu bar icon turned into a warning sign and the panel said FAIL · Needs setup. Now a missing key is just a note in Setup naming the tracks that need it, and those tracks still show NEEDS KEY in the sidebar. Dictation and everything on your Mac works without any key. A key that's there but rejected still shows as a problem.

**1.17.15**
- **The agent skill knows the latest features.** Agents that use Voice Pipes (Claude Code, Codex and others) now know that `vp stop` also stops a run that's processing, that the app runs one thing at a time (and answers `busy`), the **Once** hotkey mode, the Selected text and Clipboard inputs, `vp tracks duplicate`, hotkey clashes, `vp inputs` for choosing a mic, and how to spot failed or passed-through runs in History. The skill updates itself when the app does.
- The config reference written into `config.toml` lists the **Once** mode everywhere it lists hold and toggle.

**1.17.14**
- **Fixed for real: typing in the middle of LLM instructions jumped the cursor to the end.** The earlier fixes (1.17.7, 1.17.11) worked when text was inserted by other means but not for actual typing: right after each key, the editor was handed the text from before that key, which also sometimes swallowed the first letter you typed. The instructions field (LLM, Route and Text template) is now a plain macOS text view that keeps your cursor and every keystroke. It looks and works as before, including Insert {{input}}, the highlighted tokens, resizing and Undo.

**1.17.13**
- **Errors are easier to see and read.** When a track stops on an error, the HUD now shows just the first line, stays up for 8 seconds instead of 4, and has a **details ›** link. Click it to open History with that run expanded, showing the full error and every step.
- **Failures that passed the text through no longer look like success.** If an LLM step fails while set to pass its input through, the HUD now says so (for example "claude-opus-5.5 failed, passed through"), with the same **details ›** link.
- **New Errors filter in History.** Next to the track chips, **Errors** shows only runs that stopped on an error or had a step pass its input through.
- **OpenRouter errors are readable.** Instead of a block of JSON you get OpenRouter's own message, like "This request requires more credits…".
- **Fixed: LLM steps could fail with "requires more credits" while the key still had money on it.** Voice Pipes didn't set a reply length, so OpenRouter held enough credit for the model's maximum (65,536 tokens) on every call. That's more than a key with a monthly limit may have left. Replies now ask for twice the input length, at least 8,192 tokens and at most 32,768, which is plenty for rewrites and answers.

**1.17.11**
- **Fixed: typing in the middle of a Branch question or a "Use when" description jumped the cursor to the end.** 1.17.7 fixed this for instructions, but the shorter fields (a Branch's question, each branch's and route's Use when, names, an HTTP step's URL and body) still sent the cursor to the end with every key. They now keep it where you're typing.

**1.17.10**
- **Choose whether an LLM step gets your vocabulary.** Until now every LLM step (and every Route) quietly added your whole Vocabulary list to its instructions as a glossary. A capable model usually spells names right on its own, so you can now set **Vocabulary** to **Off** on any LLM step or route. Existing tracks keep working as before (on).
- **Or place it yourself with `{{vocabulary}}`.** Put `{{vocabulary}}` anywhere in the instructions (there's a button for it next to Insert `{{input}}`) and your list goes exactly there, for example "Names to spell exactly: {{vocabulary}}". When it's in the instructions, the list isn't added a second time at the end.
- The Fix words block is unchanged: it only runs in tracks that include it.

**1.17.9**
- **Start a track from your selection or your clipboard.** Add step now lists **Selected text** and **Clipboard** as inputs of their own. Selected text takes whatever is highlighted in the app you're in and leaves your clipboard as it was; Clipboard takes what you last copied. Either one hands its text to the next step, like the microphone does. (They're the Text block with one source ticked, so you can still combine sources in one block.)

**1.17.8**
- **More room for instructions, and you can resize it.** The instructions field for LLM steps (and Route and Text template) now opens about ten lines tall, up from four. Drag the bar on its bottom edge to make it as tall as you like; it remembers the height. Longer text scrolls inside it.

**1.17.7**
- **Fixed: typing in the middle of instructions jumped the cursor to the end.** In an LLM step's instructions (and a Route's, and a Text template), every character typed anywhere but the end sent the cursor to the end of the text. The cursor now stays where you're typing.
- **Insert `{{input}}` with a button.** Under the instructions there's now an **Insert {{input}}** button that puts it right at the cursor (Text template also offers `{{input_json}}`). `{{input}}` is highlighted in the text, so it's easy to see where your words will go. You can still type it by hand.
- **The model and Add step lists now open right under the button**, instead of appearing in the bottom-left corner for a moment first.

**1.17.6**
- **Fixed: the app could still freeze when opening the model list for an LLM step.** 1.17.4 made the list itself fast, but the pop-up that holds it could get stuck resizing itself: it fitted itself to the list, which made the list measure itself again, over and over, at full CPU. The pop-up now resizes once things have settled, and stops if it keeps changing. The same fix applies to the Add step pop-up.

**1.17.4**
- **Fixed: opening the model list for an LLM step could freeze the app.** The list re-sorted all of OpenRouter's ~460 models once for every row it drew, so a single redraw took about 18 seconds, and moving the pointer or typing started another. That's the spinning wheel you could only escape by force-quitting. It now opens and redraws in about 25 ms. The model pickers for transcription and speech get the same fix.

**1.17.3**
- **Stop a run that's taking too long.** While the HUD shows PROC, there's now a **×** next to it. Click it to stop the run straight away, for example when a cloud model hangs. Nothing gets pasted, and the text it had so far (your transcript, for instance) is saved in History marked *Stopped*, so you can still copy it. `vp stop` does the same.
- **A second shortcut no longer interferes with a run that's still working.** Pressing a track's shortcut while another run was processing used to start the new one on top of it, and the two could mix up their text or paste into the wrong place. Now the shortcut is ignored until the run finishes, and the HUD says *busy, × stops it*.

**1.17.2**
- **History no longer shows a long take twice.** When a step like Fix words changed only a few words, History printed the whole transcript again above the result, so it looked like a duplicate. Now it lists only what changed, like `› gonna → going to ×4`. If a step rewrote most of the text (a translation or an LLM cleanup), you still see the full original.

**1.17.1**
- **The archive is now sorted into folders by year and month** (`2026/10/2026-10-09.md`), so it stays tidy as it grows. Files from 1.17.0 are moved into place.
- **Archive your whole history in one go.** `vp history archive` writes every run you've ever made into your archive folder in the same daily files. Running it again rewrites the same files, so there are no duplicates. `vp history archive --to <folder>` makes a copy anywhere else, even when the app isn't running.

**1.17.0**
- **Keep a plain-text copy of every dictation.** Turn on **Setup → Archive → Save every run as text** and Voice Pipes writes each run to a Markdown file for the day (like `2026-10-09.md`) in a folder you choose. Each entry has the time, the track, the microphone, the app you were in, how long you spoke, how long it took, the models it used, and the text, plus what was first heard if a later step changed it. The files open in any text editor and are easy to search, sync or back up.
- It's off until you turn it on, and starts from that moment. Runs are written as soon as they finish. If the folder can't be written for a while (an unplugged drive, for example), Setup says so, and the missed runs are written once it's back, so none are lost.
- History now also remembers which microphone each take used and which app was in front.

**1.16.4**
- **The HUD now shows when the microphone is actually listening.** Bluetooth headphones like AirPods need almost a second to switch into microphone mode, and anything said in that time was lost while the HUD already showed REC. Now the HUD shows "MIC waking up" until sound comes through, then REC: start talking when you see REC. Wired and built-in mics are kept open, so they go straight to REC as before.

**1.16.3**
- **Fixed: the app could quit when you switched to a chosen mic after using AirPods (or another headset) as the system mic.** When a headset switches between music and call mode, the chosen mic stopped hearing anything and the app crashed while reopening it. Voice Pipes now opens microphones in a way that doesn't involve the speakers or headphones at all, so a headset changing mode no longer affects a different mic.
- Takes start a little sooner: sound now arrives about 10 ms after the microphone opens, down from about 100 ms.

**1.16.2**
- **Fixed: a microphone picked by name could record nothing.** If the system's input was something else, AirPods for instance, the chosen mic often stayed silent. It now records in the mic's own format, so the two don't have to match.
- **Fixed: the app could crash when you took out headphones or the audio devices changed.** It now waits a moment for the new device and carries on.
- If the open microphone stops sending sound (its device changed underneath it), it reopens on its own within a second, mid-take or between takes. If you plug a chosen mic back in, it's picked up again.
- **Voice Pipes is now open source**, under the MIT licence, at github.com/brancusi/voice-pipes.
- **Install this one by hand, once.** Updates are now signed with a new key, so 1.16.1 can't install it on its own: download the DMG from voicepipes.app or the releases page and drag it into Applications. Your tracks, settings and permissions stay as they are, and later updates install themselves again.

**1.16.1**
- Fixed: while recording takes, the "REC", take number and timer no longer break onto several lines. When there's no room they're dropped instead (take number first, then the level meter), and the buttons keep their size.

**1.16.0**
- **Redo a take while training a word.** Stumbled over the sentence? **Redo take** (R) starts that take over with the same sentence; **Discard take** (Esc) stops without keeping it. Esc no longer closes the training sheet mid-recording and loses your takes.
- **Training keeps only the word, even when you stumble.** What you said is now lined up with the sentence word by word, and only the part between the correctly heard words around your word counts, so a slip elsewhere in the sentence can't turn into a false mishearing. When the words right next to it were misheard too, that take is set aside rather than guessed at, and the summary says how many.
- **Long Heard-as lists get their own view.** The count button beside a word's Heard as (e.g. "112 ⤢") opens the whole list alphabetically, searchable, one per row with its own remove button, and a field to add more. Spellings in another script and ones made only of ordinary English words are marked, and the other-script ones can be removed in one click.
- When training finds a spelling that's already in the word's list, it now shows as "already in your list" (with a dimmed tick) instead of looking left out.
- "Ordinary words" checks English only, so Spanish or Dutch look-alikes are no longer marked.

**1.15.1**
- **Fixed: deleting a vocabulary word crashed the app.** Removing a hotkey, a step, or a step inside a branch could crash the same way; all four are fixed.

**1.15.0**
- **New starter track: Quick answer.** Hold ⌥ Q, ask anything, and hear a short answer. It looks things up on the web when it needs to: Jev sends each question to a quick model, a web search or a deeper one, and Pocket reads the reply on your Mac. It needs an OpenRouter key; without a Jev key, the quick model answers everything. If you already have a track called Quick answer, it's left exactly as it is, and if ⌥ Q is taken, the new track comes without a hotkey.
- A track that needs an OpenRouter key you haven't added says **NEEDS KEY** in the sidebar, and its editor has **Add a key in Setup →**.
- Keys like Forward Delete, Home and Page Up now show their symbols (⌦, ↖, ⇞) instead of a blank.
- On/off switches (a track's Enabled, a word's Always exact) are drawn in the app's colours: purple when on, muted when off.
- The Parakeet step is just "Parakeet v3" in the editor, as in the run log, which says "on this Mac".

**1.14.1**
- Shortcuts read the same everywhere: "⇧⌘C", with no space between the keys, in the sidebar, the menus, the HUD and Setup. Named keys keep their space ("⌥ Space").

**1.14.0**
- **A new trigger: Once.** Each press runs the track once, from the start. It suits tracks like "read this page aloud" or "summarize what I've selected": press again while it's reading and it starts over with whatever is selected now (Toggle would pause instead). On a microphone track, one press records until you pause, so there's nothing to hold or press again. Pick it next to Toggle and Press & hold in a track's Triggers, or `mode = "once"` in config.toml.
- **The right-click menu matches the rest of the app.** Right-click (or Control-click) a track in the sidebar for a menu in Voice Pipes' own style, headed by the track's colour, name and hotkey: Run now, Duplicate, Enable or Disable, and Delete. The arrow keys and Return work in it, and Esc closes it.

**1.13.0**
- **Duplicate a track.** Right-click a track in the sidebar for Duplicate, Enable or Disable, Run now and Delete. The same are in a new **Track** menu in the menu bar (Duplicate is ⌘D), and the editor has a Duplicate button. The copy appears right below the original and starts switched off, so it doesn't fight the original for its hotkey: give it its own, then turn it on.
- **No more silent hotkey clashes.** Turning on a track whose hotkey another enabled track already uses now asks you first, naming both tracks: turn the other one off, or leave this one off. The editor's warning names the other track too.
- For agents: `vp tracks duplicate <id>`, and `vp tracks enable` refuses a clash unless you add `--force`.

**1.12.0**
- **Training sentences are written for your word.** When you train a word, Voice Pipes now writes six natural sentences for it, in the sense you use it (a terminal user interface, not the travel company), instead of the stiff built-in ones. They're quicker to read the way you'd really dictate. If a word has several meanings, type what it is in **What is it?** and you get new ones; **New sentences** writes another set. It takes about two seconds with an OpenRouter key; without one, the built-in sentences are used.
- The other voices read the same sentences you do.
- The website's install page links straight to the agent's instructions, so you can read exactly what your agent will do before pasting the link.

**1.11.0**
- **Training a word finds the mishearings that really happen.** Training now has you read the word in a short sentence, the way you'd dictate it, and keeps only the part where the word was. Said on its own, a word gets misheard in ways real dictation never produces (Parakeet would sometimes answer in another language), which is where odd entries like Cyrillic spellings came from. Results in another script are now left out.
- **More voices join in.** Besides your takes, the Mac's English voices now read the sentences too, along with the on-device ones. In tests they found most of the mishearings that turned up in real dictation.
- **A slider sets what gets ticked.** "Tick what Jev rates at least 30%" ticks every result from there up, and you can change any row after. It starts at 30%, not 60%: Jev's numbers run low, so 60% left most genuine mishearings unticked. In tests, 30% ticked 29 of 32 of them and only 3 of 19 real words. It remembers where you leave it.

**1.10.0**
- **Choose which microphone to use.** Setup → Microphone → **Input**: *System* follows whatever macOS uses, or pick a mic by name, such as your MacBook's.
- **Each track can use its own mic.** Open a track's Microphone block and pick one, for example your headset for a track where you want the clearer audio, and the laptop mic for quick dictation. Every mic your tracks use is kept ready, so takes start the moment you press. Bluetooth headsets are the exception: keeping one open switches it to low-quality call audio, so tracks on a headset start a moment after you press.
- If a mic you picked isn't plugged in, its tracks record from the system input until it's back, and Setup says so. `vp inputs` lists your mics for agents, and config.toml takes `input = "…"` under `[settings]` or in a track's microphone block.
- Training a word now records from the same mic you dictate with.

**1.9.0**
- **History keeps everything, for good.** Every dictation, answer and read-aloud is kept, not just the last 1,000, in a small database on your Mac. Saving a run no longer rewrites the whole history file, and the app holds only your newest runs in memory: the History window loads older ones as you scroll and searches all of them. A search across 50,000 runs takes a few hundredths of a second.
- **Your agents can read all of it.** `vp history` reaches back to your first run, whether the app is open or not: `--search`, `--track`, `--since 3d`, `--all`, and `vp history export` gives whole runs (text, what was heard, every step, cost) as JSON lines.
- Your existing history moves over by itself on first launch, and the old `history.json` stays where it was as a backup.

**1.8.5**
- **The version is in the menu bar panel too**, on its last line: up to date with **Check now**, or the new version with **Install…**.

**1.8.4**
- **See which version you're running at a glance.** The main window has a bar along the bottom with the version and whether it's up to date. **Check now** looks for a new version straight away; when there is one, it says so and **Install…** installs it (a few seconds, then the app relaunches).

**1.8.3**
- **Hotkeys start recording instantly, and your first word is no longer cut off.** Before, the microphone switched on only when you pressed, which takes up to half a second on some mics (about 0.45 s on a Studio Display), and anything you said in that gap was lost. Voice Pipes now keeps the microphone ready, so a take starts the moment you press and includes the half second before it. macOS shows its orange mic dot while the mic is open. The audio stays in memory until you press, and is never saved.
- **Choose how ready it stays** in Setup → Microphone: *Always* (the default), *After use* (open for 5 minutes after each take), or *Off* (the old behaviour). Or set `microphone` under `[settings]` in config.toml. Bluetooth headsets are never kept open, because that would switch them into low-quality call audio.

**1.8.2**
- **Every cloud voice now plays, whatever audio it sends back.** Some voices, like Google's Gemini TTS (one voice that speaks many languages), only send raw audio, and Voice Pipes stopped with an error instead of speaking. It now plays raw audio as well as MP3, WAV, AAC and the rest. A voice that can't send MP3 is asked once for raw audio, and the app remembers that for next time.

**1.8.1**
- **New defaults: hands on the keyboard, ears on what matters.** While something is read aloud, the HUD now takes the keys straight away (Esc stops, Space pauses, j/k and h/l steer; the app you're in stays in front), and agents read aloud anything that needs your attention: questions they're waiting on, finished tasks, problems, and long replies. If you'd kept the old defaults, you now have these; anything you'd changed yourself stays as it was.
- **Change it by asking.** Tell your agent "don't take my keys", "only read me long stuff" or "stop reading to me" and it updates the setting for you, or do it yourself: `vp reading keys hover|click|never|always`, `vp agents read-aloud off|long|attention|all`, and `vp reading key faster period` for your own keys. Setup → Reading has the same.
- Model pickers: free tiers no longer say "free" twice in their name.

**1.8.0**
- **Model pickers now show what a paragraph costs, how fast each model is on your Mac, and a quality rating from Artificial Analysis.** Sort by best value, quality, speed or cost; each picker remembers your choice. On-device models stay on top in every sort: they're free, private and work offline. Costs are only shown where the billing unit is known (otherwise "—"); speeds come from your own runs (on-device models show our benchmark until then); quality comes from Artificial Analysis's public leaderboards as of October 2026, and models they don't cover say "not rated". Click a model for what it's good at, then **Use** it; ↑↓, →, Return and Esc work too.
- The sidebar is a little wider, so track names read in full (hover for the whole name), and ↑↓ move through it again.
- **Agents read to me unasked** in Setup → Command line and agents: Off, Long replies, When they need me, or Everything, the same setting as `vp agents read-aloud`.
- The read-along card fades its text at the edges instead of cutting a line in half.

**1.7.4**
- **Ask an agent to build or change a pipeline in plain words.** "Make me a track that cleans up my dictation and posts it to my notes", "read hard text with a cloud voice": the agent skill now walks Claude Code, Codex and others through it: they edit config.toml (which holds everything the app does, one to one), check it, open the track so you can watch it change, try it, and tell you what they built. The skill carries the full block and settings reference, generated from the same source as config.toml's, so it always matches.
- **Agents read aloud what you want them to.** Tell an agent "read me anything that needs my attention" and it's saved for every agent and every session: `off` (only when asked), `long` (summaries, reports, explanations), `attention` (that, plus questions, finished tasks and problems) or `all`. Set it with `vp agents read-aloud attention`, or `read_aloud` in config.toml under [settings.agents].
- Setup → Reading, tidied: each key is one chip with its ×, "Anywhere while reading" lists only the shortcuts you've set plus **+ Add shortcut**, and **Reset to defaults** is clearly off when there's nothing to reset.

**1.7.3**
- **Steer a reading from the keyboard.** While something is read aloud: Esc stops, Space pauses, j/k (or ↓/↑) move a sentence, h/l (or −/=) change the speed, g/G jump to the start or end. Point at the HUD or click it and its keys work; move away or click elsewhere and your typing goes straight back to the app you were in. Voice Pipes never comes to the front. A small "KEYS ON" in the HUD shows when it's listening, with your keys.
- **Make it yours, in Setup → Reading.** Choose when the HUD takes the keyboard: **Always** (the moment something starts reading, great for agent read-backs), **Point or click**, **Click**, or **Never**; whether clicking away keeps reading or stops; and every key, so faster and slower can be whatever you like. Add shortcuts that work in any app but only while something is reading (say ⌃⌥→ for faster); none are set until you choose. It's all in config.toml too, under [settings.reading].
- Agents can steer too: `vp next`, `vp prev`, alongside `vp speed`.

**1.7.2**
- **History now shows every step of a run**: what each one took, cost and gave, including which branch Jev picked and what happened when a step failed. Open a run with the ▸ beside it (or → on the keyboard): every step in order with its time and output, the path Jev took through a Branch or Route and the ones it didn't take, and, if an LLM failed and passed its text on, what the next step got instead. **Copy log** copies it as plain text.
- **What it cost.** Each step shows its tokens and cost (exact, as OpenRouter reports them; cloud speech is estimated from its price, marked ≈), on-device steps say "on this Mac", and each run shows its total. The top of History adds up today and the last 7 days. From a terminal: `vp history show <n>` for a run's log, `vp history usage` for totals.
- History shows each run as its own card, and fits a narrow window: search on its own line, track filters that wrap. Runs from before this version have no log.
- `vp --version` now shows the real version (it said "dev" when run from your PATH).

**1.7.1**
- **A new Add step picker.** "+ Add step" now opens a proper picker in the Voice Pipes look instead of a plain menu: every block with its icon and a one-line description, what fits after the previous step first, and the rest in a dimmed "Doesn't fit" section that says why ("needs audio", "starts a pipeline"). It shows which blocks need a Jev or OpenRouter key you haven't added yet. Type to filter (it searches descriptions too: "clipboard" finds Copy), ↑↓ to move, Return to add, Esc to close. Inside a branch it says which branch you're adding to.

**1.7.0**
- **Branches: one track, several paths.** The new **Branch · Jev** block asks Jev a question about the text, like "how hard is this to read aloud?" or "what is this about?", and runs the matching branch's own steps (any blocks, even another branch) before the track carries on. You decide what each branch does, right in the editor; Jev picks in about a third of a second.
- **Read aloud handles tricky text.** It now starts with a branch: plain prose is read as it is; text with numbers, prices or dates is first spelled out by a fast model (about 0.6 s), so "$4.2M" is read as "four point two million dollars"; code, file paths, URLs and tables are rewritten into sentences you can follow by ear. Want a different voice for the hard stuff? Add a Speak block to that branch. (New installs get this; to switch your existing Read aloud, add a Branch block, or ask your agent to.)
- **Download progress you can trust.** The model downloads in setup and in Setup → On this Mac now show a steady bar with "212 / 483 MB · 11 MB/s", then "preparing for this Mac…" while the model compiles. No more flickering, and the sizes shown are the real ones.

**1.6.5**
- **Click a sentence to jump there.** In the HUD's follow-along card, click any sentence and reading carries on from it, with any voice. Handy when an agent reads you a long summary: skip ahead to the part you care about, or go back over something you missed.
- **A running word cursor.** A thin underline moves along under the word being spoken, and the part of the sentence already read is a touch brighter. It's exact with macOS voices and closely estimated with the others.
- **Agents know they can read to you.** Ask Claude Code or another agent to read you its summary: the skill now tells it to write for listening, open the follow-along card and read it with Voice Pipes, then wait while you listen and steer.

**1.6.4**
- **Follow along with anything read aloud.** The HUD has a new button while it's reading: it opens a card above it with the whole text, one sentence per line, the one being read lit up and the card scrolling with the voice. Hover over it to look ahead; it picks up the voice again when you move away. Handy for long answers you didn't select yourself.
- **Speed it up or slow it down as it reads.** **−** and **+** on the card change the speed on the spot, from 0.6× to 2×, with every kind of voice. The card stays open for the next reading until you close it.
- `vp speed 1.4` changes the speed from a terminal; `vp open reading` / `vp close reading` show or hide the text.
- `vp ui` no longer reports a focused field after you've left the page it was on.

**1.6.3**
- **The command line keeps up by itself.** `vp` always runs the app's own version, so updating from the menu updates it too. Now the rest follows as well: the agent skill is refreshed at every launch, an agent you install later (say Codex) gets it automatically, and the Claude Code session hook follows the app. If you move Voice Pipes to another folder, `vp` is repointed at it; if that needs your password, Setup → Checks shows "vp points at a moved app" with a **Fix…** button.

**1.6.2**
- **Install everything from a terminal.** One line installs the app, the `vp` command and the agent skill, and starts Voice Pipes: `curl -fsSL https://github.com/brancusi/voice-tools-releases/releases/latest/download/install.sh | bash`. It asks nothing, so an agent can run it too, and it refuses any download that isn't signed by Voice Pipes' developer and notarized by Apple. Run it again to repair or reinstall; `--uninstall` removes the app, its `vp` links and the skill, and keeps your config, history and keys.

**1.6.1**
- **Agents can show you, not just tell you.** `vp open` now reaches anything in the app: a track with one block's settings open (`vp open track clean-dictation --step 4`), a route card, the cursor in a field (`--field prompt`), History filtered to a track or a search, a word in Vocabulary, a section of Setup, a step of the setup window, or the menu bar panel (`vp open menu`). What it points at flashes, and it answers with what's on screen. `vp ui` prints that on its own; `vp close` closes windows, the panel or a sheet. No screen recording or Accessibility access involved. `--background` shows a window without taking your keyboard.
- **Watch a track being built.** When an agent (or you, in an editor) changes config.toml, the open track flashes what changed and opens a single new or changed block. The editor also stays where it was: a block you had open no longer closes on every save.

**1.6.0**
- **Your setup is now a file.** Tracks, hotkeys and settings live in `~/.config/voice-pipes/config.toml`, and the vocabulary in `vocabulary.toml` beside it: readable, commented TOML with a full block reference at the end and a schema your editor can check. Save and it applies within a second. If an edit doesn't check out, the last good version keeps running and Setup → Checks says what's wrong, on which line, with a "did you mean". Every change keeps a backup, including edits from outside the app, and a config.toml symlinked from your dotfiles stays linked. Your current tracks and words move over by themselves.
- **`vp`, the command line.** Setup → **Install command-line tool** (also a new step in the setup window) puts `vp` on your PATH. Run a track with text (`vp run clean-dictation --text "…"`, or pipe text in), speak (`vp say`), ask a question out loud and get the spoken answer back (`vp ask`), listen, transcribe a file on this Mac, browse history, edit vocabulary, check the config, and watch runs as they happen. It's built for agents: compact output, next-step hints, and no prompts.
- **Sign in to OpenRouter from the command line.** `vp auth login openrouter` opens the browser and saves the key to your Keychain; `vp auth set typesafe` takes a Jev key. Keys are never printed.
- **Secrets for your own endpoints.** `vp secret set notes`, then `${secret:notes}` in an HTTP block's URL, headers or body. The value stays in the Keychain, not in the file.
- **Agents know Voice Pipes.** Installing the command-line tool also installs a skill for Claude Code, Codex and other agents, so they can tell you things out loud, ask you questions by voice, run your tracks and safely edit your config.

**1.5.1**
- **Welcome to Voice Pipes, redrawn.** The first-run window has a step bar, plain titles, and live status: Continue waits until both permissions are on (or Skip), the models step shows Parakeet's download in MB and offers the optional Supertonic voices, the keys step links to openrouter.ai and lets you **Skip, stay local**, and Try it shows your first run's timings before the Wrangler tips his hat.
- **Empty pages with somewhere to go.** An empty Vocabulary offers **Train a word…** (type the spelling, then say it a few times); with no tracks left, **Restore the starter tracks** brings back Fast dictation, Clean dictation and Read aloud, leaving off any hotkey another track already uses.
- The setup window now opens centred, and a failed model download no longer leaves a stuck percentage.

**1.5.0**
- **A guided first launch.** New installs open **Set up Voice Pipes**: it explains and asks for Microphone and Accessibility one at a time, shows each one's status live, and opens a small helper beside System Settings. If Voice Pipes isn't in the Accessibility list, drag the helper's icon into it. The on-device models start downloading in the background straight away, with progress, then you can add API keys and try a hotkey. **Setup → Run setup again…** reopens it.
- **Install from a DMG.** Download Voice-Pipes.dmg, open it, and drag Voice Pipes onto Applications.
- **Hotkeys you can read.** Keycaps in the menu bar panel, the sidebar and the editor are bigger and bolder, and the panel's header shows the Voice Pipes mark in one colour.
- **The Wrangler on every empty page.** No words in Vocabulary, or no tracks left: he's there with what to do next and a button that does it.
- **Narrow windows, take two.** Every page now fits the narrowest tile: the editor's trigger and title rows and Setup's Appearance card rearrange instead of holding the window wide, and names and status codes never break mid-word.

**1.4.0**
- **Every screen in the Sundown look.** The editor, History, Vocabulary, Setup, word training and the menu bar panel now match the new design in both Daylight and Sundown: cards, log-style status codes, lavender selections, rose focus rings.
- **A cleaner track editor.** The title row has the track's colour, its name, Enabled and **▶ Run now**. Each step is its own row, outlined when open. Route · Jev shows each route as a card with its model and price (e.g. `$1/$5`) and what Jev chooses it by; click a route to edit it. Deleting a track now asks first.
- **History you can browse.** Runs are grouped by day, chips filter by track, and each run's steps are listed in order with their times, coloured by kind. A run that failed is highlighted with what went wrong.
- **The Wrangler moves in.** An empty History shows him busking ("quiet on the range"), training a word ends with his wink ("roped and branded"), and there's a new **About Voice Pipes** window with a pixel sundown. Open it from the ⓘ in the panel's footer.
- **Live words in the HUD.** With a streaming or chunked Parakeet mode, the HUD shows your words as they land, with a cursor.
- Your tracks' original colours switch to the matching Sundown colours, which also adjust for Daylight. Colours you picked yourself stay as they were.

**1.3.0**
- **Meet the Wrangler, in your menu bar.** The Voice Pipes cowboy now sits up there in his hat. While you're recording, he raises an arm and swings a lasso over his head, so you can tell at a glance that the mic is open.
- **Light, dark or Auto.** Setup → Appearance: **Auto** follows your Mac, **Daylight** is always light, **Sundown** is always dark. Applies to the whole app, menu bar panel included; the HUD stays dark either way.

**1.2.0**
- **Sundown.** Voice Pipes now wears its own colours: desert-earth backgrounds with sunset accents (dusk blue, cloud lavender, sunset rose, marigold, sage), or warm bone paper and ink in light mode. Colours still mean the same things: transcription blue, transforms lavender, outputs green, recording red.
- **A new icon.** Four organ pipes, slits and all, standing against a pixel sundown. Drawn pixel by pixel, so it stays sharp at every size. (Finder and the Dock can take a moment, or a restart, to pick it up.)
- **A new menu bar icon.** Three little pipes behind a `›` prompt. They jump while you're recording, and a dot appears when an update is waiting.

**1.1.3**
- **The window fits any tile.** The Voice Pipes window used to refuse to get narrower than about 900 points, so in yabai, Stage Manager or split screen it pushed past its space into the next window. It now shrinks to whatever space it's given and its pages squeeze to fit. In a very narrow space, a page scrolls left and right rather than spilling over. You can also hide the sidebar for more room.

**1.1.2**
- **A cleaner Setup page.** It now matches the rest of the app: cards of status rows (OK, INFO, WARN, FAIL) for Checks, Connections, On this Mac and Updates.
- **Simpler API keys.** A saved key now shows as its first characters, dots and its last four, e.g. `sk-or-v1-••••3f9a`. To change it, click the field and paste the new one: it's saved straight away, with no Save button, and the OpenRouter key is checked on the spot. **Remove key** deletes one. Keys are still kept in your Mac's Keychain.

**1.1.1**
- **The window works when it's narrow.** In split screen or a small tiled window, pages like Vocabulary were cut off on both sides. They now shrink to fit, and when there really isn't room they scroll left and right instead of hiding their edges.

**1.1.0**
- **A new look.** Voice Pipes now wears its own skin: the Dracula colour scheme (or its light twin, Alucard, when your Mac is in light mode) and one monospace typeface everywhere, like the HUD always had. It still works like a normal Mac app.
- **Colour means something.** Each kind of step has its colour: transcription cyan, transforms (LLM, Route · Jev, Fix words) purple, outputs green. Statuses read like a log: OK, INFO, WARN, FAIL, always with the word, never colour alone.
- The menu bar panel shows which track is playing, a NEW card when an update is ready, and the Jev route under Now playing. History rows confirm with a ✓ when copied.
- In the editor, step rows carry their category colour, the drag handle is ⋮⋮, the hotkey recorder turns pink while it listens, and the footer confirms the steps connect.

**1.0.0**
- **Voice Tools is now Voice Pipes.** Pipelines, and pipes you play from the keyboard, like an organ. The menu bar panel, the window, notifications and the app itself carry the new name.
- After this update the app renames itself in your Applications folder from "Voice Tools" to "Voice Pipes" and reopens once. Your tracks, history, vocabulary, keys and permissions all carry over; nothing to set up again.

**0.9.5**
- **History: never lose a dictation.** Everything your tracks produce is now kept, even after you quit, so if you clicked away and the paste went nowhere, it's still there. The menu bar panel shows the last three with a copy button each; **All →** opens **History** (it was called Activity) in the main window, where you can search everything you've said and copy any of it back.
- A run that fails partway (say, the paste had nowhere to go) still saves its text, marked with what went wrong.
- For Quick answer and Clean dictation, History shows what you said above the answer or the cleaned-up text.
- The last 1,000 runs are kept on your Mac. **Clear history…** in the History toolbar removes them.

**0.9.4**
- **A tidier menu bar panel.** Each track is now one line: its color, name and hotkey. Hover a track to see its steps; the full pipeline is in the Voice Tools window.
- **No more scrolling.** The panel grows to fit everything (tracks, what's playing, recent runs) instead of cutting off at a fixed height.

**0.9.3**
- **See which model is answering.** A line under the HUD names the model, and for Route · Jev the route Jev picked, how long it took and how sure it was, e.g. "quick → claude-haiku-4.5 · Jev 262 ms 100%".
- **Pause and stop from the HUD.** While an answer is being read aloud, the HUD has pause/play and stop buttons. Clicking them doesn't take focus from the app you're working in. Pressing the track's hotkey again still pauses and resumes too.

**0.9.2**
- **No more Keychain password after updates.** Voice Tools is now signed with an Apple Developer ID and notarized by Apple. Until now, every update made macOS ask for your login password before the app could read your OpenRouter and Jev keys. From the next update on, it won't.
- **One-time setup for this update:** macOS sees a newly signed app, so:
  - When asked for your Keychain password, enter it and choose **Always Allow** (once for each key).
  - Allow **Microphone** again, and turn **Accessibility** back on. The panel's **Checks** list has a **Fix…** button for each.
- New installs open with a double-click; no more right-click → Open.

**0.9.1**
- **Reorder steps by dragging.** Each step in a track now has a handle (☰) on its left. Drag it up or down and the other steps move aside as you go; let go and the pipeline runs in the new order. If a step's input no longer matches the one before it, the editor says so under the list.

**0.9.0**
- **Route · Jev: let Jev pick the model.** A new block under Transform (+ Add step → **Route · Jev**). Jev reads what you said and sends it down one of your routes, each with its own model and instructions. It starts with three: **quick** (Claude Haiku 4.5, a sentence or two), **web** (Perplexity Sonar, for news, weather, prices) and **deep** (Claude Sonnet 5.5, for advice, comparisons and explanations). Rename them, describe when each should be used, change their models, or add more.
- Choosing takes Jev about a quarter of a second. In 15 test questions it picked the route we would have every time.
- The HUD and Activity show what was picked and how long Jev took, e.g. "Jev 260 ms → web 100% · sonar", so you can see whether it's choosing well.
- To try it on **Quick answer**: add Route · Jev, drag it by its handle to just above the Speak step, and delete the old LLM step. Needs your TypeSafe (Jev) key in Setup; without it the first route answers.

**0.8.0**
- **Faster takes when training a word.** Click **Start takes** and say it; **Next take** (or Space) ends that take and starts the next one straight away; **Finish** (or Return) ends the last. No more stop/start for every take. A live level meter shows it's hearing you, and silent takes are caught instead of quietly kept.
- **Jev judges the results.** Add your TypeSafe (Jev) key in Setup → TypeSafe (Jev). After training, every way the word came out is sent to Jev, which scores how safe it is to replace everywhere — garbled versions of your word score high; real words, other names and coding or specialist terms score low. Each result shows its Jev score; those at 60% or more are pre-ticked. Without a key, the old dictionary check is used.

**0.7.0**
- **Train a word** (Vocabulary → **Train…** on any row). Record yourself saying it a few times; Voice Tools replays each take about 30 ways (faster, slower, quieter, with background noise) through Parakeet, and can also have the 36 on-device voices say it. You get every distinct way it came out, how often, and how often it was already right. Tick the ones to keep and **Add to Heard as**.
- Results that came up at least twice are pre-ticked; one-offs are listed but left unticked. Anything made only of ordinary words (like "aaron's attacking") is flagged, since adding it would also change those words when you mean them.
- Five takes take about 5 seconds; with the on-device voices, about 30 seconds the first time (loading the voices).

**0.6.1**
- **The Voice Tools window stays reachable.** While it's open, Voice Tools shows in the Dock and in ⌘Tab, so you can switch away and back. Close the window and it's back to menu-bar-only.
- Fixed the Vocabulary page: each word showed "Claude Code" as a label beside it and listed its Heard-as words twice. It's now a plain table: Write, Heard as, Always exact.
- Typing a comma in Heard as no longer gets tidied away while you type.

**0.6.0**
- **Vocabulary and Fix words.** A shared list of words transcription keeps getting wrong (Open Voice Tools… → **Vocabulary**): for each, the spelling you want and what comes out instead, e.g. **Claude Code** ← "cloud code, clawed code". The new **Fix words** block replaces them instantly (no model, nothing leaves your Mac): whole words only, any capitalization, punctuation kept.
- Capitalization: spellings with capitals ("OpenRouter", "macOS") are always written exactly; all-lowercase ones get a capital at the start of a sentence, unless you tick **Always exact** (for things like `kubectl`).
- A **Try it** box on the Vocabulary page shows the result as you type.
- Fix words is added once, right after transcription, to your dictation tracks. It starts with Claude Code, OpenRouter and FluidAudio; edit or remove them.
- LLM steps (like the Haiku cleanup) get your vocabulary as a glossary, so they keep your spellings too.

**0.5.1**
- **Transcribe and Speak are each one building block.** Add the block, then choose its model from a single list. **On this Mac** comes first (Parakeet v3 for Transcribe; Pocket TTS, Supertonic-3 or macOS voices for Speak), then every OpenRouter model for that job. The voice list below the model always matches what you picked, and speed carries over when you switch.
- **Pocket TTS is the default for Read aloud.** Your existing Read aloud track switches to it once (Alba voice, your speed kept). Pick any other model in the Speak block whenever you like.
- The Add step menu is shorter: one Transcribe, one Speak, instead of an entry per engine.

**0.5.0**
- **Voices that run on this Mac.** The Speak step has two new engines next to macOS and OpenRouter:
  - **Pocket TTS** streams speech as it's generated, so reading starts almost instantly (about 20 ms after the model is loaded). 26 voices. About 770 MB, downloaded once. It's Kyutai's research model, so check its license before any commercial use.
  - **Supertonic-3** is very fast (about 80× faster than real time) and small (about 100 MB). 10 voices (Female 1–5, Male 1–5).
- Each voice has a ▶ preview. Pause/resume (⌥R), speed and Clear work the same as other engines.
- Tracks that use an on-device voice load it when the app starts, so the first read doesn't wait. Setup shows each engine's status and has **Load now**.
- To try it: Open Voice Tools… → Read aloud → expand Speak → **Pocket TTS** or **Supertonic**.

**0.4.1**
- **A much smaller HUD**: a slim, translucent monospace tag at the bottom of the screen instead of the big card. `■ REC 00:04` while recording, `PROC 312ms` while processing, then a green `OK 186ms` that fades out in well under a second. Read aloud shows `READ 42%` / `PAUSED`. It ignores the mouse, so it never blocks a click.
- The HUD no longer shows the transcript; it's in Activity (Open Voice Tools…) if you want it.
- The time shown is the real work after you let go: restoring your clipboard after a paste now happens in the background instead of counting toward it.

**0.4.0**
- **Read aloud with OpenRouter voices.** The Speak step now has an engine switch: **macOS voice** or **OpenRouter**. With OpenRouter, pick a speech model (MAI-Voice, Gemini, MiniMax, Deepgram Aura, Kokoro and more) and one of its voices; every voice has a ▶ preview. Long text is read in passages: the first starts within a second or two and the next downloads while you listen. Pause, resume, speed and replay-this-passage all work.
- **Model pickers** for every OpenRouter step: search the live list of transcription, language and speech models, with prices. Or type any model id.
- **A full Voice Tools window** (menu bar → **Open Voice Tools…**): **Tracks** to build and edit, **Activity** with every run's full text and how long each step took, and **Setup** with checks, your OpenRouter key, the model list and updates.
- The menu bar panel is now a quick launcher: tracks, what's playing, the last few runs, and a single line when something needs fixing.
- To switch an existing Read aloud track: Open Voice Tools… → Read aloud → expand the Speak step → **OpenRouter**.

**0.3.1**
- **This update shouldn't ask for any permission.** From 0.3.0 on, macOS recognises new versions as the same app, so Microphone and Accessibility stay allowed.
- **Fix…** buttons in Checks: if Accessibility or the Microphone is ever missing, one click clears the old entry macOS kept (the kind that shows as switched on but doesn't work), asks again, and opens the right Settings page. No more removing and re-adding the app by hand. The panel updates by itself once it's allowed.

**0.3.0**
- **Permissions now stay granted across updates.** Releases are signed with a fixed certificate, so macOS recognises each new version as the same app. Updating to 0.3.0 asks one last time: turn Voice Tools on again in Privacy & Security → Accessibility (remove it with − and add it back if the switch already looks on).
- Fixed: **Paste at cursor** could do nothing when the trigger's ⌥/⇧ keys were still held (⌥ Space sent ⌥⌘V instead of ⌘V). It now waits for you to let go of the modifiers. The same fix applies to reading the selection for Read aloud.
- Paste and copy work on any keyboard layout (Dvorak, AZERTY…), not just QWERTY.
- If macOS hasn't allowed Accessibility, the HUD now says so and leaves the text on the clipboard for ⌘V, instead of failing silently.

**0.2.0**
- **Parakeet mode** (Edit tracks → the Parakeet step): **On release** (the default, and the most accurate: the whole recording is transcribed when you stop, about 0.2 s for 20 s of speech), **Chunk at pauses** (each phrase is transcribed when you pause), or **Streaming** (overlapping windows with live text in the HUD while you talk).
- Fixed: chunked dictation could cut phrases mid-word or lose quiet speech, because the pause detector slowly started treating speech as silence. It now follows the room's background level over the last few seconds and never drops speech.
- Chunks are at least 3 s long, so Parakeet has enough context; the default pause before a cut is 500 ms.
- If live transcription fails or comes back empty, the whole recording is transcribed instead.
- Existing tracks switch to **On release**; pick another mode per track if you want it.
- Tracks that can't be read are set aside as `tracks.unreadable-<time>.json` instead of being replaced.

**0.1.0**
- **Tracks**: each one is a pipeline of steps you build in **Edit tracks…**. Audio or text goes in (microphone, selected text, current page, clipboard, previous clipboard), passes through steps (Parakeet v3 on this Mac, OpenRouter transcription, an LLM, an HTTP request, a template) and comes out pasted, copied, spoken, or posted somewhere.
- **Triggers**: any number of hotkeys per track, each **Toggle** (press to start, press to stop) or **Press & hold**. Esc cancels a recording.
- **Fast dictation** (⌥ Space, hold): Parakeet v3 on this Mac. Speech is transcribed at each pause while you talk, so the text appears almost as soon as you let go.
- **Clean dictation** (⌥ ⇧ Space): MAI-Transcribe-2, then Claude Haiku tidies the text, both through OpenRouter. Add your key in Edit tracks → Connections.
- **Read aloud** (⌥ R): reads the selection, or the page, or the clipboard. Press again to pause and again to resume from the same word.
- **Checks**: microphone and Accessibility permissions, the Parakeet model, your OpenRouter key, and shortcut clashes, with a button to fix each.
- **Updates itself**: checks every 5 minutes and when the panel opens; the menu bar icon becomes a download arrow and the panel offers **Install…**.
