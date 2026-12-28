import AppKit
import ApplicationServices
import Observation

/// Clipboard access plus a tiny history so tracks can read the *previous* clipboard entry.
@MainActor
final class Clipboard {
    static let shared = Clipboard()

    private let pasteboard = NSPasteboard.general
    private var lastChangeCount: Int
    private var history: [String] = []
    private var timer: Timer?
    /// While we write to the pasteboard ourselves, don't record it as user history.
    private var suppressUntilChange: Int?
    private typealias Snapshot = [[NSPasteboard.PasteboardType: Data]]
    private var pendingRestore: (change: Int, items: Snapshot)?

    private init() {
        lastChangeCount = pasteboard.changeCount
        if let current = pasteboard.string(forType: .string) { history = [current] }
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { _ in
            MainActor.assumeIsolated { Clipboard.shared.poll() }
        }
    }

    var current: String? { pasteboard.string(forType: .string) }
    var previous: String? { history.count > 1 ? history[history.count - 2] : nil }

    private func poll() {
        guard pasteboard.changeCount != lastChangeCount else { return }
        lastChangeCount = pasteboard.changeCount
        if let suppress = suppressUntilChange, pasteboard.changeCount <= suppress { return }
        suppressUntilChange = nil
        guard let text = pasteboard.string(forType: .string), text != history.last else { return }
        history.append(text)
        if history.count > 10 { history.removeFirst() }
    }

    @discardableResult
    func copy(_ text: String) -> Bool {
        pasteboard.clearContents()
        return pasteboard.setString(text, forType: .string)
    }

    /// Keep the text instead of sending a blind ⌘V if the destination changed while we were listening.
    func paste(_ text: String, restore: Bool, target: PasteTarget?) async throws -> PasteReceipt {
        func fallback(_ reason: String) throws -> PasteReceipt {
            guard copy(text) else { throw PasteError.writeFailed }
            return PasteReceipt(text, .copied(reason))
        }
        func requireAccess() throws {
            guard AXIsProcessTrusted() else {
                guard copy(text) else { throw PasteError.writeFailed }
                throw PasteError.notTrusted
            }
        }
        try Task.checkCancellation()
        try requireAccess()
        // A focus-stealing shortcut may still be held. No need to wait for it just to copy.
        if let target, target.pid != PasteTarget.frontPID { return try fallback("Focus changed") }
        let released = await Keystroke.waitForModifiersReleased()
        try Task.checkCancellation()
        guard released else { return try fallback("Shortcut still held") }
        guard let pid = PasteTarget.frontPID, target == nil || target?.pid == pid else { return try fallback("Focus changed") }
        let initial = await target?.initial.value
        try Task.checkCancellation()
        guard PasteTarget.frontPID == pid else { return try fallback("Focus changed") }
        let focus = await PasteFocus.read(pid, prepareEditor: target == nil)
        try Task.checkCancellation()
        try requireAccess()
        guard focus.canPaste(from: initial) else { return try fallback("Text field unavailable") }

        // A second paste inside the restore window inherits the original clipboard, not the first transcript.
        let saved = restore ? snapshot() : nil
        guard PasteTarget.frontPID == pid else { return try fallback("Focus changed") }
        guard copy(text) else { throw PasteError.writeFailed }
        let change = pasteboard.changeCount
        guard Keystroke.send("v", flags: .maskCommand, to: pid) else {
            return PasteReceipt(text, .copied("Paste unavailable"))
        }
        suppressUntilChange = change
        if let saved {
            pendingRestore = (change, saved)
            Task {
                try? await Task.sleep(for: .milliseconds(400))
                guard pendingRestore?.change == change else { return }
                pendingRestore = nil
                // A newer copy, including a click on the HUD's Copy button, always wins.
                guard pasteboard.changeCount == change else { return }
                restoreSnapshot(saved)
                suppressUntilChange = pasteboard.changeCount
            }
        }
        let receipt = PasteReceipt(text, .sent)
        // No delay on the dictation path. Unknown editors retain a one-click recovery on the HUD.
        if case .field(_, .some) = focus {
            receipt.state = .checking
            Task {
                try? await Task.sleep(for: .milliseconds(180))
                let confirmed = await focus.confirms(text)
                if receipt.state == .checking { receipt.state = confirmed ? .confirmed : .sent }
            }
        }
        return receipt
    }

