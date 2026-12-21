import Foundation

/// The helper that draws Finder icons. See `IconDrawing`.
final class Drawer: NSObject, NSXPCListenerDelegate, IconDrawing {
    /// Nothing real takes this long. Stopping lets the app go on with the next file.
    private static let timeLimit: DispatchTimeInterval = .seconds(20)

    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        connection.exportedInterface = NSXPCInterface(with: IconDrawing.self)
        connection.exportedObject = self
        connection.resume()
        return true
    }

    func icon(for drawing: Data, reply: @escaping @Sendable (Data?) -> Void) {
        let alarm = DispatchWorkItem { exit(1) }
        DispatchQueue.global().asyncAfter(deadline: .now() + Self.timeLimit, execute: alarm)
        autoreleasepool {
            reply((try? SVGArtwork(data: drawing)).flatMap(IconFile.data))
        }
        alarm.cancel()
    }
}

let drawer = Drawer()
let listener = NSXPCListener.service()
listener.delegate = drawer
listener.resume()
