import AppKit
import UniformTypeIdentifiers

/// One viewer window: the drawing, the other SVGs in its folder, and the tools.
@MainActor
final class ViewerWindowController: NSWindowController, NSWindowDelegate {
    var onClose: (ViewerWindowController) -> Void = { _ in }
    var onOpen: ([URL]) -> Void = { _ in }
    private(set) var url: URL

    private let keeper: FolderKeeper
    private let canvas = CanvasView()
    private let sidebar = SidebarController()
    private let split = NSSplitViewController()
    private let titleItem = TitleView()
    private let zoomControl = NSSegmentedControl(labels: ["", "Fit", ""], trackingMode: .momentary, target: nil, action: #selector(zoomFromControl))
    private let backdropMenu = NSMenu()
    private var watcher: FolderWatcher?
    private var loadTask: Task<Void, Never>?
    private var shownChange: Date?
    /// While a file loads, the canvas still shows the one before it. That one must not be copied or exported.
    private var isLoading = false
    private var artwork: SVGArtwork? { isLoading ? nil : canvas.artwork }

    init(url: URL, keeper: FolderKeeper) {
        self.url = url
        self.keeper = keeper
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1080, height: 720),
            styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: true)
        super.init(window: window)

        window.delegate = self
        window.minSize = NSSize(width: 640, height: 420)
        window.titleVisibility = .hidden
        window.toolbarStyle = .unified
        window.tabbingMode = .preferred
        window.tabbingIdentifier = "viewer"
        window.isRestorable = false

