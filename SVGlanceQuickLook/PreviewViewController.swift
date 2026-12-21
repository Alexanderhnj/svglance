import Cocoa
import Quartz

final class PreviewViewController: NSViewController, @preconcurrency QLPreviewingController {
    override func loadView() {
        view = PreviewView(frame: NSRect(x: 0, y: 0, width: 800, height: 600))
    }

    func preparePreviewOfFile(at url: URL) async throws {
        let artwork = try await Task.detached { try SVGArtwork.load(url, limit: SVGArtwork.iconLimit) }.value
        (view as? PreviewView)?.artwork = artwork
        view.setAccessibilityLabel(url.lastPathComponent)
        let largest = max(artwork.size.width, artwork.size.height)
        let scale = min(8, max(1, 560 / largest)), limit = 900 / largest
        preferredContentSize = NSSize(
            width: max(320, artwork.size.width * min(scale, limit) + 96),
            height: max(240, artwork.size.height * min(scale, limit) + 96))
    }
}

final class PreviewView: NSView {
    var artwork: SVGArtwork? {
        didSet { needsDisplay = true }
    }

    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .image }

    override func draw(_ dirtyRect: NSRect) {
        guard let artwork, let context = NSGraphicsContext.current?.cgContext else { return }
        Backdrop.automatic.resolved(for: artwork.tone).draw(in: bounds, square: 16, context: context)
        let margin = max(16, min(bounds.width, bounds.height) * 0.08)
        artwork.draw(in: artwork.size.fitted(in: bounds.insetBy(dx: margin, dy: margin)))
    }
}
