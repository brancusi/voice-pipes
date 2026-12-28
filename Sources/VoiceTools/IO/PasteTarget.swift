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
        return PasteTarget(pid: pid, initial: Task.detached(priority: .userInitiated) {
            await PasteFocus.read(pid, prepareEditor: true)
        })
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
        if case .noInput? = initial { return false }
        guard case .field(let original, _)? = initial else { return true }
        // Losing a known field is different from starting in a custom editor with no AX support.
        guard case .field(let current, _) = self else { return false }
        return CFEqual(original, current)
    }

    /// Start at key-down so enabling a cold Electron accessibility tree overlaps the recording.
    /// Only retry focus discovery. Once a paste has been posted it must never be retried.
    static func read(_ pid: pid_t, prepareEditor: Bool = false) async -> PasteFocus {
        guard AXIsProcessTrusted() else { return .noInput }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.025)
        var observed: AXUIElement?
        if let focus = snapshot(app, observed: &observed) { return focus }

        // An empty response can be transient just after granting access. Electron also waits
        // two seconds after AXManualAccessibility is requested. Repeating it resets that timer.
        let clicks = CGEventSource.counterForEventType(.hidSystemState, eventType: .leftMouseDown)
        let window = element(app, kAXFocusedWindowAttribute)
        let warming = prepareEditor && window != nil && enableEditorAccessibility(app)
        let deadline = ContinuousClock.now + (warming ? .seconds(3) : .milliseconds(75))
        var delay = Duration.milliseconds(25)
        while ContinuousClock.now < deadline {
            do { try await Task.sleep(until: min(.now + delay, deadline), clock: .continuous) }
            catch { return .noInput }
            // A click can move to another editor in the same window before AX exposes either.
            guard AXIsProcessTrusted(), await PasteTarget.frontPID == pid,
                  CGEventSource.counterForEventType(.hidSystemState, eventType: .leftMouseDown) == clicks
            else { return .noInput }
            delay = min(delay * 2, .milliseconds(250))
            if let window {
                guard let current = element(app, kAXFocusedWindowAttribute) else { continue }
                guard CFEqual(window, current) else { return .noInput }
            }
            guard let focus = snapshot(app, observed: &observed) else { continue }
            // A partial accessibility tree isn't proof that the missing editor has appeared.
            if warming {
                if case .other = focus { continue }
                if case .unavailable = focus { continue }
            }
            return focus
        }
        return .noInput
    }

    private static func enableEditorAccessibility(_ app: AXUIElement) -> Bool {
        let manual = "AXManualAccessibility" as CFString
        var settable = DarwinBoolean(false)
        guard AXUIElementIsAttributeSettable(app, manual, &settable) == .success, settable.boolValue else { return false }
        return AXUIElementSetAttributeValue(app, manual, kCFBooleanTrue) == .success
    }

    private static func element(_ app: AXUIElement, _ key: String) -> AXUIElement? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, key as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    /// nil means the AX server may need another moment. A real non-editor is a definite stop.
    private static func snapshot(_ app: AXUIElement, observed: inout AXUIElement?) -> PasteFocus? {
        var focused: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(app, kAXFocusedUIElementAttribute as CFString, &focused)
        if status == .attributeUnsupported || status == .notImplemented { return observed == nil ? .unavailable : .noInput }
        guard status == .success, let focused, CFGetTypeID(focused) == AXUIElementGetTypeID() else { return nil }
        let element = focused as! AXUIElement
        if let observed, !CFEqual(observed, element) { return .noInput }
        observed = element
        AXUIElementSetMessagingTimeout(element, 0.025)
        let names = [kAXRoleAttribute, kAXSubroleAttribute, kAXEnabledAttribute, kAXSelectedTextRangeAttribute]
        var values: CFArray?
        guard AXUIElementCopyMultipleAttributeValues(element, names as CFArray, [], &values) == .success,
              let fields = values as? [AnyObject], fields.count == names.count else { return nil }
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
