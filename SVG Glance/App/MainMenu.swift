import AppKit

/// The menus at the top of the screen while a window is open. They hold every keyboard shortcut.
@MainActor
enum MainMenu {
    static func make() -> NSMenu {
        let main = NSMenu()
        func menu(_ title: String, _ build: (NSMenu) -> Void) -> NSMenu {
            let menu = NSMenu(title: title)
            build(menu)
            main.addItem(withTitle: title, action: nil, keyEquivalent: "").submenu = menu
            return menu
        }
        func add(_ menu: NSMenu, _ title: String, _ action: Selector?, _ key: String = "", _ modifiers: NSEvent.ModifierFlags = .command) {
            menu.addItem(withTitle: title, action: action, keyEquivalent: key).keyEquivalentModifierMask = modifiers
        }
        typealias Viewer = ViewerWindowController

        _ = menu("SVGlance") {
            add($0, "About SVGlance", #selector(AppDelegate.showAbout))
            $0.addItem(.separator())
            add($0, "Settings…", #selector(AppDelegate.showSettings), ",")
            $0.addItem(.separator())
            add($0, "Hide SVGlance", #selector(NSApplication.hide), "h")
            add($0, "Hide Others", #selector(NSApplication.hideOtherApplications), "h", [.command, .option])
            $0.addItem(.separator())
            add($0, "Quit SVGlance", #selector(NSApplication.terminate), "q")
        }
        _ = menu("File") {
            add($0, "Open…", #selector(AppDelegate.openDocument), "o")
            add($0, "Close", #selector(NSWindow.performClose), "w")
            $0.addItem(.separator())
            add($0, "Export as PNG…", #selector(Viewer.exportPNG), "e")
            add($0, "Show in Finder", #selector(Viewer.showInFinder), "r", [.command, .shift])
            add($0, "Get Info", #selector(Viewer.showInfo), "i")
        }
        _ = menu("Edit") {
            add($0, "Cut", #selector(NSText.cut), "x")
            add($0, "Copy", #selector(NSText.copy(_:)), "c")
            add($0, "Copy SVG Code", #selector(Viewer.copyCode), "c", [.command, .option])
            add($0, "Paste", #selector(NSText.paste), "v")
            add($0, "Select All", #selector(NSText.selectAll), "a")
            $0.addItem(.separator())
            add($0, "Filter Files", #selector(Viewer.filterFiles), "f")
        }
        _ = menu("View") {
            add($0, "Zoom In", #selector(Viewer.zoomIn), "+")
            add($0, "Zoom Out", #selector(Viewer.zoomOut), "-")
            add($0, "Actual Size", #selector(Viewer.actualSize), "0")
            add($0, "Zoom to Fit", #selector(Viewer.zoomToFit), "9")
            $0.addItem(.separator())
            add($0, "Rotate", #selector(Viewer.rotateDrawing), "r")
            let backdrops = NSMenu(title: "Background")
            Viewer.addBackdropItems(to: backdrops, target: nil)
            $0.addItem(withTitle: "Background", action: nil, keyEquivalent: "").submenu = backdrops
            $0.addItem(.separator())
            add($0, "Next File", #selector(Viewer.nextFile), "]")
            add($0, "Previous File", #selector(Viewer.previousFile), "[")
            $0.addItem(.separator())
            add($0, "Show or Hide Sidebar", #selector(NSSplitViewController.toggleSidebar), "s", [.command, .control])
            add($0, "Enter Full Screen", #selector(NSWindow.toggleFullScreen), "f", [.command, .control])
        }
        NSApp.windowsMenu = menu("Window") {
            add($0, "Minimize", #selector(NSWindow.performMiniaturize), "m")
            add($0, "Zoom", #selector(NSWindow.performZoom))
        }
        return main
    }
}
