import AppKit

/// The list of SVG files next to the open one.
@MainActor
final class SidebarController: NSViewController, NSTableViewDataSource, NSTableViewDelegate, NSSearchFieldDelegate {
    var onSelect: (URL) -> Void = { _ in }
    var onAllowAccess: () -> Void = {}

    private(set) var files: [URL] = []
    private var shown: [URL] = []
    private var selected: URL?
    private let table = NSTableView()
    private let search = NSSearchField()
    private let folderLabel = NSTextField(labelWithString: "")
    private let emptyLabel = NSTextField(wrappingLabelWithString: "")
    private let accessBox = NSStackView()
    private let accessLabel = NSTextField(wrappingLabelWithString: "")
    private var thumbnails: [URL: NSImage] = [:]
    private var isSelecting = false

    override func loadView() {
        table.addTableColumn(NSTableColumn(identifier: .init("file")))
        table.headerView = nil
        table.style = .sourceList
        table.rowHeight = 40
        table.dataSource = self
        table.delegate = self
        table.allowsEmptySelection = true
        table.setAccessibilityLabel("SVG files")

        let scroll = NSScrollView()
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false

        search.placeholderString = "Filter"
        search.delegate = self
        search.sendsSearchStringImmediately = true

        folderLabel.font = .systemFont(ofSize: 11, weight: .semibold)
        folderLabel.textColor = .secondaryLabelColor
        folderLabel.lineBreakMode = .byTruncatingMiddle

        emptyLabel.alignment = .center
        emptyLabel.textColor = .secondaryLabelColor
        emptyLabel.isHidden = true

        accessLabel.font = .systemFont(ofSize: 11)
        accessLabel.textColor = .secondaryLabelColor
        accessBox.orientation = .vertical
        accessBox.alignment = .leading
        accessBox.setViews([accessLabel, NSButton(title: "Allow Access…", target: self, action: #selector(allowAccess))], in: .top)

        let view = NSView()
        for item in [search, folderLabel, scroll, emptyLabel, accessBox] {
            item.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(item)
        }
        let safe = view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([
            search.topAnchor.constraint(equalTo: safe.topAnchor, constant: 8),
            search.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 10),
            search.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -10),
            folderLabel.topAnchor.constraint(equalTo: search.bottomAnchor, constant: 12),
            folderLabel.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 18),
            folderLabel.trailingAnchor.constraint(lessThanOrEqualTo: safe.trailingAnchor, constant: -10),
            scroll.topAnchor.constraint(equalTo: folderLabel.bottomAnchor, constant: 2),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: accessBox.topAnchor, constant: -8),
            emptyLabel.topAnchor.constraint(equalTo: folderLabel.bottomAnchor, constant: 28),
            emptyLabel.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 18),
            emptyLabel.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -18),
            accessBox.leadingAnchor.constraint(equalTo: safe.leadingAnchor, constant: 18),
            accessBox.trailingAnchor.constraint(equalTo: safe.trailingAnchor, constant: -14),
            accessBox.bottomAnchor.constraint(equalTo: safe.bottomAnchor, constant: -14),
        ])
        self.view = view
    }

    @objc private func allowAccess() { onAllowAccess() }

    func show(_ files: [URL], folder: URL, selected: URL, needsAccess: Bool) {
        _ = view
        if files != self.files { thumbnails = thumbnails.filter { files.contains($0.key) } }
        self.files = files
        self.selected = selected
        let name = FileManager.default.displayName(atPath: folder.path)
        folderLabel.stringValue = name
        accessBox.isHidden = !needsAccess
        accessLabel.stringValue = "Allow access to \(name) to flip through all its SVGs here."
        reload()
    }

    /// Draws the thumbnail again after the file changed.
    func forgetThumbnail(of url: URL) {
        thumbnails[url] = nil
        if let row = shown.firstIndex(of: url) { table.reloadData(forRowIndexes: [row], columnIndexes: [0]) }
    }

    func step(_ offset: Int) {
        guard !shown.isEmpty else { return }
        let current = selected.flatMap(shown.firstIndex) ?? (offset > 0 ? -1 : shown.count)
        let next = min(max(current + offset, 0), shown.count - 1)
        if next != current { onSelect(shown[next]) }
    }

    func focusFilter() { view.window?.makeFirstResponder(search) }

    private func reload() {
        let filter = search.stringValue
        shown = filter.isEmpty ? files : files.filter { $0.lastPathComponent.localizedCaseInsensitiveContains(filter) }
        emptyLabel.isHidden = !shown.isEmpty
        emptyLabel.stringValue = "No file name has “\(filter)” in it."
        isSelecting = true
        table.reloadData()
        if let row = selected.flatMap(shown.firstIndex) {
            table.selectRowIndexes([row], byExtendingSelection: false)
            table.scrollRowToVisible(row)
        }
        isSelecting = false
    }

    func controlTextDidChange(_ notification: Notification) { reload() }

    func numberOfRows(in tableView: NSTableView) -> Int { shown.count }

    func tableViewSelectionDidChange(_ notification: Notification) {
        guard !isSelecting, shown.indices.contains(table.selectedRow), shown[table.selectedRow] != selected else { return }
        onSelect(shown[table.selectedRow])
    }

    func tableView(_ tableView: NSTableView, viewFor column: NSTableColumn?, row: Int) -> NSView? {
        let identifier = NSUserInterfaceItemIdentifier("cell")
        let cell = tableView.makeView(withIdentifier: identifier, owner: nil) as? FileCell ?? FileCell(identifier: identifier)
        let url = shown[row]
        cell.show(url, thumbnail: thumbnails[url]) { [weak self] image in self?.thumbnails[url] = image }
        return cell
    }
}

