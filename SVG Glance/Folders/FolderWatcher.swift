import CoreServices
import Foundation

/// Reports SVG files that are added, changed or moved anywhere under a folder.
final class FolderWatcher {
    private var stream: FSEventStreamRef?

    private final class Handler: Sendable {
        let onChange: @Sendable ([URL]) -> Void
        init(_ onChange: @escaping @Sendable ([URL]) -> Void) { self.onChange = onChange }
    }

    /// `onChange` gets the changed files, or folders that need a full look. It is called on a background queue.
    init?(_ folder: URL, ignoring: [String] = [], latency: TimeInterval = 1, onChange: @escaping @Sendable ([URL]) -> Void) {
        let handler = Handler(onChange)
        var context = FSEventStreamContext()
        context.info = Unmanaged.passUnretained(handler).toOpaque()
        // The stream keeps the handler alive itself, in case a callback is under way when the watcher goes away.
        context.retain = { info in info.map { UnsafeRawPointer(Unmanaged<Handler>.fromOpaque($0).retain().toOpaque()) } }
        context.release = { info in if let info { Unmanaged<Handler>.fromOpaque(info).release() } }
        let callback: FSEventStreamCallback = { _, info, count, paths, flags, _ in
            guard let info, let paths = unsafeBitCast(paths, to: NSArray.self) as? [String] else { return }
            let changed = (0..<count).compactMap { FolderWatcher.item(path: paths[$0], flags: Int(flags[$0])) }
            guard !changed.isEmpty else { return }
            Unmanaged<Handler>.fromOpaque(info).takeUnretainedValue().onChange(Array(Set(changed)))
        }
        guard let stream = FSEventStreamCreate(
            nil, callback, &context, [folder.path] as CFArray, FSEventStreamEventId(kFSEventStreamEventIdSinceNow), latency,
            FSEventStreamCreateFlags(kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagUseCFTypes))
        else { return nil }
        if !ignoring.isEmpty { FSEventStreamSetExclusionPaths(stream, ignoring as CFArray) }
        FSEventStreamSetDispatchQueue(stream, DispatchQueue(label: "com.svglance.watcher", qos: .utility))
        guard FSEventStreamStart(stream) else {
            FSEventStreamInvalidate(stream)
            FSEventStreamRelease(stream)
            return nil
        }
        self.stream = stream
    }

    deinit {
        guard let stream else { return }
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
    }

    /// Setting an icon only changes a file's Finder info. Those events are dropped here, or every icon
    /// SVGlance sets would wake it up again.
    static func item(path: String, flags: Int) -> URL? {
        let url = URL(fileURLWithPath: path)
        if flags & kFSEventStreamEventFlagMustScanSubDirs != 0 { return url }
        let isNew = flags & (kFSEventStreamEventFlagItemCreated | kFSEventStreamEventFlagItemRenamed) != 0
        if flags & kFSEventStreamEventFlagItemIsDir != 0 { return isNew ? url : nil }
        guard url.isSVG else { return nil }
        return isNew || flags & (kFSEventStreamEventFlagItemModified | kFSEventStreamEventFlagItemRemoved) != 0 ? url : nil
    }
}
