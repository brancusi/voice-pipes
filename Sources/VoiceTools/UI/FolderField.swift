import AppKit
import SwiftUI

/// Picking a folder in Finder's own window, for every setting that names where files go.
enum FolderPanel {
    /// The folder a setting names (`~` expanded).
    static func url(_ folder: String) -> URL { URL(fileURLWithPath: (folder as NSString).expandingTildeInPath) }

    /// Opens a folder chooser at `current` (or the nearest folder above it that exists). Returns the chosen path,
    /// written with `~` when it's under your home folder so config.toml reads well and travels between Macs.
    @MainActor
    static func choose(current: String, message: String) -> String? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Use folder"
        panel.message = message
        var start = url(current)
        while !FileManager.default.fileExists(atPath: start.path), start.pathComponents.count > 1 { start.deleteLastPathComponent() }
        panel.directoryURL = start
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let chosen = panel.url else { return nil }
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let path = chosen.path
        return path.hasPrefix(home + "/") ? "~" + path.dropFirst(home.count) : path
    }

    /// Opens the folder in Finder, or (before anything has been saved there) the nearest folder above it.
    static func show(_ folder: String) {
        var target = url(folder)
        while !FileManager.default.fileExists(atPath: target.path), target.pathComponents.count > 1 { target.deleteLastPathComponent() }
        NSWorkspace.shared.open(target)
    }
}

/// A folder setting: the path (typeable), **Choose…** for Finder's folder window, and **Show** to open it.
struct FolderField: View {
    let placeholder: String
    @Binding var folder: String
    /// What the chooser says at its top, e.g. "Where recordings are saved".
    let message: String
    var focusKey: String = "folder"

    private var field: some View { VPTextField(placeholder, text: $folder).focusKey(focusKey) }

    @ViewBuilder private var buttons: some View {
        Button("Choose…") {
            if let chosen = FolderPanel.choose(current: folder.isEmpty ? placeholder : folder, message: message) { folder = chosen }
        }
        .buttonStyle(VPButtonStyle(kind: .secondary))
        Button("Show in Finder") { FolderPanel.show(folder.isEmpty ? placeholder : folder) }
            .buttonStyle(VPButtonStyle(kind: .secondary))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            // The path gets the whole width; the buttons sit under it (the same at any width).
            field
            HStack(spacing: 8) { buttons }.padding(.top, 2)
            if !FileManager.default.fileExists(atPath: FolderPanel.url(folder.isEmpty ? placeholder : folder).path) {
                Text("Doesn't exist yet: it's made on the first save.").font(VPFont.caption).foregroundStyle(Palette.fgMuted)
            }
        }
    }
}
