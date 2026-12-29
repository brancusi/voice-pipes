import AppKit
import CryptoKit
import SwiftUI
import Foundation

extension VPCommands {
    /// `vp install`: links vp and voicepipes onto the PATH, without a password (/usr/local/bin when it's writable,
    /// otherwise ~/.local/bin).
    static func install(_ parsed: Parsed, _ out: Output) throws {
        let dir = parsed["dir"].map { URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath) } ?? CLIInstaller.defaultDirectory
        let linked = try CLIInstaller.link(into: dir)
        let onPath = CLIInstaller.isOnPath(dir)
        out.emit(.object([
            ("linked", .list(linked.map { .string(ConfigPaths.tilde($0)) })),
            ("target", .string(ConfigPaths.tilde(CLIInstaller.executable))),
            ("on_path", .bool(onPath)),
        ]), help: onPath ? ["vp setup", "vp agents status"]
                         : ["Run \(ConfigPaths.tilde(linked[0])) setup directly. No shell profile change is required."])
    }

    static func agents(_ parsed: Parsed, _ out: Output) throws {
        switch parsed.positionals.first {
        case nil, "status":
            out.emit(.object([("skill", .table(["agent", "installed", "ownership", "path"], AgentsInstaller.targets.map {
                [.string($0.name), .bool(AgentsInstaller.isInstalled($0)), .string(AgentsInstaller.ownership($0).rawValue),
                 .string(ConfigPaths.tilde($0.skillFile))]
            })), ("automatic_updates", .bool(!AgentsInstaller.optedOut)),
                ("claude_session_hook", .bool(AgentsInstaller.hookInstalled))]), help: ["vp agents print   (view the bundled skill)"])
        case "print":
            if out.json { out.emit(.object([("skill", .string(AgentsInstaller.skill))])) }
            else { print(AgentsInstaller.skill, terminator: "") }
        case "install":
            let installed = try AgentsInstaller.installSkill()
            try AgentsInstaller.setOptOut(false)
            if parsed.has("hook") { try AgentsInstaller.installHook() }
            let preserved = AgentsInstaller.targets.filter { [.linked, .custom].contains(AgentsInstaller.ownership($0)) }
            out.emit(.object([("skill", .list(installed.map { .string(ConfigPaths.tilde($0)) })),
                              ("preserved", .list(preserved.map { .string(ConfigPaths.tilde($0.skillFile)) })),
                              ("claude_session_hook", .bool(AgentsInstaller.hookInstalled))]), help: ["vp agents status"])
        case "uninstall":
            try AgentsInstaller.setOptOut(true)
            let removed = try AgentsInstaller.uninstall()
            out.emit(.object([("removed", .list(removed.skills.map { .string(ConfigPaths.tilde($0)) })),
                              ("claude_session_hook_removed", .bool(removed.hook))]))
        case "context":
            // For the session hook: compact, never starts the app.
            let (config, issues) = loadConfig()
            let running = (try? AppClient.request("ping", launch: false)) != nil
            let agents = config?.agents ?? AgentSettings()
            print("Voice Pipes (`vp`, \(binPath)): \(running ? "app running" : "app not running, starts on demand") · config \(issueSummary(issues)) · tracks: "
                  + (config?.tracks.map { $0.slug ?? $0.name }.joined(separator: ", ") ?? "none")
                  + ". Read aloud without being asked: \(agents.readAloud.rawValue) (\(agents.readAloud.meaning); long = over \(agents.longText) characters)."
                  + " Speak with `vp say \"…\"` (long text: `vp open reading` first), ask aloud with `vp ask \"…\"`, run a track with `vp run <id> --text \"…\"`; the voice-pipes skill has the rest.")
        case "read-aloud":
            // What agents read aloud unasked: [settings.agents] in config.toml (the app picks it up within a second).
            let (loaded, issues) = loadConfig()
            guard var config = loaded else {
                throw AppClient.Failure(code: "config_invalid", message: "config.toml doesn't check out: \(issues.first?.description ?? "")", hint: "vp config check")
            }
            if let mode = parsed.positionals.dropFirst().first {
                guard let value = AgentSettings.ReadAloud(rawValue: mode) else {
                    throw UsageError("bad_value", "read-aloud is off, long, attention or all.\(TableReader.suggestion(mode, AgentSettings.ReadAloud.allCases.map(\.rawValue)))")
                }
                config.agents.readAloud = value
            }
            if let chars = try parsed.int("long-text") { config.agents.longText = max(50, chars) }
            if config.agents != (loaded?.agents ?? config.agents) || parsed.positionals.count > 1 || parsed["long-text"] != nil { try writeConfig(config) }
            out.emit(.object([("read_aloud", .string(config.agents.readAloud.rawValue)), ("means", .string(config.agents.readAloud.meaning)),
                              ("long_text", .int(config.agents.longText))]),
                     help: ["vp agents read-aloud off|long|attention|all [--long-text <chars>]"])
        default:
            throw UsageError("unknown_subcommand", "vp agents takes status, install, print, uninstall, context or read-aloud.", hint: "vp agents --help")
        }
    }
}

enum CLIInstaller {
    /// The app binary `vp` points at.
    static var executable: URL {
        (Bundle.main.executableURL ?? URL(fileURLWithPath: CommandLine.arguments[0])).resolvingSymlinksInPath()
    }

