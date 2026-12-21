import QuickLookThumbnailing

final class ThumbnailProvider: QLThumbnailProvider {
    override func provideThumbnail(for request: QLFileThumbnailRequest, _ handler: @escaping (QLThumbnailReply?, Error?) -> Void) {
        do {
            let artwork = try SVGArtwork.load(request.fileURL, limit: SVGArtwork.iconLimit)
            let side = max(1, min(request.maximumSize.width, request.maximumSize.height))
            let size = CGSize(width: side, height: side)
            handler(QLThumbnailReply(contextSize: size, drawing: { context in
                // The context is in pixels here, so fill whatever it is instead of assuming points.
                let scale = request.scale
                IconTile.draw(artwork, in: CGRect(x: 0, y: 0, width: side * scale, height: side * scale), context: context)
                return true
            }), nil)
        } catch {
            // No reply means macOS shows its normal document icon, which is right for a file that can't be drawn.
            handler(nil, error)
        }
    }
}
