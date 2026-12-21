import AppKit

/// The picture used for Finder icons, Quick Look thumbnails and the viewer's sidebar.
enum IconTile {
    static func draw(_ artwork: SVGArtwork, in rect: CGRect, context: CGContext) {
        let side = min(rect.width, rect.height)
        let corner = side * 0.15
        context.saveGState()
        context.addPath(CGPath(roundedRect: rect, cornerWidth: corner, cornerHeight: corner, transform: nil))
        context.clip()
        // Squares smaller than this turn to noise, so tiny icons get a plain tile.
        let backdrop = Backdrop.automatic.resolved(for: artwork.tone)
        backdrop.draw(in: rect, square: side >= 48 ? side / 12 : side * 2, context: context)
        context.asCurrent {
            artwork.draw(in: artwork.size.fitted(in: rect.insetBy(dx: side * 0.13, dy: side * 0.13)))
        }
        context.restoreGState()

        // A hairline keeps the light tile visible on Finder's white background.
        let line = max(0.5, side / 256)
        context.addPath(CGPath(
            roundedRect: rect.insetBy(dx: line / 2, dy: line / 2), cornerWidth: corner, cornerHeight: corner, transform: nil))
        context.setStrokeColor(CGColor(gray: 0, alpha: 0.16))
        context.setLineWidth(line)
        context.strokePath()
    }

    static func bitmap(_ artwork: SVGArtwork, pixels: Int) -> CGImage? {
        guard let context = CGContext.bitmap(width: pixels, height: pixels) else { return nil }
        // Finder draws names right under the icon, so leave a sliver of air like macOS document icons do.
        let inset = CGFloat(pixels) * 0.04
        draw(artwork, in: CGRect(x: 0, y: 0, width: pixels, height: pixels).insetBy(dx: inset, dy: inset), context: context)
        return context.makeImage()
    }
}