    static var userBin: URL { FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".local/bin") }
    static var customBinFile: URL { ConfigPaths.directory.appendingPathComponent(".cli-directory") }
    static var standardBins: [URL] {
        [userBin, URL(fileURLWithPath: "/usr/local/bin"), URL(fileURLWithPath: "/opt/homebrew/bin")]
    }
    static var bins: [URL] {
        guard let path = try? String(contentsOf: customBinFile, encoding: .utf8), path.hasPrefix("/") else { return standardBins }
        return [URL(fileURLWithPath: path)] + standardBins
    }

    static var defaultDirectory: URL {
        if let existing = installedLink { return existing.deletingLastPathComponent() }
        let local = URL(fileURLWithPath: "/usr/local/bin")
        if FileManager.default.isWritableFile(atPath: local.path), canLink(into: local) { return local }
        return userBin
    }

    /// Check both names before touching either. Even a dangling link may belong to someone else.
    static func canLink(into dir: URL) -> Bool {
        let fm = FileManager.default
        return CLI.names.allSatisfy { name in
            let link = dir.appendingPathComponent(name)
            if let target = try? fm.destinationOfSymbolicLink(atPath: link.path) {
                return pointsHere(link) || (!fm.fileExists(atPath: link.path) && wasOurs(target))
            }
            return !fm.fileExists(atPath: link.path)
        }
    }

    static func wasOurs(_ target: String) -> Bool {
        ["Voice Pipes", "Voice Tools"].contains { target.hasSuffix("/\($0).app/Contents/MacOS/VoiceTools") }
    }

    static func link(into dir: URL) throws -> [URL] {
        let fm = FileManager.default
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        guard canLink(into: dir) else {
            throw AppClient.Failure(code: "exists", message: "\(dir.path) has a different vp or voicepipes. Left both names alone.",
                                    hint: "vp install --dir <another dir>")
        }
        let links = CLI.names.map { dir.appendingPathComponent($0) }
        for link in links where !pointsHere(link) {
            if let target = try? fm.destinationOfSymbolicLink(atPath: link.path), wasOurs(target) {
                try fm.removeItem(at: link)
            }
            try fm.createSymbolicLink(at: link, withDestinationURL: executable)
        }
        // Remember a custom bin so a later Finder launch doesn't add a second pair of links.
        if !standardBins.contains(where: { $0.standardizedFileURL.path == dir.standardizedFileURL.path }) {
            try fm.createDirectory(at: ConfigPaths.directory, withIntermediateDirectories: true)
            try dir.standardizedFileURL.path.write(to: customBinFile, atomically: true, encoding: .utf8)
        }
        return links
    }

    static func isOnPath(_ dir: URL) -> Bool {
        (ProcessInfo.processInfo.environment["PATH"] ?? "").split(separator: ":").contains {
            URL(fileURLWithPath: String($0)).standardizedFileURL.path == dir.standardizedFileURL.path
        }
    }

    static func pointsHere(_ url: URL) -> Bool {
        (try? FileManager.default.destinationOfSymbolicLink(atPath: url.path)) != nil &&
            url.resolvingSymlinksInPath().path == executable.path
    }

    static var installedLink: URL? { bins.map { $0.appendingPathComponent("vp") }.first(where: pointsHere) }
}

/// The Agent Skill (and the opt-in Claude Code session hook), written into each agent's home that exists.
enum AgentsInstaller {
    struct Target {
        let name: String
        let home: URL
        var skillFile: URL { home.appendingPathComponent("skills/voice-pipes/SKILL.md") }
    }

    private static var home: URL { FileManager.default.homeDirectoryForCurrentUser }
    private static var claude: Target { Target(name: "claude-code", home: home.appendingPathComponent(".claude")) }
    // Codex discovers both paths. Installing two copies registers two skills with the same name.
    private static var codex: Target { Target(name: "codex", home: home.appendingPathComponent(".agents")) }
    private static var legacyCodex: Target { Target(name: "codex-legacy", home: home.appendingPathComponent(".codex")) }
    static var targets: [Target] {
        var result = [claude, codex]
        if ownership(legacyCodex) != .missing { result.append(legacyCodex) }
        return result
    }

    enum Ownership: String { case missing, managed, linked, custom }

