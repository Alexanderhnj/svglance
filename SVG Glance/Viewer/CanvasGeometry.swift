import CoreGraphics

/// Where the artwork sits in the canvas: how big, how far moved, and how it is turned.
struct CanvasGeometry: Equatable {
    var artwork = CGSize(width: 1, height: 1)
    var canvas = CGRect.zero
    /// The part of the canvas that toolbars do not cover.
    var clear = CGRect.zero
    var quarterTurns = 0
    /// Points on screen per unit in the file. `nil` keeps the artwork fitted to the window.
    private(set) var fixedScale: CGFloat?
    private(set) var offset = CGPoint.zero

    var isFitted: Bool { fixedScale == nil }

    var turnedArtwork: CGSize {
        quarterTurns % 2 == 0 ? artwork : CGSize(width: artwork.height, height: artwork.width)
    }

    var fitScale: CGFloat {
        let margin = max(20, min(clear.width, clear.height) * 0.06)
        let size = turnedArtwork
        return max(0.0001, min((clear.width - 2 * margin) / size.width, (clear.height - 2 * margin) / size.height))
    }

    var scale: CGFloat { fixedScale ?? fitScale }

    /// The box around the turned artwork, in canvas points.
    var frame: CGRect {
        let size = CGSize(width: turnedArtwork.width * scale, height: turnedArtwork.height * scale)
        return CGRect(
            x: clear.midX - size.width / 2 + offset.x, y: clear.midY - size.height / 2 + offset.y,
            width: size.width, height: size.height)
    }

    /// The part of the artwork that is in view, widened to whole pixels. A drawing that sat between two pixels
    /// would be stretched a little to fit, which makes its edges rough.
    func visible(screenScale: CGFloat) -> CGRect {
        let part = frame.intersection(canvas)
        guard !part.isEmpty else { return .zero }
        let pixels = part.applying(CGAffineTransform(scaleX: screenScale, y: screenScale)).integral
        return pixels.applying(CGAffineTransform(scaleX: 1 / screenScale, y: 1 / screenScale))
    }

    mutating func fit() {
        fixedScale = nil
        offset = .zero
    }

    /// Changes the scale while the point under `anchor` stays where it is.
    mutating func zoom(to newScale: CGFloat, around anchor: CGPoint? = nil) {
        let old = frame
        let point = anchor ?? CGPoint(x: clear.midX, y: clear.midY)
        let limited = min(max(newScale, min(0.05, fitScale / 4)), max(64, fitScale * 32))
        let ratio = limited / scale
        fixedScale = limited
        offset.x = point.x + (old.midX - point.x) * ratio - clear.midX
        offset.y = point.y + (old.midY - point.y) * ratio - clear.midY
        keepInReach()
    }

    mutating func pan(by delta: CGPoint) {
        guard !isFitted else { return }
        offset.x += delta.x
        offset.y += delta.y
        keepInReach()
    }

    mutating func keepInReach() {
        guard !isFitted else { return }
        // Some of the artwork always stays in view.
        let size = frame.size
        let reach = CGPoint(x: max(0, (size.width + clear.width) / 2 - 60), y: max(0, (size.height + clear.height) / 2 - 60))
        offset.x = min(max(offset.x, -reach.x), reach.x)
        offset.y = min(max(offset.y, -reach.y), reach.y)
    }
}