        let side = NSSplitViewItem(sidebarWithViewController: sidebar)
        side.minimumThickness = 200
        side.maximumThickness = 360
        let main = NSViewController()
        main.view = canvas
        let content = NSSplitViewItem(viewController: main)
        // On macOS 26 the drawing runs under the floating glass. Earlier versions have solid toolbars.
        if #available(macOS 26, *) {
            window.styleMask.insert(.fullSizeContentView)
            window.titlebarAppearsTransparent = true
        }
        split.addSplitViewItem(side)
        split.addSplitViewItem(content)
        split.splitView.autosaveName = "viewer"
        window.contentViewController = split

        let toolbar = NSToolbar(identifier: "viewer")
        toolbar.delegate = self
        toolbar.displayMode = .iconOnly
        window.toolbar = toolbar
        window.setContentSize(NSSize(width: 1080, height: 720))
        window.center()

        canvas.backdrop = Backdrop(rawValue: UserDefaults.standard.string(forKey: "backdrop") ?? "") ?? .automatic
        canvas.onZoomChange = { [weak self] in self?.updateZoom() }
        canvas.onStep = { [weak self] in self?.sidebar.step($0) }
        canvas.onDrop = { [weak self] in self?.onOpen($0) }
        sidebar.onSelect = { [weak self] in self?.open($0) }
        sidebar.onAllowAccess = { [weak self] in self?.allowFolderAccess() }
        window.initialFirstResponder = canvas
        open(url)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    // MARK: Opening

    func open(_ url: URL) {
        let isNewFolder = watcher == nil || url.deletingLastPathComponent() != self.url.deletingLastPathComponent()
        self.url = url
        window?.title = url.lastPathComponent
        window?.representedURL = url
        if isNewFolder { watchFolder() }
        refreshSidebar()
        load(keepingView: false)
    }

    private func load(keepingView: Bool) {
        let url = url
        shownChange = changeDate(of: url)
        loadTask?.cancel()
        if !keepingView {
            isLoading = true
            titleItem.show(url.lastPathComponent, detail: " ")
            window?.toolbar?.validateVisibleItems()
        }
        loadTask = Task {
            let result = await Task.detached { () -> Result<SVGArtwork, SVGProblem> in
                do throws(SVGProblem) { return .success(try SVGArtwork.load(url, limit: SVGArtwork.viewerLimit)) }
                catch { return .failure(error) }
            }.value
            guard !Task.isCancelled else { return }
            isLoading = false
            switch result {
            case .success(let artwork):
                canvas.show(.artwork(artwork), name: url.lastPathComponent, keepingView: keepingView)
                titleItem.show(url.lastPathComponent, detail: "\(artwork.sizeText), \(artwork.byteCount.formatted(.byteCount(style: .file)))")
            case .failure(let problem):
                canvas.show(.message(title: problem.title, detail: problem.detail), name: url.lastPathComponent)
                titleItem.show(url.lastPathComponent, detail: problem == .missing ? "" : fileSizeText(url))
            }
            updateZoom()
            updateBackdropMenu()
            window?.toolbar?.validateVisibleItems()
        }
    }

    private func fileSizeText(_ url: URL) -> String {
        (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize)??.formatted(.byteCount(style: .file)) ?? ""
    }

    private func changeDate(of url: URL) -> Date? {
        (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
    }

    private func refreshSidebar() {
        let folder = url.deletingLastPathComponent()
        let entries = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)
        let files = (entries ?? []).filter(\.isSVG).sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        let current = files.first { $0.lastPathComponent == url.lastPathComponent }
        if let current { url = current }
        sidebar.show(files.isEmpty ? [url] : files, folder: folder, selected: url, needsAccess: entries == nil)
    }

    /// Follows changes, so saving in an editor shows up here right away.
    private func watchFolder() {
        watcher = FolderWatcher(url.deletingLastPathComponent(), latency: 0.2) { [weak self] changed in
            Task { @MainActor in self?.filesChanged(changed) }
        }
    }

    private func filesChanged(_ changed: [URL]) {
        refreshSidebar()
        for item in changed { sidebar.forgetThumbnail(of: item) }
        reloadIfChanged()
    }

    private func reloadIfChanged() {
        if changeDate(of: url) != shownChange { load(keepingView: artwork != nil) }
    }

    func windowDidBecomeKey(_ notification: Notification) { reloadIfChanged() }
    func windowWillClose(_ notification: Notification) {
        loadTask?.cancel()
        watcher = nil
        onClose(self)
    }

    private func allowFolderAccess() {
        let folder = url.deletingLastPathComponent()
        let panel = NSOpenPanel.folders(message: "Choose \(folder.lastPathComponent) to see all its SVGs. Its files get SVGlance icons too.")
        panel.allowsMultipleSelection = false
        // A plain path. With the URL that Finder handed over, the panel opens somewhere else.
        panel.directoryURL = URL(fileURLWithPath: folder.path, isDirectory: true)
        guard let window else { return }
        panel.beginSheetModal(for: window) { [self] response in
            guard response == .OK, let chosen = panel.url else { return }
            guard (folder.path + "/").hasPrefix(chosen.standardizedFileURL.path + "/") else {
                let alert = NSAlert()
                alert.messageText = "\(url.lastPathComponent) is not in \(chosen.lastPathComponent)"
                alert.informativeText = "Choose \(folder.lastPathComponent) to see the files next to it."
                alert.beginSheetModal(for: window) { _ in }
                return
            }
            keeper.add([chosen])
            watchFolder()
            refreshSidebar()
        }
    }

    // MARK: Tools

    private func updateZoom() {
        let geometry = canvas.geometry
        let percent = "\(Int((geometry.scale * 100).rounded())) %"
        zoomControl.setLabel(geometry.isFitted ? "Fit" : percent, forSegment: 1)
        zoomControl.setAccessibilityValue(geometry.isFitted ? "Fitted to window" : percent)
        zoomControl.isEnabled = canvas.artwork != nil
    }

    private func updateBackdropMenu() {
        for item in backdropMenu.items { item.state = item.representedObject as? String == canvas.backdrop.rawValue ? .on : .off }
    }

    @objc func zoomIn(_ sender: Any?) { canvas.zoom(by: 1.25) }
    @objc func zoomOut(_ sender: Any?) { canvas.zoom(by: 0.8) }
    @objc func actualSize(_ sender: Any?) { canvas.zoomToActualSize() }
    @objc func zoomToFit(_ sender: Any?) { canvas.zoomToFit() }
    @objc func toggleFit(_ sender: Any?) { canvas.geometry.isFitted ? canvas.zoomToActualSize() : canvas.zoomToFit() }
    @objc private func zoomFromControl(_ sender: NSSegmentedControl) {
        [zoomOut, toggleFit, zoomIn][sender.selectedSegment](sender)
    }
    @objc func rotateDrawing(_ sender: Any?) { canvas.rotate() }
    @objc func nextFile(_ sender: Any?) { sidebar.step(1) }
    @objc func previousFile(_ sender: Any?) { sidebar.step(-1) }

    @objc func filterFiles(_ sender: Any?) {
        split.splitViewItems[0].animator().isCollapsed = false
        sidebar.focusFilter()
    }

    @objc func chooseBackdrop(_ sender: NSMenuItem) {
        guard let backdrop = (sender.representedObject as? String).flatMap(Backdrop.init) else { return }
        canvas.backdrop = backdrop
        UserDefaults.standard.set(backdrop.rawValue, forKey: "backdrop")
        updateBackdropMenu()
    }

    @objc func showInFinder(_ sender: Any?) { NSWorkspace.shared.activateFileViewerSelecting([url]) }

    @objc func showInfo(_ sender: Any?) {
        let values = try? url.resourceValues(forKeys: [.creationDateKey, .contentModificationDateKey])
        let date = Date.FormatStyle(date: .abbreviated, time: .shortened)
        var rows = [("Name", url.lastPathComponent)]
        if let artwork { rows.append(("Drawing", artwork.sizeText)) }
        rows.append(("File size", fileSizeText(url)))
        if let created = values?.creationDate { rows.append(("Created", created.formatted(date))) }
        if let changed = values?.contentModificationDate { rows.append(("Changed", changed.formatted(date))) }
        rows.append(("Folder", (url.deletingLastPathComponent().path as NSString).abbreviatingWithTildeInPath))

        let grid = NSGridView(views: rows.map { name, value in
            let nameLabel = NSTextField(labelWithString: name), valueLabel = NSTextField(wrappingLabelWithString: value)
            nameLabel.textColor = .secondaryLabelColor
            valueLabel.isSelectable = true
            valueLabel.preferredMaxLayoutWidth = 240
            return [nameLabel, valueLabel]
        })
        grid.column(at: 0).xPlacement = .trailing
        grid.rowSpacing = 6
        grid.columnSpacing = 10
        let controller = NSViewController()
        controller.view = NSView()
        grid.translatesAutoresizingMaskIntoConstraints = false
        controller.view.addSubview(grid)
        NSLayoutConstraint.activate([
            grid.topAnchor.constraint(equalTo: controller.view.topAnchor, constant: 16),
            grid.bottomAnchor.constraint(equalTo: controller.view.bottomAnchor, constant: -16),
            grid.leadingAnchor.constraint(equalTo: controller.view.leadingAnchor, constant: 18),
            grid.trailingAnchor.constraint(equalTo: controller.view.trailingAnchor, constant: -18),
        ])
        let popover = NSPopover()
        popover.contentViewController = controller
        popover.behavior = .transient
        let anchor = (sender as? NSButton) ?? titleItem
        popover.show(relativeTo: anchor.bounds, of: anchor, preferredEdge: .minY)
    }

    @objc func exportPNG(_ sender: Any?) {
        guard let artwork, let window else { return }
        let turns = canvas.geometry.quarterTurns
        let picker = NSPopUpButton()
        picker.addItems(withTitles: PNGSize.allCases.map { $0.title(for: artwork.size) })
        picker.selectItem(at: 1)
        picker.setAccessibilityLabel("Size")
        let row = NSStackView(views: [NSTextField(labelWithString: "Size:"), picker])
        row.edgeInsets = NSEdgeInsets(top: 12, left: 20, bottom: 12, right: 20)

        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = url.deletingPathExtension().lastPathComponent
        panel.accessoryView = row
        panel.beginSheetModal(for: window) { response in
            guard response == .OK, let target = panel.url else { return }
            let side = PNGSize.allCases[picker.indexOfSelectedItem].longestSide(for: artwork.size)
            Task {
                do {
                    try await Task.detached {
                        guard let png = artwork.pngData(longestSide: side, quarterTurns: turns) else { throw CocoaError(.fileWriteUnknown) }
                        try png.write(to: target, options: .atomic)
                    }.value
                } catch {
                    NSAlert(error: error).beginSheetModal(for: window) { _ in }
                }
            }
        }
    }

    @objc func copy(_ sender: Any?) {
        guard let artwork,
              let png = artwork.pngData(longestSide: PNGSize.px1024.longestSide(for: artwork.size), quarterTurns: canvas.geometry.quarterTurns)
        else { return NSSound.beep() }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setData(png, forType: .png)
    }

    @objc func copyCode(_ sender: Any?) {
        guard let data = try? Data(contentsOf: url), let text = String(data: data, encoding: .utf8) ?? String(data: data, encoding: .utf16)
        else { return NSSound.beep() }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }
}

