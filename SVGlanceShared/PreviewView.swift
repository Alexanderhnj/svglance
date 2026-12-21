import AppKit

/// A drawing on a background it stands out on. Used by the Quick Look extension and by the panel for the Space key.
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

    /// Small icons are shown larger, and large drawings are kept on the screen.
    static func comfortableSize(for artwork: CGSize) -> CGSize {
        let largest = max(artwork.width, artwork.height)
        let scale = min(8, max(1, 560 / largest), 900 / largest)
        return CGSize(width: max(320, artwork.width * scale + 96), height: max(240, artwork.height * scale + 96))
    }
}
