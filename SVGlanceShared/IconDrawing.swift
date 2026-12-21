import Foundation

/// What the helper does for the app. The helper opens every SVG that gets an icon, so it is locked in a sandbox
/// without files or internet. If a file makes it crash, only the helper stops.
@objc protocol IconDrawing {
    /// Answers with the icon file, or nothing if the drawing has a mistake in it.
    func icon(for drawing: Data, reply: @escaping @Sendable (Data?) -> Void)
}
