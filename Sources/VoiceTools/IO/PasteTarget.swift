import AppKit
@preconcurrency import ApplicationServices

/// Remember where a dictation started. Never activate an app or move its insertion point.
struct PasteTarget {
    let pid: pid_t
    let initial: Task<PasteFocus, Never>

    @MainActor static var frontPID: pid_t? { NSWorkspace.shared.frontmostApplication?.processIdentifier }

    @MainActor static func capture() -> PasteTarget? {
        // Run Now in the editor and the menu are launchers. Let the user choose a field while speaking.
        // The welcome window is different. Its practice field is the intended destination.
        // Switching away mid-take must fall back to Copy just as it would in another editor.
        guard let pid = frontPID, pid != ProcessInfo.processInfo.processIdentifier
                || OnboardingController.shared.isKeyWindow else { return nil }
        return PasteTarget(pid: pid, initial: Task.detached(priority: .userInitiated) { await PasteFocus.read(pid) })
    }
}

/// Apps vary in what they expose. An unimplemented AX attribute isn't evidence of a missed paste.
enum PasteFocus: Sendable {
    case unavailable
    case noInput
    case other
    case field(AXUIElement, selection: CFRange?)

    func canPaste(from initial: PasteFocus?) -> Bool {
        if case .noInput = self { return false }
        guard case .field(let original, _)? = initial else { return true }
        // Losing a known field is different from starting in a custom editor with no AX support.
        guard case .field(let current, _) = self else { return false }
        return CFEqual(original, current)
    }

    /// Run AX messaging off the main actor, with a per-object timeout (never change the global timeout).
    static func read(_ pid: pid_t) async -> PasteFocus {
        guard AXIsProcessTrusted() else { return .unavailable }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.025)
        var focused: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(app, kAXFocusedUIElementAttribute as CFString, &focused)
        if status == .noValue { return .noInput }
        guard status == .success, let focused, CFGetTypeID(focused) == AXUIElementGetTypeID() else { return .unavailable }
        let element = focused as! AXUIElement
        AXUIElementSetMessagingTimeout(element, 0.025)
        let names = [kAXRoleAttribute, kAXSubroleAttribute, kAXEnabledAttribute, kAXSelectedTextRangeAttribute]
        var values: CFArray?
        guard AXUIElementCopyMultipleAttributeValues(element, names as CFArray, [], &values) == .success,
              let fields = values as? [AnyObject], fields.count == names.count else { return .unavailable }
        if fields[1] as? String == kAXSecureTextFieldSubrole || fields[2] as? Bool == false { return .noInput }
        let selection = range(fields[3])
        switch fields[0] as? String {
        case kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole:
            return .field(element, selection: selection)
        case kAXButtonRole, kAXCheckBoxRole, kAXRadioButtonRole, kAXPopUpButtonRole, kAXStaticTextRole,
             kAXMenuRole, kAXMenuItemRole, kAXMenuBarItemRole, kAXToolbarRole, kAXWindowRole:
            return .noInput
        default:
            return selection == nil ? .other : .field(element, selection: selection)
        }
    }

    /// A positive result requires both the new caret and the exact inserted text. Only ask for the
    /// inserted range, never an editor's full value. An editor that reformats text may remain unconfirmed.
    func confirms(_ text: String) async -> Bool {
        guard case .field(let element, let before?) = self else { return false }
        let length = text.utf16.count
        guard length > 0, length <= 4096, before.location <= Int.max - length else { return false }
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, &value) == .success,
              let value, let after = Self.range(value), after.length == 0, after.location == before.location + length
        else { return false }
        var inserted = CFRange(location: before.location, length: length)
        var content: CFTypeRef?
        guard let parameter = AXValueCreate(.cfRange, &inserted),
              AXUIElementCopyParameterizedAttributeValue(element, kAXStringForRangeParameterizedAttribute as CFString,
                                                         parameter, &content) == .success else { return false }
        return content as? String == text
    }

    private static func range(_ value: CFTypeRef) -> CFRange? {
        guard CFGetTypeID(value) == AXValueGetTypeID(), AXValueGetType(value as! AXValue) == .cfRange else { return nil }
        var range = CFRange()
        guard AXValueGetValue(value as! AXValue, .cfRange, &range), range.location >= 0, range.length >= 0 else { return nil }
        return range
    }
}
