import AppKit

/// A window like Quick Look's, but on a background the drawing stands out on. Finder keeps the keyboard.
@MainActor
final class PreviewPanel: NSObject, NSWindowDelegate {
    var onOpen: (URL) -> Void = { _ in }
    var onClose: () -> Void = {}
    private(set) var url: URL?

    private let panel: NSPanel
    private let preview = PreviewView()
    private let message = NSTextField(wrappingLabelWithString: "")
    private var task: Task<Void, Never>?

    var isVisible: Bool { url != nil }

    override init() {
        panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 640, height: 480),
            styleMask: [.titled, .closable, .resizable, .nonactivatingPanel], backing: .buffered, defer: true)
        super.init()
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        for button in [NSWindow.ButtonType.miniaturizeButton, .zoomButton] { panel.standardWindowButton(button)?.isHidden = true }
        panel.isMovableByWindowBackground = true
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        panel.animationBehavior = .utilityWindow
        panel.delegate = self
        panel.contentView = preview

        message.isHidden = true
        message.translatesAutoresizingMaskIntoConstraints = false
        preview.addSubview(message)
        NSLayoutConstraint.activate([
            message.centerXAnchor.constraint(equalTo: preview.centerXAnchor),
            message.centerYAnchor.constraint(equalTo: preview.centerYAnchor),
            message.widthAnchor.constraint(lessThanOrEqualTo: preview.widthAnchor, constant: -48),
        ])

        let button = NSButton(title: "Open in SVGlance", target: self, action: #selector(open))
        button.controlSize = .small
        button.bezelStyle = .rounded
        button.sizeToFit()
        let holder = NSView(frame: NSRect(x: 0, y: 0, width: button.frame.width + 10, height: 28))
        button.setFrameOrigin(NSPoint(x: 0, y: (28 - button.frame.height) / 2))
        holder.addSubview(button)
        let accessory = NSTitlebarAccessoryViewController()
        accessory.layoutAttribute = .trailing
        accessory.view = holder
        panel.addTitlebarAccessoryViewController(accessory)
    }

    func show(_ url: URL) {
        guard url != self.url else { return }
        self.url = url
        task?.cancel()
        task = Task {
            let result = await Task.detached(priority: .userInitiated) { () -> Result<SVGArtwork, SVGProblem> in
                do throws(SVGProblem) { return .success(try SVGArtwork.load(url, limit: SVGArtwork.viewerLimit)) }
                catch { return .failure(error) }
            }.value
            guard !Task.isCancelled else { return }
            present(url, result)
        }
    }

    func close() { panel.close() }

    func windowWillClose(_ notification: Notification) {
        task?.cancel()
        url = nil
        preview.artwork = nil
        onClose()
    }

    private func present(_ url: URL, _ result: Result<SVGArtwork, SVGProblem>) {
        panel.title = url.lastPathComponent
        preview.setAccessibilityLabel(url.lastPathComponent)
        var size = CGSize(width: 480, height: 280)
        switch result {
        case .success(let artwork):
            preview.artwork = artwork
            message.isHidden = true
            size = PreviewView.comfortableSize(for: artwork.size)
        case .failure(let problem):
            preview.artwork = nil
            let text = NSMutableAttributedString(string: problem.title + "\n", attributes: [.font: NSFont.boldSystemFont(ofSize: 15)])
            text.append(NSAttributedString(string: problem.detail, attributes: [.font: NSFont.systemFont(ofSize: 13)]))
            let style = NSMutableParagraphStyle()
            style.alignment = .center
            style.paragraphSpacing = 4
            text.addAttributes([.paragraphStyle: style, .foregroundColor: NSColor.labelColor], range: NSRange(location: 0, length: text.length))
            message.attributedStringValue = text
            message.isHidden = false
        }
        place(panel.frameRect(forContentRect: CGRect(origin: .zero, size: size)).size)
        panel.orderFrontRegardless()
    }

    /// In the middle of the screen the first time. After that it stays where it is, and only changes size.
    private func place(_ size: CGSize) {
        guard let screen = (panel.isVisible ? panel.screen : NSScreen.main)?.visibleFrame else { return }
        let size = CGSize(width: min(size.width, screen.width * 0.8), height: min(size.height, screen.height * 0.8))
        let middle = panel.isVisible ? CGPoint(x: panel.frame.midX, y: panel.frame.midY) : CGPoint(x: screen.midX, y: screen.midY)
        var frame = CGRect(x: middle.x - size.width / 2, y: middle.y - size.height / 2, width: size.width, height: size.height)
        frame.origin.x = min(max(frame.minX, screen.minX), screen.maxX - frame.width)
        frame.origin.y = min(max(frame.minY, screen.minY), screen.maxY - frame.height)
        panel.setFrame(frame.integral, display: true)
    }

    @objc private func open() {
        guard let url else { return }
        panel.close()
        onOpen(url)
    }
}