extension ViewerWindowController: NSMenuItemValidation, NSToolbarItemValidation {
    private static let needsArtwork: Set<Selector> = [
        #selector(zoomIn), #selector(zoomOut), #selector(actualSize), #selector(zoomToFit), #selector(toggleFit), #selector(rotateDrawing),
        #selector(exportPNG), #selector(copy(_:)),
    ]

    private func isAllowed(_ action: Selector?) -> Bool {
        guard let action, Self.needsArtwork.contains(action) else { return true }
        return artwork != nil
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        if item.action == #selector(chooseBackdrop) {
            item.state = item.representedObject as? String == canvas.backdrop.rawValue ? .on : .off
        }
        return isAllowed(item.action)
    }

    func validateToolbarItem(_ item: NSToolbarItem) -> Bool { isAllowed(item.action) }
}

extension ViewerWindowController: NSToolbarDelegate {
    private static let title = NSToolbarItem.Identifier("title")
    private static let zoom = NSToolbarItem.Identifier("zoom")
    private static let turn = NSToolbarItem.Identifier("rotate")
    private static let backdrop = NSToolbarItem.Identifier("backdrop")
    private static let info = NSToolbarItem.Identifier("info")
    private static let export = NSToolbarItem.Identifier("export")

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [.toggleSidebar, .sidebarTrackingSeparator, Self.title, .flexibleSpace, Self.zoom, .space, Self.turn, Self.backdrop, .space, Self.info, Self.export]
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] { toolbarDefaultItemIdentifiers(toolbar) }

    func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier id: NSToolbarItem.Identifier, willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
        switch id {
        case Self.title:
            let item = NSToolbarItem(itemIdentifier: id)
            item.view = titleItem
            item.label = "Name"
            item.visibilityPriority = .low
            return item
        case Self.zoom:
            let item = NSToolbarItem(itemIdentifier: id)
            zoomControl.target = self
            zoomControl.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
            for (index, name) in [(0, "Zoom Out"), (2, "Zoom In")] {
                zoomControl.setImage(NSImage(systemSymbolName: index == 0 ? "minus" : "plus", accessibilityDescription: name), forSegment: index)
                zoomControl.setToolTip(name, forSegment: index)
                zoomControl.setWidth(34, forSegment: index)
            }
            zoomControl.setWidth(62, forSegment: 1)
            zoomControl.setToolTip("Switch between fitted and actual size", forSegment: 1)
            zoomControl.setAccessibilityLabel("Zoom")
            item.view = zoomControl
            item.label = "Zoom"
            return item
        case Self.turn: return button(id.rawValue, "Rotate", "rotate.right", #selector(rotateDrawing))
        case Self.info: return button(id.rawValue, "Info", "info.circle", #selector(showInfo))
        case Self.export: return button(id.rawValue, "Export as PNG", "square.and.arrow.up", #selector(exportPNG))
        case Self.backdrop:
            let item = NSMenuToolbarItem(itemIdentifier: id)
            item.image = NSImage(systemSymbolName: "circle.lefthalf.filled", accessibilityDescription: "Background")
            item.label = "Background"
            item.toolTip = "Background"
            item.showsIndicator = false
            Self.addBackdropItems(to: backdropMenu, target: self)
            item.menu = backdropMenu
            updateBackdropMenu()
            return item
        default: return nil
        }
    }

    static func addBackdropItems(to menu: NSMenu, target: AnyObject?) {
        for backdrop in Backdrop.allCases {
            let item = menu.addItem(withTitle: backdrop.title, action: #selector(chooseBackdrop), keyEquivalent: "")
            item.representedObject = backdrop.rawValue
            item.target = target
        }
    }

    private func button(_ id: String, _ label: String, _ symbol: String, _ action: Selector) -> NSToolbarItem {
        let item = NSToolbarItem(itemIdentifier: .init(id))
        item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: label)
        item.label = label
        item.toolTip = label
        item.isBordered = true
        item.target = self
        item.action = action
        return item
    }
}

/// The file name and size. A toolbar item gets the system's glass behind it, so the text stays readable on
/// any backdrop, which the normal window title does not.
private final class TitleView: NSView {
    private let name = NSTextField(labelWithString: "")
    private let detail = NSTextField(labelWithString: "")

    init() {
        super.init(frame: .zero)
        name.font = .systemFont(ofSize: 13, weight: .semibold)
        name.lineBreakMode = .byTruncatingMiddle
        detail.font = .systemFont(ofSize: 10.5)

        let stack = NSStackView(views: [name, detail])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 0
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            heightAnchor.constraint(equalToConstant: 34),
            widthAnchor.constraint(lessThanOrEqualToConstant: 260),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func show(_ text: String, detail: String) {
        name.stringValue = text
        self.detail.stringValue = detail
        self.detail.isHidden = detail.isEmpty
    }
}
