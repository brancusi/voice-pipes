import AppKit

/// Opening the icon on the disk image is an easy mistake. Never start services, link vp or
/// ask for permissions from a temporary location. A Finder drag is still the normal install.
@MainActor
enum DiskImageInstall {
    static func handleIfNeeded() {
        let source = Bundle.main.bundleURL
        guard source.pathExtension == "app",
              source.path.hasPrefix("/Volumes/") || source.path.contains("/AppTranslocation/"),
              (try? source.resourceValues(forKeys: [.volumeIsReadOnlyKey]))?.volumeIsReadOnly == true
        else { return }

        let fm = FileManager.default
        let system = URL(fileURLWithPath: "/Applications", isDirectory: true)
        let user = fm.homeDirectoryForCurrentUser.appendingPathComponent("Applications", isDirectory: true)
        let folders = [system, user]
        let existing = folders.map { $0.appendingPathComponent(BundleRename.newName) }
            .first { fm.fileExists(atPath: $0.path) }
        let folder = fm.isWritableFile(atPath: system.path) ? system : user
        let target = existing ?? folder.appendingPathComponent(BundleRename.newName)
        let app = NSApplication.shared
        app.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = existing == nil ? "Install Voice Pipes in Applications?" : "Open Voice Pipes from Applications"
        alert.informativeText = existing == nil
            ? "Voice Pipes will copy itself to \(ConfigPaths.tilde(folder)) and open there to set up dictation."
            : "You already have a copy in \(ConfigPaths.tilde(target.deletingLastPathComponent())). Open it there, or drag the new version into that folder to replace it."
        alert.addButton(withTitle: existing == nil ? "Install and Open" : "Show in Finder")
        alert.addButton(withTitle: "Cancel")
        guard alert.runModal() == .alertFirstButtonReturn else { exit(0) }
        if existing != nil {
            NSWorkspace.shared.activateFileViewerSelecting([target])
            exit(0)
        }

        do {
            try copy(source, to: target)
            // Launch the installed copy even though Launch Services still sees this process.
            let open = Process()
            open.executableURL = URL(fileURLWithPath: "/usr/bin/open")
            open.arguments = ["-n", target.path]
            try open.run()
            open.waitUntilExit()
            if open.terminationStatus != 0 { NSWorkspace.shared.activateFileViewerSelecting([target]) }
        } catch {
            let fallback = NSAlert()
            fallback.messageText = "Open the disk image and drag Voice Pipes to Applications."
            fallback.informativeText = error.localizedDescription
            fallback.runModal()
        }
        exit(0)
    }

    /// Copy beside the destination first. A racing install or an existing file is never replaced.
    static func copy(_ source: URL, to target: URL) throws {
        let fm = FileManager.default
        let folder = target.deletingLastPathComponent()
        try fm.createDirectory(at: folder, withIntermediateDirectories: true)
        let temp = folder.appendingPathComponent(".voice-pipes-\(UUID().uuidString)")
        try fm.createDirectory(at: temp, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? fm.removeItem(at: temp) }
        let staged = temp.appendingPathComponent(target.lastPathComponent)
        try fm.copyItem(at: source, to: staged)
        try fm.moveItem(at: staged, to: target)
    }
}
