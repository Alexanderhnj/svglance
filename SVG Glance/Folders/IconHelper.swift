import Foundation

/// Asks the helper to draw icons, one at a time.
final class IconHelper: @unchecked Sendable {
    enum Answer: Equatable, Sendable {
        case icon(Data)
        /// The drawing has a mistake in it.
        case notDrawable
        /// The helper crashed or took too long.
        case noAnswer
    }

    private let connection: NSXPCConnection

    init() {
        connection = NSXPCConnection(serviceName: Bundle.main.bundleIdentifier! + ".drawer")
        connection.remoteObjectInterface = NSXPCInterface(with: IconDrawing.self)
        connection.resume()
    }

    /// Without a connection macOS stops the helper, which also gives its memory back.
    deinit { connection.invalidate() }

    func draw(_ drawing: Data) async -> Answer {
        await withCheckedContinuation { continuation in
            // macOS calls exactly one of these two.
            let helper = connection.remoteObjectProxyWithErrorHandler { _ in continuation.resume(returning: .noAnswer) } as! IconDrawing
            helper.icon(for: drawing) { icon in continuation.resume(returning: icon.map(Answer.icon) ?? .notDrawable) }
        }
    }
}