    /// Copies the current selection in the focused app via ⌘C, then restores the clipboard.
    func copySelection() async -> String? {
        guard await Keystroke.waitForModifiersReleased(), !Task.isCancelled else { return nil }
        let saved = snapshot()
        let before = pasteboard.changeCount
        guard Keystroke.send("c", flags: .maskCommand) else { return nil }
        for _ in 0..<20 where pasteboard.changeCount == before && !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(15))
        }
        // A previous paste can restore the clipboard while we wait for ⌘C. That's not a selection.
        let change = pasteboard.changeCount
        guard change != before, change != suppressUntilChange else { return nil }
        let text = pasteboard.string(forType: .string)
        restoreSnapshot(saved)
        suppressUntilChange = pasteboard.changeCount
        return text
    }

    private func snapshot() -> Snapshot {
        if let pendingRestore, pendingRestore.change == pasteboard.changeCount { return pendingRestore.items }
        return (pasteboard.pasteboardItems ?? []).map { item in
            Dictionary(uniqueKeysWithValues: item.types.compactMap { type in item.data(forType: type).map { (type, $0) } })
        }
    }

    private func restoreSnapshot(_ items: Snapshot) {
        pasteboard.clearContents()
        let restored = items.map { entry -> NSPasteboardItem in
            let item = NSPasteboardItem()
            entry.forEach { item.setData($1, forType: $0) }
            return item
        }
        if !restored.isEmpty { pasteboard.writeObjects(restored) }
    }
}

/// Only this paste's HUD observes its result, even when the same track runs again before verification.
@MainActor @Observable
final class PasteReceipt {
    enum State: Equatable { case checking, sent, confirmed, copied(String?) }
    let text: String
    var state: State

    init(_ text: String, _ state: State) {
        self.text = text
        self.state = state
    }

    func copy() {
        if Clipboard.shared.copy(text) { state = .copied(nil) }
    }
}

enum PasteError: LocalizedError {
    case notTrusted, writeFailed

    var errorDescription: String? {
        switch self {
        case .notTrusted: "Accessibility needed · Copied for ⌘V"
        case .writeFailed: "Couldn’t copy to the clipboard. Copy the text from History."
        }
    }
}

enum Keystroke {
    private static let modifierMask: CGEventFlags = [.maskCommand, .maskAlternate, .maskControl, .maskShift]

    /// Waits until the trigger's modifier keys are let go: held keys would otherwise merge into the
    /// synthetic shortcut (⌥ held from ⌥ Space turns ⌘V into ⌥⌘V, which most apps ignore).
    static func waitForModifiersReleased(timeout: Duration = .milliseconds(1500)) async -> Bool {
        let deadline = ContinuousClock.now + timeout
        while !CGEventSource.flagsState(.hidSystemState).intersection(modifierMask).isEmpty {
            guard !Task.isCancelled, ContinuousClock.now < deadline else { return false }
            try? await Task.sleep(for: .milliseconds(10))
        }
        return true
    }

    /// Sends a shortcut by character, so it works on any keyboard layout (V isn't key code 9 on Dvorak).
    @MainActor static func send(_ character: Character, flags: CGEventFlags, to pid: pid_t? = nil) -> Bool {
        let fallback: CGKeyCode = character == "c" ? 8 : 9
        let code = KeyCombo.keyCode(producing: character).map { CGKeyCode($0) } ?? fallback
        // A private event source carries only the flags set here, never the keys physically held.
        guard let source = CGEventSource(stateID: .privateState),
              let down = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: false) else { return false }
        down.flags = flags
        up.flags = flags
        if let pid {
            // Check after key-layout lookup, and route both halves to that app even on a last-instant switch.
            guard PasteTarget.frontPID == pid,
                  CGEventSource.flagsState(.hidSystemState).intersection(modifierMask).isEmpty else { return false }
            down.postToPid(pid)
            up.postToPid(pid)
        } else {
            down.post(tap: .cgSessionEventTap)
            up.post(tap: .cgSessionEventTap)
        }
        return true
    }
}
