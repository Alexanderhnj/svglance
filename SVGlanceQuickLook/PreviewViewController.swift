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
        preferredContentSize = PreviewView.comfortableSize(for: artwork.size)
    }
}