private final class FileCell: NSTableCellView {
    private var task: Task<Void, Never>?

    init(identifier: NSUserInterfaceItemIdentifier) {
        super.init(frame: .zero)
        self.identifier = identifier
        let image = NSImageView(), label = NSTextField(labelWithString: "")
        label.lineBreakMode = .byTruncatingMiddle
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        for item in [image, label] {
            item.translatesAutoresizingMaskIntoConstraints = false
            addSubview(item)
        }
        imageView = image
        textField = label
        NSLayoutConstraint.activate([
            image.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 2),
            image.centerYAnchor.constraint(equalTo: centerYAnchor),
            image.widthAnchor.constraint(equalToConstant: 30),
            image.heightAnchor.constraint(equalToConstant: 30),
            label.leadingAnchor.constraint(equalTo: image.trailingAnchor, constant: 8),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    func show(_ url: URL, thumbnail: NSImage?, onLoad: @escaping @MainActor (NSImage) -> Void) {
        task?.cancel()
        textField?.stringValue = url.lastPathComponent
        toolTip = url.lastPathComponent
        imageView?.image = thumbnail
        guard thumbnail == nil else { return }
        task = Task { [weak self] in
            // Rows that only fly by while scrolling are never drawn.
            try? await Task.sleep(for: .milliseconds(30))
            guard !Task.isCancelled else { return }
            let bitmap = await ThumbnailRenderer.shared.bitmap(for: url)
            guard !Task.isCancelled else { return }
            let image = bitmap.map { NSImage(cgImage: $0.image, size: NSSize(width: 30, height: 30)) }
                ?? NSImage(systemSymbolName: "exclamationmark.triangle", accessibilityDescription: "Can’t be drawn")!
            onLoad(image)
            self?.imageView?.image = image
        }
    }
}

private actor ThumbnailRenderer {
    static let shared = ThumbnailRenderer()

    struct Bitmap: @unchecked Sendable { let image: CGImage }

    func bitmap(for url: URL) -> Bitmap? {
        guard !Task.isCancelled, let artwork = try? SVGArtwork.load(url, limit: SVGArtwork.iconLimit) else { return nil }
        return IconTile.bitmap(artwork, pixels: 60).map(Bitmap.init)
    }
}