    /// The last release before we started marking our files. A personal edit, extra file or
    /// externally synced skill must survive upgrades and removals, even under a recognized name.
    private static let legacyDigest = "01a7a0434303cef658f2f2f0614a572dbca9030bd355d83552c9351eadf8281c"
    private static func digest(_ text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    private static func marked(_ text: String) -> String {
        text + "\n<!-- Generated by Voice Pipes · \(digest(text)) -->\n"
    }

    static func ownership(_ target: Target) -> Ownership {
        let fm = FileManager.default
        let file = target.skillFile
        let dir = file.deletingLastPathComponent()
        for url in [target.home, dir.deletingLastPathComponent(), dir, file] {
            if (try? fm.destinationOfSymbolicLink(atPath: url.path)) != nil { return .linked }
        }
        guard fm.fileExists(atPath: file.path) else { return .missing }
        guard (try? file.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true,
              let text = try? String(contentsOf: file, encoding: .utf8) else { return .custom }
        if text == skill || digest(text) == legacyDigest { return .managed }
        if let marker = text.range(of: "\n<!-- Generated by Voice Pipes · ", options: .backwards),
           text == marked(String(text[..<marker.lowerBound])) { return .managed }
        return .custom
    }

    static func isInstalled(_ target: Target) -> Bool { FileManager.default.fileExists(atPath: target.skillFile.path) }

    /// Finder provisions only agents already present. An explicit install sets up both personal
    /// locations even on a new Mac. Never create a second copy alongside a user's legacy skill.
    @discardableResult
    static func installSkill(automatic: Bool = false) throws -> [URL] {
        let fm = FileManager.default
        var installed: [URL] = []
        var failures: [String] = []
        let legacy = ownership(legacyCodex)
        for target in [claude, codex] {
            let shared = target.name == codex.name
            let present = fm.fileExists(atPath: target.home.path)
                || (shared && fm.fileExists(atPath: legacyCodex.home.path))
            guard !automatic || present else { continue }
            let file = target.skillFile
            switch ownership(target) {
            case .custom, .linked: continue
            case .missing where shared && (legacy == .custom || legacy == .linked) && isInstalled(legacyCodex):
                continue
            case .managed, .missing: break
            }
            do {
                if (try? String(contentsOf: file, encoding: .utf8)) != skill {
                    try fm.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try skill.write(to: file, atomically: true, encoding: .utf8)
                }
                installed.append(file)
                // Retire a duplicate only after writing the shared file successfully. An edited
                // legacy file or a link in either path is never a candidate for migration.
                if shared && legacy == .managed && ownership(legacyCodex) == .managed {
                    try removeSkill(legacyCodex.skillFile)
                }
            } catch { failures.append("\(target.name): \(error.localizedDescription)") }
        }
        if !failures.isEmpty {
            throw AppClient.Failure(code: "skill_install_failed", message: failures.joined(separator: "\n"), hint: "vp agents status")
        }
        return installed
    }

    /// Remove only our file. rmdir, unlike removeItem, refuses to remove a nonempty directory.
    static func removeSkill(_ file: URL) throws {
        try FileManager.default.removeItem(at: file)
        _ = rmdir(file.deletingLastPathComponent().path)
    }

    static var optOutFile: URL { ConfigPaths.directory.appendingPathComponent(".agent-skill-off") }
    static var optedOut: Bool { FileManager.default.fileExists(atPath: optOutFile.path) }

    static func setOptOut(_ disabled: Bool) throws {
        guard disabled != optedOut else { return }
        if disabled {
            try FileManager.default.createDirectory(at: ConfigPaths.directory, withIntermediateDirectories: true)
            try "Run vp agents install to enable automatic skill updates.\n".write(to: optOutFile, atomically: true, encoding: .utf8)
        } else {
            try FileManager.default.removeItem(at: optOutFile)
        }
    }

    static func refreshIfInstalled() {
        guard !optedOut else { return }
        _ = try? installSkill(automatic: true)
        refreshHook()
    }

    /// The session hook names vp's path; after the app moved (or vp was linked since), point it at the current one.
    private static func refreshHook() {
        guard hookInstalled, var settings = try? readSettings(), var hooks = settings["hooks"] as? [String: Any],
              var start = hooks["SessionStart"] as? [[String: Any]] else { return }
        var changed = false
        for i in start.indices {
            guard var entries = start[i]["hooks"] as? [[String: Any]] else { continue }
            for j in entries.indices {
                if let command = entries[j]["command"] as? String, isOurHook(entries[j]), command != hookCommand {
                    entries[j]["command"] = hookCommand
                    changed = true
                }
            }
            start[i]["hooks"] = entries
        }
        guard changed else { return }
        hooks["SessionStart"] = start
        settings["hooks"] = hooks
        try? writeSettings(settings)
    }

    static func uninstall() throws -> (skills: [URL], hook: Bool) {
        var removed: [URL] = []
        for target in targets where ownership(target) == .managed {
            try removeSkill(target.skillFile)
            removed.append(target.skillFile)
        }
        let hook = hookInstalled
        if hook { try removeHook() }
        return (removed, hook)
    }

    // MARK: Claude Code session hook

    static var claudeSettings: URL { claude.home.appendingPathComponent("settings.json") }
    /// Quoted for the shell (the app's path has a space); the bundle executable needs `--cli` to act as `vp`.
    private static var hookCommand: String {
        let quote = { (path: String) in "'" + path.replacingOccurrences(of: "'", with: "'\\''") + "'" }
        if let link = CLIInstaller.installedLink { return "\(quote(link.path)) agents context" }
        return "\(quote(CLIInstaller.executable.path)) --cli agents context"
    }

    /// Only our generated command, never an unrelated hook that also mentions "agents context".
    private static func isOurHook(_ entry: [String: Any]) -> Bool {
        guard entry["type"] as? String == "command", let command = entry["command"] as? String else { return false }
        if command == hookCommand { return true }
        guard command.hasPrefix("'/") else { return false }
        if command.hasSuffix("/vp' agents context") {
            // "vp" alone isn't a unique program name. Recognize a previous Voice Pipes link
            // only when it still points at our binary or was left dangling by an app move.
            let path = String(command.dropFirst().dropLast("' agents context".count))
            let link = URL(fileURLWithPath: path)
            guard !path.contains("'"),
                  let target = try? FileManager.default.destinationOfSymbolicLink(atPath: path) else { return false }
            return CLIInstaller.pointsHere(link) || (!FileManager.default.fileExists(atPath: path) && CLIInstaller.wasOurs(target))
        }
        for suffix in ["/Voice Pipes.app/Contents/MacOS/VoiceTools' --cli agents context",
                       "/Voice Tools.app/Contents/MacOS/VoiceTools' --cli agents context"] where command.hasSuffix(suffix) {
            return !command.dropFirst().dropLast(suffix.count).contains("'")
        }
        return false
    }

    static var hookInstalled: Bool {
        guard let settings = try? readSettings(), let hooks = settings["hooks"] as? [String: Any],
              let start = hooks["SessionStart"] as? [[String: Any]] else { return false }
        return start.contains { ($0["hooks"] as? [[String: Any]])?.contains(where: isOurHook) == true }
    }

    /// settings.json as an object; nil when there's none yet. Anything else is left alone.
    private static func readSettings() throws -> [String: Any]? {
        guard FileManager.default.fileExists(atPath: claudeSettings.path) else { return nil }
        let data = try Data(contentsOf: claudeSettings)
        if data.allSatisfy({ $0 == 0x20 || $0 == 0x0A || $0 == 0x0D || $0 == 0x09 }) { return [:] }
        guard let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            throw AppClient.Failure(code: "claude_settings_invalid", message: "~/.claude/settings.json isn't a JSON object, so it was left alone.",
                                    hint: "fix it, then vp agents install --hook")
        }
        return object
    }

    /// Keeps a dated copy of the old file, then replaces it atomically (through a symlink, if it is one).
    private static func writeSettings(_ settings: [String: Any]) throws {
        let target = claudeSettings.resolvingSymlinksInPath()
        if let data = try? Data(contentsOf: target) {
            let stamp = ISO8601DateFormatter.backup.string(from: Date())
            let backup = target.deletingLastPathComponent().appendingPathComponent("settings.json.voice-pipes-\(stamp).bak")
            try data.write(to: backup, options: .withoutOverwriting)
        }
        try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONSerialization.data(withJSONObject: settings, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
            .write(to: target, options: .atomic)
    }

    /// Adds a SessionStart hook that prints `vp agents context`, keeping everything else in settings.json (backed up).
    static func installHook() throws {
        guard !hookInstalled else { return }
        var settings = try readSettings() ?? [:]
        guard var hooks = (settings["hooks"] ?? [String: Any]()) as? [String: Any],
              var start = (hooks["SessionStart"] ?? [[String: Any]]()) as? [[String: Any]] else {
            throw AppClient.Failure(code: "claude_settings_invalid", message: "Unrecognized hooks in ~/.claude/settings.json. Left alone.", hint: nil)
        }
        start.append(["hooks": [["type": "command", "command": hookCommand]]])
        hooks["SessionStart"] = start
        settings["hooks"] = hooks
        try writeSettings(settings)
    }

    static func removeHook() throws {
        guard var settings = try readSettings(),
              var hooks = settings["hooks"] as? [String: Any], let entries = hooks["SessionStart"] as? [[String: Any]] else { return }
        let start = entries.compactMap { entry -> [String: Any]? in
            guard var items = entry["hooks"] as? [[String: Any]], items.contains(where: isOurHook) else { return entry }
            items.removeAll(where: isOurHook)
            guard !items.isEmpty else { return nil }
            var kept = entry
            kept["hooks"] = items
            return kept
        }
        hooks["SessionStart"] = start.isEmpty ? nil : start
        settings["hooks"] = hooks.isEmpty ? nil : hooks
        try writeSettings(settings)
    }

    // MARK: The skill

    /// The skill: the guide, then the block and settings reference generated from config.toml's own, so the two
    /// never disagree.
    static let skill = marked(skillGuide + "\n## Reference: every block and setting (the same as config.toml's)\n\n```\n" + referenceText + "```\n")

    /// config.toml's reference without its comment marks and rules.
    private static var referenceText: String {
        ConfigFile.reference.split(separator: "\n", omittingEmptySubsequences: false).compactMap { line -> String? in
            let text = line.hasPrefix("# ") ? String(line.dropFirst(2)) : line == "#" ? "" : String(line)
            if text.contains("════") || text.trimmingCharacters(in: .whitespaces) == "Reference" { return nil }
            return text.hasPrefix(" ") ? String(text.dropFirst()) : text
        }.joined(separator: "\n").trimmingCharacters(in: .newlines) + "\n"
    }

    private static let skillGuide = """
        ---
        name: voice-pipes
        description: "Install, check, repair or use Voice Pipes on Apple silicon Macs. Handle voicepipes.app links, permissions, dictation, read-aloud preferences, microphone selection, voiceovers, transcription, vp commands, keyboard shortcuts, vocabulary and voice tracks in config.toml. Use for Voice Pipes setup and requests to listen, speak, read or build a voice pipeline."
        ---

        # Voice Pipes

        ## Install or repair on request

        - Work on the user's Mac (Apple silicon, macOS 14+). A remote Linux shell or a chat with no Mac access
          cannot install locally. Give the person [the Mac guide](https://voicepipes.app/docs/install) instead.
        - Check `command -v vp` first. If missing or unrelated, look for `Voice Pipes.app` in `/Applications` and
          `~/Applications`. Its `Contents/MacOS/VoiceTools` executable takes `--cli` before any subcommand.
          Use it directly, for example `"/Applications/Voice Pipes.app/Contents/MacOS/VoiceTools" --cli setup --json`.
          An off-PATH link or a conflicting command is not a reason to reinstall.
        - If the app is missing and installation was requested, follow [the installer](https://voicepipes.app/install.md).
          Install once with the defaults. Keep existing preferences, tracks, history and externally managed skills.
          Normal setup needs no sudo, shell edits, privacy resets, session hook or API keys.
          The first launch downloads about 1 GB of models. The voice can finish after dictation is ready.
        - `vp setup --json` starts the app and shows the missing step. Read `ready`, `state` and `next`. Only
          the person at the Mac grants Microphone and Accessibility. Tell them the **one** next action. If
          the app is absent from Accessibility, drag the helper icon into the list or use **+**, then turn it on.
          A denied mic needs Settings. A restricted mic needs Screen Time or the Mac administrator.
        - For `choose_shortcut`, ask them to keep the displayed shortcut or click **Change…** and press
          their preferred keys, then click **Continue**. The default is to hold Option–Space. For `shortcut`,
          ask them to finish editing or choose an available shortcut. Leave the choice to them.
        - Recheck quietly with `vp setup --check --json`. While `loading`, wait between checks. On `failed`
          show Retry. For `no_input`, `track` or `config`, use `vp inputs`, `vp tracks` or
          `vp config check` as appropriate. Never overwrite a custom setup to make the check pass.
          Older releases use `vp status --json` and `vp open onboarding --step permissions`.
        - Check `vp agents status --json` and `vp config check`. Respect an opt-out. A `linked` or `custom`
          skill is managed elsewhere. `vp agents print` shows the bundled guide. Only say local dictation is
          ready when `ready` is true. Give the actual shortcut. Leave the practice sentence to the user.
          Never test by recording, speaking, pasting, reading history or calling an endpoint without authorization.

        ## Use an installed copy

        Run `vp` for app state and tracks, then `vp agents read-aloud` for the user's standing preference. Follow it
        for the session. The optional Claude Code session hook already reports it. If Voice Pipes is missing,
        offer the install guide. An unrelated task is not permission to install software.

        Output is TOON by default. Add `--json` for scripts. Errors on stdout include `code`, `message` and
        sometimes `hint`. Exit 0 means the command succeeded (setup can still be pending), 1 failed, 2 bad usage.
        Live commands start the app as needed. Prefer quiet checks while the person works.

        ## Talk to the user

        - `vp say "Tests passed; 3 files changed."` speaks and waits until done. `--voice <id>` (`vp voices`),
          `--model pocket|supertonic|gor|macos|<openrouter-id>`, `--speed 0.6–2.0`. Pipe long text: `… | vp say`.
        - `vp ask "Deploy to staging or production?"` speaks the question, records the user's reply until they stop
          talking, and prints `answer:`. Ask this way only when the user has agreed to answer by voice.
          `--max 30` caps the recording; `--silence 1.2` is how long a pause ends it.
        - Record only with permission. `vp listen` records and transcribes without speaking first. `vp stop` stops speech, recording, or a run
          that's still processing (like the HUD's ×; what it had so far goes into History marked Stopped).
        - `vp speed 1.4` changes the speed of what's playing.
        - `vp record-vo --script vo.txt --out vo.wav` records the user reading a voiceover: the script shows in the HUD
          and follows them; they retake (R), play back (Space), keep (Return) or cancel (Esc). It prints the audio
          path and `<take>.timings.json`: script words, sentences and `[id]` markers (hidden from the card) with times.
          `--note "Recording 2 of 7 · the summary"` shows the user a line of their own above the script (not read).
          `--input "<mic>"` overrides the app input for that take. Pass the returned `audio` and `timings`
          paths to `vp play` and `--transcript` to review it. Check `accepted` before using the files.
          The same thing is a block (`type = "teleprompter"`) for tracks: text in, the timings JSON (or transcript,
          or the take's path) out.
        - `vp play voiceover.mp3 --transcript voiceover.alignment.json` plays an audio file with its text in the
          follow-along card (`vp open reading` first) and waits until done; pause, stop, next, prev and speed work
          on it. The transcript is ElevenLabs `/with-timestamps` alignment JSON or
          `{"text": "Hello", "words": [{"word": "Hello", "start": 0}]}`; without one, Parakeet transcribes the file.

        ## Read aloud: the user's standing preference

        `vp agents read-aloud` prints it (`read_aloud` in config.toml `[settings.agents]`). It applies to your own
        replies, in every session, without the user asking again:

        | mode | read aloud |
        |---|---|
        | `off` | only when the user asks ("read this to me") |
        | `long` | long, rich text: a summary, report, plan, explanation or review longer than `long_text` characters (default 600). Not short answers, not code, diffs or logs |
        | `attention` | everything `long` reads, plus anything that needs the user: a question or decision you're waiting on, a finished task, a failure or blocker (a sentence or two: what happened and what you need) |
        | `all` | every reply, as a short spoken version |

        - The user says "read me anything that needs my attention" or "stop reading things to me": set it with
          `vp agents read-aloud attention` (or `off`, `long`, `all`), so every agent and later session follows it.
        - Read a spoken version, not the raw reply: what matters, in plain sentences. Leave code, file paths, diffs,
          tables and URLs on screen and say they're there ("the diff is in the chat").
        - Long readings: `vp open reading` first, then `printf '%s' "$TEXT" | vp say`. Short heads-ups: just `vp say`.
        - One reading at a time; wait for `vp say` to return before starting another or asking anything aloud.
        - Still write the full reply as text too; reading is in addition, never instead.

        ## Change how Voice Pipes reads to the user (when they ask)

        These are the user's preferences; change them only when they ask, then confirm in a sentence:
        - What agents read aloud unasked (default `attention`): "only read me long stuff" → `vp agents read-aloud
          long`; "stop reading things to me" → `off`; "read me everything" → `all`; "read me what needs my
          attention" → `attention`. `--long-text <chars>` sets what counts as long.
        - When the HUD takes the keyboard during a reading (default `always`; their app stays in front): "don't take
          my keys" → `vp reading keys hover` (when they point at or click it) or `click` or `never`; "always take
          them" → `vp reading keys always`. `vp reading click-away stop|keep-reading`.
        - Which keys do what: `vp reading key faster period shift+equal` (actions: stop, pause, next, previous,
          slower, faster, start, end); shortcuts that work in any app while reading: `vp reading shortcut faster
          control+option+right` (needs a modifier; `none` removes it). `vp reading` shows them all; `vp reading
          reset` restores the defaults (Esc, Space, j/k, h/l, g/G).

        ## Read long text to the user

        Voice Pipes can read a long summary, report or answer aloud while the user sits back and listens. The HUD
        at the bottom of their screen shows the text with the sentence being read lit up and a cursor under the
        word, and they steer it themselves: click any sentence to jump there, − / + for speed, pause, stop.

        When the user says "read this to me", "read me the summary", or wants to listen instead of read:
        1. Write it for listening: plain spoken sentences and short paragraphs. No markdown, bullets, tables, code,
           file paths or URLs (they're read out literally); say "three things" and then the three things.
        2. `vp open reading` (shows the follow-along card), then pipe the text in: `printf '%s' "$TEXT" | vp say`.
           `vp say` returns when the reading ends, whether it finished, was stopped or the user jumped around.
        3. Don't talk over it: wait for `vp say` to return before speaking or asking anything else.
        - The user controls it from the HUD (and its keys: by default Esc stops, Space pauses, j/k move by sentence,
          h/l change speed; they set when the HUD takes the keyboard in Setup → Reading). You can too:
          `vp next`, `vp prev`, `vp speed <0.6–2.0>`, `vp pause`, `vp resume`, `vp stop`.
        - `vp close reading` hides the card for later readings (the user's choice is remembered either way).
        - Keep spoken text short and plain: no markdown, code or URLs; they are read out literally.

        ## Run the user's pipelines

        - `vp tracks` lists them (`id`, name, hotkeys); `vp tracks show <id>` shows the blocks.
        - `vp run <id> --text "…"` starts at the track's first block that takes text and prints the final text
          (e.g. a cleanup track returns cleaned text; a notes track posts to its endpoint). A track that ends in
          paste pastes at the user's cursor, so prefer tracks without paste unless the user asked.
        - `vp transcribe recording.m4a` transcribes a file on the Mac (Parakeet, fast, private).
        - History can include private speech. Access it only when needed for the user's request.
          `vp history --limit 5` shows recent runs (what was said, what came out, timings); `vp history show <n>`. History
          goes back to the first run: `--search`, `--track`, `--since 3d`, `--all`, and `vp history export` for whole runs as JSON lines (`vp history archive [--to <folder>]`: all of it as Markdown, a file a day).
          A run that failed or was stopped ends with `· failed: …`; `vp history show <n>` says which block failed and
          whether it stopped the run or passed its input on (`on_failure = "pass-through"`), with the full error.
        - The app runs one thing at a time: while a run is going, `vp run`/`say`/`listen` fail with `busy` (and the
          user's hotkeys are ignored until it finishes). Wait, or `vp stop`.
        - `vp watch` streams run events as they happen. Use it only when asked to monitor.
        - Fresh installs enable Fast dictation (hold Option–Space) and Read aloud (Option–R). Clean dictation
          and Quick answer start off. Use `vp tracks` before suggesting a shortcut on an existing Mac.
          The default system input keeps a half-second buffer while open, except on Bluetooth. The user can
          choose Off under Keep microphone ready. `vp inputs` reports no system input when a Mac needs a mic.

        ## Build or change a pipeline for the user

        The user describes what they want in plain language; you turn it into blocks in
        `~/.config/voice-pipes/config.toml`. The file IS the app's configuration, one-to-one: every track, block,
        branch, hotkey and setting the app's editor shows is in it, and the app reloads it within a second. Never ask
        the user to click through the app to build something. `vocabulary.toml` beside it holds the word fixes.

        1. Understand the job: what goes in (their voice, selected text, the clipboard), what should happen to it,
           where it goes (pasted, copied, spoken, posted to a service), and the hotkey: `hold` (talk while held),
           `toggle` (press to start, again to stop) or `once` (each press runs it from the start; good for "read my
           selection" or "summarize this", and a mic track records until they pause).
        2. Look at what exists: `vp tracks`, `vp tracks show <id>` (blocks numbered; branches as 2.easy, 2.hard.1),
           and the file itself. Changing a track: read its `[[track]]` table and edit only what was asked.
        3. Write the blocks (the reference below lists every block and setting). Keep the file's layout and comments;
           give a new track a unique `id` (lowercase, dashes) and a hotkey nothing else uses (`vp tracks` shows the
           used ones; option+letter or control+option+letter are usually free).
        4. `vp config check`. Errors come with line, path and "did you mean"; fix and check again. A file that
           doesn't check out is not applied (the last good version keeps running).
        5. Show it: `vp open track <id>` (each save flashes what changed in the open editor), optionally
           `--step <n>` to open a block.
        6. Test quiet local transformations with `vp run <id> --text "sample"`. Check every branch first.
           `--text` skips audio input only. Paste, copy, speech, HTTP and paid models still run. Use `vp config check`
           alone unless the user has authorized those effects.
        7. Tell the user what you built in a sentence or two (and its hotkey), or read it aloud per their preference.

        Choosing blocks:
        - Eastern Armenian on this Mac: `transcribe` with `model = "lapillus"` (macOS 15+, on release),
          `speak` with `model = "gor"` (requires uv for setup). `vp models local` lists supported repositories.
          Install with `vp models install <name-or-url>`. Use the short name in the track.
        - Voice in: `microphone` then `transcribe` (`model = "parakeet"` on this Mac, fast and private; or an
          OpenRouter id for cloud accuracy), usually `fix-words` next (their vocabulary). `microphone` takes
          `input = "<name>"` for a specific mic (`vp inputs`); without it, [settings] input.
        - Text in: `text` with `sources` (first with text wins). `sources = ["selection"]` is the app's Selected
          text block (what's highlighted, clipboard left alone); `["clipboard"]` is its Clipboard block.
        - Change the text: `llm` (any OpenRouter model, `vp models --capability text --search <name>`; `{{input}}` in
          the prompt places the text; `on_failure = "pass-through"` keeps a track working offline; their vocabulary
          goes along as a glossary unless `vocabulary = false`, and `{{vocabulary}}` places it), `template`, `http`.
        - Out: `paste`, `copy`, `speak` (`vp voices --model pocket`), `show-hud`, or `http` to post somewhere.
          Outputs pass their text on, so a track can paste and then post.
        - Keep the recording: `save-audio` right after `microphone` (`format` = wav | flac | m4a | mp3, `folder`,
          default "~/Music/Voice Pipes"). It passes the audio on, so `transcribe` can follow; `output = "path"`
          passes the file's path as text instead. `microphone` + `save-audio` alone is a quick recorder.
        - Different handling for different input: `branch`. Jev answers your `question` about the text and picks a
          branch by its `when`; that branch's own steps run, then the track continues. Use it for how hard or long the
          text is, what it's about, its language, or whether it's a question or a note. A branch with no steps
          passes the text through. Give every branch a distinct, concrete `when` (Jev chooses by it).
        - Just choosing which model answers: `route` (each route = name, when, model, prompt); simpler than a branch
          when every path is one LLM call.
        - Rules the check enforces: inputs (`microphone`, `text`) only start a track; branches start from text;
          each block takes what the previous one gives; if branches end differently (one speaks, one gives text),
          nothing can follow the branch, so put the remaining steps inside each branch.
        - Secrets for http blocks: `vp secret set <name>` (pipe the value), then `${secret:<name>}`. Never put keys in
          the file. Provider keys: `vp auth`.
        - Ask before changing or removing the user's existing hotkeys or tracks; adding a new track is fine.
          `vp config backups` / `vp config restore <n>` undo. To try a variant of an existing track,
          `vp tracks duplicate <id> [--name "…"]` copies it right below (switched off, so its hotkey doesn't clash);
          give the copy its own hotkey, then `vp tracks enable <id>`. `enable` refuses with `hotkey_clash` when an
          enabled track already uses that hotkey (`--force` overrides; only one of them would run).
        - Vocabulary: `vp vocab add "Kubernetes" --heard "cuban eighties, cube or netties"`; `vp vocab test "…"`.

        ## Microphones and the menu bar

        - `vp inputs` lists input names, the saved `app_input`, the Mac’s current default and which microphone
          tracks use each. A saved choice can be offline. For the mic in use, hover over the Voice Pipes icon
          or run `vp open menu` and look beside **Tracks**. **REC** follows the actual recording, including
          track overrides. **Fallback** names the temporary input while a saved mic is offline.
        - Click the mic name to choose **System default** (follow macOS) or a named mic for Voice Pipes.
          In config.toml set `input = "system"` or the exact device name under `[settings]`. A `microphone`
          or `teleprompter` block with its own `input` overrides this. Omit that field to inherit the app choice.
          Changing the app default leaves the current take alone. Check edits with `vp config check`.
        - **Keep microphone ready** maps to `[settings] microphone`. `"always"` keeps the mic open for fast
          starts, `"after-use"` for five minutes after a take, and `"off"` only during use. macOS shows its
          orange indicator while a mic is open. Bluetooth inputs stay closed between takes in all three modes.
        - **Open main window** leads to Tracks, History, Vocabulary and Setup. Outlined track markers mean
          shortcuts are off. Hover for all shortcuts. Click the version for About and release notes.
          **Setup → Copy diagnostic report** includes the Mac name, checks, track names and shortcuts.
          [Panel and input guide](https://voicepipes.app/docs/menu-bar)

        ## Show the user (no screen access needed)

        The app's windows are driven from `vp`; you never need screenshots or clicks. Each of these answers with
        what's on screen (`vp ui` alone prints it), and whatever it points at flashes rose for a moment.

        - `vp open track <id>` opens a track in the editor; `--step <n>` opens that block's settings, `--route <n>`
          a Route block's route card, `--field <name>` puts the cursor in a field (`name`; a block's `prompt`,
          `url`, `headers`, `body`, `response_field`, `template`; a route's `name`, `when`, `prompt`).
          `--section title|triggers|pipeline` scrolls to a part.
        - `vp open history [--track <id>] [--search "…"] [--run <n>]`, `vp open vocabulary [--word "…"] [--add]`,
          `vp open setup [--section checks|connections|cli|models|microphone|archive|appearance|reading|updates|uninstall] [--field openrouter-key]`,
          `vp open onboarding` (permissions, shortcut or practice), `vp open onboarding --step shortcut`
          to review the shortcut, `vp open menu` (the menu bar
          panel), `vp open about`.
        - `--background` shows a window without taking the keyboard from the user's current app.
        - `vp close main|menu|reading|about|onboarding|sheet|all`.
        - Building a track for the user: `vp open track <id>` first, then edit config.toml. Each save flashes what
          changed in the open editor and opens a single new or changed block, so they watch it take shape. Finish
          with `vp config check`. Only run it if the user wants the track's effects.

        ## Remove on explicit request

        `vp uninstall` is a preview. Review it first. `vp uninstall --yes` removes the app, links, managed skills,
        cached models (shared with other FluidAudio apps), permissions and setup state. It keeps config, history,
        vocabulary and Keychain items by default. Never add `--everything` or `--keys` unless explicitly requested.
        `vp agents uninstall` removes just the managed skill and optional hook and stops automatic skill updates.
        `vp agents install` opts back in.

        ## Keys and status

        - `vp status` shows permissions, on-device models, keys (masked) and problems.
        - `vp auth login openrouter` signs in through the browser (needs the user); `--headless` then
          `--code <code>` on a machine without a browser. `vp auth set typesafe` reads a Jev key from stdin.
        - Use the app or secure stdin for secrets. Never put key values into chat, arguments, logs or config files.

        ## Example: a branch

        ```toml
          [[track.step]]
          type = "branch"
          question = "How hard is this text for a text-to-speech voice to read aloud correctly?"

            [[track.step.branch]]
            name = "easy"
            when = "Plain prose that any voice reads correctly as written."

            [[track.step.branch]]
            name = "hard"
            when = "Code, paths, URLs, markdown, tables, or many figures and symbols."

              [[track.step.branch.step]]
              type = "llm"
              model = "anthropic/claude-haiku-4.5"
              prompt = "Rewrite this so it can be read aloud and understood by ear. Output only the rewritten text."
        ```

        ## Example: a voice-notes track

        ```toml
        [[track]]
        id = "voice-note"
        name = "Voice note"
        color = "marigold"
        hotkeys = [{ keys = "option+n", mode = "toggle" }]

          [[track.step]]
          type = "microphone"

          [[track.step]]
          type = "transcribe"
          model = "parakeet"

          [[track.step]]
          type = "fix-words"

          [[track.step]]
          type = "http"
          method = "POST"
          url = "https://api.example.com/notes"
          headers = { Authorization = "Bearer ${secret:notes}", "Content-Type" = "application/json" }
          body = '{"text": {{input_json}}}'
          response_field = ""
        ```

        Validate with `vp config check`. The URL is illustrative. Running this track sends text to its endpoint.
        """
}

/// Keeps the command line in step with the app at each launch: the app replaces vp's target on update, but if the app
/// itself moved, links to where it was are repointed here, and the skill and hook are refreshed.
@MainActor
enum CLIMaintenance {
    /// Links to where the app used to be that couldn't be repointed (root-owned): Setup → Checks offers a fix.
    private(set) static var brokenLinks: [URL] = []

    static func run() {
        // Only an installed copy: a development build must never take over vp, the skill or the hook.
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let path = Bundle.main.bundleURL.resolvingSymlinksInPath().path
        guard path.hasPrefix("/Applications/") || path.hasPrefix(home + "/Applications/") else { return }
        brokenLinks = repairLinks()
        let dir = CLIInstaller.installedLink?.deletingLastPathComponent() ?? CLIInstaller.userBin
        if CLI.names.contains(where: { !CLIInstaller.pointsHere(dir.appendingPathComponent($0)) }) {
            _ = try? CLIInstaller.link(into: dir)
        }
        AgentsInstaller.refreshIfInstalled()
    }

    /// vp / voicepipes links whose target is gone and was a Voice Pipes (or Voice Tools) app: point them here.
    static func repairLinks(in dirs: [String] = CLIInstaller.bins.map(\.path)) -> [URL] {
        let fm = FileManager.default
        var broken: [URL] = []
        for dir in dirs {
            for name in CLI.names {
                let link = URL(fileURLWithPath: dir).appendingPathComponent(name)
                guard let target = try? fm.destinationOfSymbolicLink(atPath: link.path),
                      !fm.fileExists(atPath: link.path),  // dangling: the app it named is gone
                      CLIInstaller.wasOurs(target) else { continue }
                do {
                    try fm.removeItem(at: link)
                    try fm.createSymbolicLink(at: link, withDestinationURL: CLIInstaller.executable)
                    NSLog("VoiceTools: repointed \(link.path) at the app's new location")
                } catch {
                    broken.append(link)
                }
            }
        }
        return broken
    }

    /// Retry links that have become writable since launch.
    static func fix() {
        brokenLinks = repairLinks()
    }
}

@MainActor
enum CLISetup {
    struct State: Equatable {
        var link: URL?
        var skills: [String]   // agent names with the skill
        var automaticUpdates: Bool
    }

    static var state: State {
        State(link: CLIInstaller.installedLink,
              skills: AgentsInstaller.targets.filter(AgentsInstaller.isInstalled).map(\.name),
              automaticUpdates: !AgentsInstaller.optedOut)
    }

    /// Repairing the CLI never reverses a skill opt-out.
    static func install() -> String {
        do {
            let links = try CLIInstaller.link(into: CLIInstaller.defaultDirectory)
            return "Linked \(ConfigPaths.tilde(links[0]))."
        } catch let failure as AppClient.Failure { return failure.message }
        catch { return error.localizedDescription }
    }

    static func updateSkills() -> String {
        do {
            _ = try AgentsInstaller.installSkill()
            try AgentsInstaller.setOptOut(false)
            return "Skill updates are on. Personal and linked copies stay unchanged."
        } catch let failure as AppClient.Failure { return failure.message }
        catch { return error.localizedDescription }
    }
}

/// Setup → Command line and agents.
struct CommandLineCard: View {
    var store: TrackStore?
    @State private var state = CLISetup.state
    @State private var message: String?

    private static let readAloudDetail: [AgentSettings.ReadAloud: String] = [
        .off: "Agents speak only when you ask them to.",
        .long: "Agents read long replies aloud: summaries, reports, explanations.",
        .attention: "Agents speak when they're waiting on you, finish something or hit a problem, and read long replies.",
        .all: "Agents read every reply aloud, in a short spoken version.",
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                StatusCode(level: state.link == nil ? .info : .ok)
                VStack(alignment: .leading, spacing: 2) {
                    Text("vp").font(VPFont.bodyStrong)
                    Text(state.link.map { "linked at \(ConfigPaths.tilde($0))" } ?? "Use Voice Pipes in Terminal and local agents.")
                        .font(VPFont.caption).foregroundStyle(Palette.fgMuted)
                }
                Spacer()
                Button(state.link == nil ? "Install command-line tool" : "Reinstall") {
                    message = CLISetup.install()
                    state = CLISetup.state
                }
                .buttonStyle(state.link == nil ? VPButtonStyle(kind: .primary) : VPButtonStyle(kind: .secondary))
            }
            HStack(spacing: 12) {
                StatusCode(level: state.skills.isEmpty ? .info : .ok)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Agent skill").font(VPFont.bodyStrong)
                    Text(state.skills.isEmpty ? "Optional for Claude Code and Codex"
                         : "installed for " + state.skills.joined(separator: ", "))
                        .font(VPFont.caption).foregroundStyle(Palette.fgMuted)
                    if !state.automaticUpdates {
                        Text("Automatic skill updates are off").font(VPFont.caption).foregroundStyle(Palette.fgMuted)
                    }
                }
                Spacer()
                Button(!state.automaticUpdates ? "Enable updates" : state.skills.isEmpty ? "Install skill" : "Update skill") {
                    message = CLISetup.updateSkills()
                    state = CLISetup.state
                }.buttonStyle(.vpSecondary)
            }
            if let store {
                // The same setting as `vp agents read-aloud` and [settings.agents] read_aloud.
                let mode = Binding { store.agents.readAloud } set: { store.agents.readAloud = $0 }
                VStack(alignment: .leading, spacing: 6) {
                    Text("Agents read to me unasked").font(VPFont.bodyStrong)
                    VPSegmented(selection: mode, options: [(.off, "Off"), (.long, "Long replies"), (.attention, "When they need me"), (.all, "Everything")])
                    Text(Self.readAloudDetail[mode.wrappedValue] ?? "").font(VPFont.caption).foregroundStyle(Palette.fgMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.leading, 52).padding(.top, 2)
            }
            if let message { Text(message).font(VPFont.caption).foregroundStyle(Palette.fgMuted) }
            Text("Agents can speak, ask questions by voice and run your tracks. Use vp agents uninstall to remove managed skills and pause updates.")
                .font(VPFont.caption).foregroundStyle(Palette.fgMuted).fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .onAppear { state = CLISetup.state }
    }
}
