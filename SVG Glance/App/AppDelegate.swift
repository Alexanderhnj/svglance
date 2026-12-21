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
    private static let welcomedKey = "SVGlanceDidShowFolderOnboarding"

    private let keeper = FolderKeeper()
    private let updates = UpdateChecker()
    private var statusMenu: StatusMenu?
    private var viewers: [ViewerWindowController] = []
    private var windows: [String: NSWindow] = [:]
    private var closeObserver: NSObjectProtocol?
    private var statusObserver: AnyCancellable?

    func applicationWillFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        NSApp.mainMenu = MainMenu.make()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let menu = StatusMenu(app: self, keeper: keeper, updates: updates)
        statusMenu = menu
        statusObserver = keeper.objectWillChange.receive(on: RunLoop.main).sink { [weak menu] in menu?.refreshSummary() }
        closeObserver = NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: nil, queue: .main) { [weak self] _ in
            // The window still counts as open until this has finished.
            Task { @MainActor in self?.updateDockIcon() }
        }
        keeper.start()

        #if DEBUG
        if openTestWindow() { return }
        #endif
        updates.start()
        // Files opened from Finder arrive before this, and then the file is what the user wants to see.
        if viewers.isEmpty, keeper.folders.isEmpty, !UserDefaults.standard.bool(forKey: Self.welcomedKey) { showWelcome() }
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
            let viewer = ViewerWindowController(url: url, keeper: keeper)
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

    // MARK: Folders and other windows

    @objc func addFolder(_ sender: Any?) {
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSOpenPanel.folders(message: "Choose folders with SVG files. SVGlance gives the files icons you can see.")
        if panel.runModal() == .OK {
            keeper.add(panel.urls)
            windows["welcome"]?.close()
        }
    }

    @objc func showSettings(_ sender: Any?) {
        show("settings", title: "SVGlance Settings") { SettingsView(keeper: self.keeper, addFolder: { self.addFolder(nil) }) }
    }

    private func showWelcome() {
        show("welcome", title: "Welcome to SVGlance") {
            WelcomeView(addFolder: { self.addFolder(nil) }, close: { self.windows["welcome"]?.close() })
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
            window.center()
            windows[id] = window
        }
        windows[id]?.makeKeyAndOrderFront(nil)
        bringForward()
    }

    /// SVGlance lives in the menu bar. It only has a Dock icon and menus while one of its windows is open.
    private func updateDockIcon() {
        let hasWindow = !viewers.isEmpty || windows.values.contains(where: \.isVisible)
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

extension NSOpenPanel {
    static func folders(message: String) -> NSOpenPanel {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.message = message
        panel.prompt = "Choose"
        return panel
    }
}
