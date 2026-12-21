import AppKit
import Combine

/// Shows SVGlance's preview when you press Space on an SVG in Finder.
///
/// macOS always uses its own Quick Look for SVG files, on white, and other apps can't replace it. So SVGlance answers
/// the key itself. It only sees keys while Finder is in front, and passes on every one that is not about an SVG.
@MainActor
final class SpaceKey: ObservableObject {
    private static let enabledKey = "spaceShowsSVGs"

    @Published private(set) var isOn = false
    @Published private(set) var needsPermission = false
    let panel = PreviewPanel()

    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var selection: FinderSelection?
    private var permissionTimer: Timer?
    private var followTimer: Timer?
    private var observers: [NSObjectProtocol] = []

    func start() {
        panel.onClose = { [weak self] in
            self?.followTimer?.invalidate()
            self?.followTimer = nil
        }
        if UserDefaults.standard.bool(forKey: Self.enabledKey) { turnOn(asking: false) }
    }

    func set(_ isOn: Bool) {
        UserDefaults.standard.set(isOn, forKey: Self.enabledKey)
        isOn ? turnOn(asking: true) : turnOff()
    }

    private func turnOn(asking: Bool) {
        isOn = true
        // The value of kAXTrustedCheckOptionPrompt, which Swift 6 does not let us read.
        let prompt = ["AXTrustedCheckOptionPrompt": asking] as CFDictionary
        guard AXIsProcessTrustedWithOptions(prompt), makeTap() else {
            // macOS does not say when the permission is given, so look now and then until it is.
            needsPermission = true
            permissionTimer?.invalidate()
            permissionTimer = .scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { if AXIsProcessTrusted() { self?.turnOn(asking: false) } }
            }
            return
        }
        needsPermission = false
        permissionTimer?.invalidate()
        guard observers.isEmpty else { return }
        observers = [NSWorkspace.didActivateApplicationNotification, NSWorkspace.didLaunchApplicationNotification].map { name in
            NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.frontAppChanged() }
            }
        }
        frontAppChanged()
    }

    private func turnOff() {
        isOn = false
        needsPermission = false
        permissionTimer?.invalidate()
        observers.forEach(NSWorkspace.shared.notificationCenter.removeObserver)
        observers = []
        panel.close()
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let tap { CFMachPortInvalidate(tap) }
        (tap, source) = (nil, nil)
    }

    private func frontAppChanged() {
        guard let tap else { return }
        let isFinder = NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder"
        if isFinder, selection == nil || kill(selection!.process, 0) != 0 { selection = FinderSelection() }
        CGEvent.tapEnable(tap: tap, enable: isFinder)
        if !isFinder, panel.isVisible { panel.close() }
    }

    private func makeTap() -> Bool {
        guard tap == nil else { return true }
        let callback: CGEventTapCallBack = { _, type, event, info in
            let key = Unmanaged<SpaceKey>.fromOpaque(info!).takeUnretainedValue()
            // The tap runs on the main run loop.
            nonisolated(unsafe) let event = event
            let isHandled = MainActor.assumeIsolated { key.handle(type, event) }
            return isHandled ? nil : Unmanaged.passUnretained(event)
        }
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: 1 << CGEventType.keyDown.rawValue, callback: callback, userInfo: Unmanaged.passUnretained(self).toOpaque()),
            let source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        else { return false }
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        self.tap = tap
        self.source = source
        return true
    }

    /// True when the key was for SVGlance, so Finder does not get it.
    private func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        guard type == .keyDown else {
            // macOS switches the tap off when it was slow, or when the permission is taken away.
            if AXIsProcessTrusted() { frontAppChanged() } else { turnOff(); turnOn(asking: false) }
            return false
        }
        guard let press = Self.press(event) else { return false }
        let isRepeat = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
        if panel.isVisible {
            if !isRepeat { panel.close() }
            return true
        }
        guard press == .look, !isRepeat, let selection, !selection.hasQuickLookWindow,
              case .file(let url) = selection.answer, url.isSVG
        else { return false }
        panel.show(url)
        followTimer = .scheduledTimer(withTimeInterval: 0.15, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.followSelection() }
        }
        return true
    }

    /// Like Quick Look, the preview follows when you pick another file with the arrow keys or the mouse.
    private func followSelection() {
        guard panel.isVisible, let answer = selection?.answer else { return }
        switch answer {
        case .file(let url) where url.isSVG:
            panel.show(url)
        case .file:
            // Hand over to Apple's Quick Look for the other kinds of files.
            panel.close()
            for isDown in [true, false] {
                CGEvent(keyboardEventSource: nil, virtualKey: Self.spaceKey, keyDown: isDown)?.post(tap: .cghidEventTap)
            }
        case .other:
            panel.close()
        }
    }

    enum Press { case look, escape }
    private static let spaceKey: CGKeyCode = 49

    /// Space and Command-Y, the two keys for Quick Look in Finder, and Escape to close.
    static func press(_ event: CGEvent) -> Press? {
        let modifiers = event.flags.intersection([.maskCommand, .maskShift, .maskAlternate, .maskControl])
        let code = CGKeyCode(event.getIntegerValueField(.keyboardEventKeycode))
        if modifiers.isEmpty, code == spaceKey { return .look }
        if modifiers.isEmpty, code == 53 { return .escape }
        if modifiers == .maskCommand, NSEvent(cgEvent: event)?.charactersIgnoringModifiers == "y" { return .look }
        return nil
    }
}
