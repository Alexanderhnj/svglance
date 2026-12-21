import AppKit

/// The menu bar item. A plain menu, so it looks right, works with the keyboard and with VoiceOver for free.
@MainActor
final class StatusMenu: NSObject, NSMenuDelegate {
    static let visibleKey = "showsMenuBarIcon"

    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let keeper: FolderKeeper
    private let updater: Updater
    private unowned let app: AppDelegate
    private var summaryItem: NSMenuItem?

    init(app: AppDelegate, keeper: FolderKeeper, updater: Updater) {
        self.app = app
        self.keeper = keeper
        self.updater = updater
        super.init()
        let image = NSImage(named: "MenuBarIcon")
        image?.isTemplate = true
        image?.accessibilityDescription = "SVGlance"
        item.button?.image = image
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        item.isVisible = UserDefaults.standard.bool(forKey: Self.visibleKey)
    }

    #if DEBUG
    func open(_ appearance: NSAppearance?) {
        item.menu?.appearance = appearance
        item.menu?.popUp(positioning: nil, at: NSPoint(x: 400, y: 900), in: nil)
    }
    #endif

    func refresh() {
        summaryItem?.title = keeper.summary
        let isVisible = UserDefaults.standard.bool(forKey: Self.visibleKey)
        if item.isVisible != isVisible { item.isVisible = isVisible }
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        summaryItem = menu.addItem(withTitle: keeper.summary, action: nil, keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Open SVG…", action: #selector(AppDelegate.openDocument), keyEquivalent: "o").target = app
        menu.addItem(withTitle: "Settings…", action: #selector(AppDelegate.showSettings), keyEquivalent: ",").target = app
        menu.addItem(.separator())
        if updater.isAvailable { add("Check for Updates…", #selector(checkForUpdates), to: menu) }
        add("Report a Problem…", #selector(report), to: menu)
        menu.addItem(withTitle: "About SVGlance", action: #selector(AppDelegate.showAbout), keyEquivalent: "").target = app
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit SVGlance", action: #selector(NSApplication.terminate), keyEquivalent: "q")
    }

    private func add(_ title: String, _ action: Selector, to menu: NSMenu) {
        menu.addItem(withTitle: title, action: action, keyEquivalent: "").target = self
    }

    @objc private func checkForUpdates() { updater.checkNow() }
    @objc private func report() { NSWorkspace.shared.open(Links.report) }
}
