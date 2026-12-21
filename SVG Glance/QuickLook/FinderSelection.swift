import AppKit

/// Reads which file is selected in Finder, through the Accessibility permission.
@MainActor
struct FinderSelection {
    enum Answer: Equatable {
        case file(URL)
        /// Nothing, several files, or a place where Space means something else, such as a file name being edited.
        case other
    }

    private let finder: AXUIElement
    let process: pid_t

    init?() {
        guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first else { return nil }
        process = app.processIdentifier
        finder = AXUIElementCreateApplication(process)
        // A busy Finder must never make the keyboard feel slow.
        AXUIElementSetMessagingTimeout(finder, 0.25)
    }

    var answer: Answer {
        guard let focus: AXUIElement = Self.value(of: finder, kAXFocusedUIElementAttribute),
              let role: String = Self.value(of: focus, kAXRoleAttribute)
        else { return .other }
        let attribute: String
        switch role {
        case kAXListRole: attribute = kAXSelectedChildrenAttribute
        case kAXOutlineRole: attribute = kAXSelectedRowsAttribute
        default: return .other
        }
        guard let selected: [AXUIElement] = Self.value(of: focus, attribute), selected.count == 1,
              let url = Self.file(in: selected[0], depth: 3)
        else { return .other }
        return .file(url)
    }

    /// Whether Apple's Quick Look window is open. Then the keys belong to it.
    var hasQuickLookWindow: Bool {
        let windows: [AXUIElement] = Self.value(of: finder, kAXWindowsAttribute) ?? []
        return windows.contains { (Self.value(of: $0, kAXSubroleAttribute) as String?) == "Quick Look" }
    }

    /// The file is on the icon or on the name, depending on the view.
    private static func file(in element: AXUIElement, depth: Int) -> URL? {
        if let url: URL = value(of: element, kAXURLAttribute) { return (url as NSURL).filePathURL ?? url }
        guard depth > 0, let children: [AXUIElement] = value(of: element, kAXChildrenAttribute) else { return nil }
        for child in children.prefix(4) {
            if let url = file(in: child, depth: depth - 1) { return url }
        }
        return nil
    }

    private static func value<Value>(of element: AXUIElement, _ name: String) -> Value? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value as? Value
    }
}
