import AppKit
import Combine
import SwiftUI
import UniformTypeIdentifiers

@main
enum Main {
    @MainActor
    static func main() {
        let delegate = AppDelegate()
        NSApplication.shared.delegate = delegate
        withExtendedLifetime(delegate) { NSApplication.shared.run() }
    }
}

/// Starts everything, and opens the windows.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private static let welcomedKey = "welcomed"

    private let keeper = FolderKeeper()
    private let spaceKey = SpaceKey()
    private let updater = Updater()
    private var statusMenu: StatusMenu?
    private var viewers: [ViewerWindowController] = []
    private var windows: [String: NSWindow] = [:]
    private var closeObserver: NSObjectProtocol?
    private var observers: Set<AnyCancellable> = []

    func applicationWillFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        NSApp.mainMenu = MainMenu.make()
        UserDefaults.standard.register(defaults: [StatusMenu.visibleKey: true])
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let menu = StatusMenu(app: self, keeper: keeper, updater: updater)
        statusMenu = menu
        keeper.objectWillChange.receive(on: RunLoop.main).sink { [weak menu] in menu?.refresh() }.store(in: &observers)
        NotificationCenter.default.publisher(for: UserDefaults.didChangeNotification).receive(on: RunLoop.main)
            .sink { [weak menu] _ in menu?.refresh() }.store(in: &observers)
        updater.isBusy = { [weak self] in self?.hasWindow ?? false }
        spaceKey.panel.onOpen = { [weak self] in self?.open([$0]) }
        closeObserver = NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: nil, queue: .main) { [weak self] _ in
            // The window still counts as open until this has finished.
            Task { @MainActor in
                self?.updateDockIcon()
                self?.updater.installIfWaiting()
            }
        }
        keeper.start()
        spaceKey.start()

        #if DEBUG
        if openTestWindow() { return }
        #endif
        updater.start()
        // Files opened from Finder arrive before this, and then the file is what the user wants to see.
        if viewers.isEmpty, !keeper.isActive, !UserDefaults.standard.bool(forKey: Self.welcomedKey) { showWelcome() }
        UserDefaults.standard.set(true, forKey: Self.welcomedKey)
    }

    /// Opening the app again from Finder or Spotlight shows something, even if the menu bar icon is hidden.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if !hasVisibleWindows { showSettings(nil) }
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    // MARK: Viewer

    func application(_ application: NSApplication, open urls: [URL]) { open(urls) }

    private func open(_ urls: [URL]) {
        for url in urls.filter(\.isSVG).prefix(20) {
            if let viewer = viewers.first(where: { $0.url.standardizedFileURL == url.standardizedFileURL }) {
                viewer.showWindow(nil)
                continue
            }
            let viewer = ViewerWindowController(url: url)
            viewer.onClose = { [weak self] closed in self?.viewers.removeAll { $0 === closed } }
            viewer.onOpen = { [weak self] in self?.open($0) }
            viewers.append(viewer)
            viewer.showWindow(nil)
        }
        bringForward()
    }

    @objc func openDocument(_ sender: Any?) {
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.svg]
        panel.allowsMultipleSelection = true
        if panel.runModal() == .OK { open(panel.urls) }
    }

    // MARK: Other windows

    @objc func showSettings(_ sender: Any?) {
        show("settings", title: "SVGlance Settings") {
            SettingsView(keeper: self.keeper, spaceKey: self.spaceKey, updater: self.updater)
        }
    }

    private func showWelcome() {
        show("welcome", title: "Welcome to SVGlance") {
            WelcomeView(
                turnOn: { self.keeper.coverHome(); self.windows["welcome"]?.close() },
                choose: { self.windows["welcome"]?.close(); self.showSettings(nil) },
                useSpaceKey: { self.spaceKey.set(true) })
        }
        windows["welcome"]?.titleVisibility = .hidden
        windows["welcome"]?.titlebarAppearsTransparent = true
    }

    @objc func showAbout(_ sender: Any?) {
        func link(_ text: String, _ url: URL) -> NSAttributedString {
            NSAttributedString(string: text, attributes: [.link: url, .font: NSFont.systemFont(ofSize: 11)])
        }
        let credits = NSMutableAttributedString()
        credits.append(link("Source code", Links.project))
        credits.append(NSAttributedString(string: "    "))
        credits.append(link("Privacy", Links.privacy))
        credits.append(NSAttributedString(string: "    "))
        credits.append(link("Report a problem", Links.report))
        let centred = NSMutableParagraphStyle()
        centred.alignment = .center
        credits.addAttribute(.paragraphStyle, value: centred, range: NSRange(location: 0, length: credits.length))
        NSApp.orderFrontStandardAboutPanel(options: [
            .credits: credits, NSApplication.AboutPanelOptionKey(rawValue: "Copyright"): "Free and open source, MIT license",
        ])
        bringForward()
    }

    private func show(_ id: String, title: String, _ content: () -> some View) {
        if windows[id] == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: content()))
            window.title = title
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.isRestorable = false
            // SwiftUI only finds its size now. Without this the window would grow after it was centred.
            window.layoutIfNeeded()
            if let content = window.contentView { window.setContentSize(content.fittingSize) }
            window.center()
            windows[id] = window
        }
        windows[id]?.makeKeyAndOrderFront(nil)
        bringForward()
    }

    private var hasWindow: Bool { !viewers.isEmpty || windows.values.contains(where: \.isVisible) }

    /// SVGlance lives in the menu bar. It only has a Dock icon and menus while one of its windows is open.
    private func updateDockIcon() {
        NSApp.setActivationPolicy(hasWindow ? .regular : .accessory)
    }

    private func bringForward() {
        updateDockIcon()
        NSApp.activate(ignoringOtherApps: true)
    }

    #if DEBUG
    /// Lets screenshots and manual checks open one window directly, without touching any real settings.
    private func openTestWindow() -> Bool {
        let environment = ProcessInfo.processInfo.environment
        guard let what = environment["SVGLANCE_TEST_OPEN"] else { return false }
        if let dark = environment["SVGLANCE_TEST_DARK"] { NSApp.appearance = NSAppearance(named: dark == "1" ? .darkAqua : .aqua) }
        switch what {
        case "first": showWelcome()
        case "folders": showSettings(nil)
        case "about": showAbout(nil)
        case "popover": DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            NSApp.activate(ignoringOtherApps: true)
            self.statusMenu?.open(NSApp.appearance)
        }
        default: break
        }
        return true
    }
    #endif
}
