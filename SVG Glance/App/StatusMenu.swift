import AppKit

/// The menu bar item. A plain menu, so it looks right, works with the keyboard and with VoiceOver for free.
@MainActor
final class StatusMenu: NSObject, NSMenuDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let keeper: FolderKeeper
    private let updates: UpdateChecker
    private unowned let app: AppDelegate
    private var summaryItem: NSMenuItem?

    init(app: AppDelegate, keeper: FolderKeeper, updates: UpdateChecker) {
        self.app = app
        self.keeper = keeper
        self.updates = updates
        super.init()
        let image = NSImage(named: "MenuBarIcon")
        image?.isTemplate = true
        image?.accessibilityDescription = "SVGlance"
        item.button?.image = image
        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
    }

    #if DEBUG
    func open(_ appearance: NSAppearance?) {
        item.menu?.appearance = appearance
        item.menu?.popUp(positioning: nil, at: NSPoint(x: 400, y: 900), in: nil)
    }
    #endif

    func refreshSummary() { summaryItem?.title = keeper.summary }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        summaryItem = menu.addItem(withTitle: keeper.summary, action: nil, keyEquivalent: "")
        if let release = updates.newRelease {
            add("SVGlance \(release.version) Is Ready…", #selector(download), to: menu)
        }
        menu.addItem(.separator())
        menu.addItem(withTitle: "Open SVG…", action: #selector(AppDelegate.openDocument), keyEquivalent: "o").target = app
        menu.addItem(.separator())
        for folder in keeper.folders {
            let entry = menu.addItem(withTitle: folder.name, action: nil, keyEquivalent: "")
            entry.toolTip = folder.shortPath
            entry.submenu = submenu(for: folder)
        }
        menu.addItem(withTitle: "Add Folder…", action: #selector(AppDelegate.addFolder), keyEquivalent: "").target = app
        menu.addItem(.separator())
        menu.addItem(withTitle: "Settings…", action: #selector(AppDelegate.showSettings), keyEquivalent: ",").target = app
        add("Check for Updates…", #selector(checkForUpdates), to: menu)
        add("Report a Problem…", #selector(report), to: menu)
        menu.addItem(withTitle: "About SVGlance", action: #selector(AppDelegate.showAbout), keyEquivalent: "").target = app
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit SVGlance", action: #selector(NSApplication.terminate), keyEquivalent: "q")
    }

    private func submenu(for folder: FolderStore.Folder) -> NSMenu {
        let menu = NSMenu()
        guard folder.isAvailable else {
            menu.addItem(withTitle: "Not Connected", action: nil, keyEquivalent: "")
            menu.addItem(.separator())
            add("Stop Watching", #selector(stop), to: menu, folder)
            return menu
        }
        add("Show in Finder", #selector(reveal), to: menu, folder)
        add("Update Icons", #selector(update), to: menu, folder)
        menu.addItem(.separator())
        add("Stop Watching", #selector(stop), to: menu, folder)
        add("Stop Watching and Remove Icons", #selector(stopAndRemove), to: menu, folder)
        return menu
    }

    private func add(_ title: String, _ action: Selector, to menu: NSMenu, _ folder: FolderStore.Folder? = nil) {
        let entry = menu.addItem(withTitle: title, action: action, keyEquivalent: "")
        entry.target = self
        entry.representedObject = folder
    }

    private func folder(_ sender: NSMenuItem) -> FolderStore.Folder { sender.representedObject as! FolderStore.Folder }

    @objc private func reveal(_ sender: NSMenuItem) { NSWorkspace.shared.open(folder(sender).url) }
    @objc private func update(_ sender: NSMenuItem) { keeper.updateIcons(in: folder(sender)) }
    @objc private func stop(_ sender: NSMenuItem) { keeper.remove(folder(sender), removingIcons: false) }
    @objc private func stopAndRemove(_ sender: NSMenuItem) { keeper.remove(folder(sender), removingIcons: true) }
    @objc private func checkForUpdates() { updates.checkNow() }
    @objc private func download() { updates.openNewRelease() }
    @objc private func report() { NSWorkspace.shared.open(Links.report) }
}
