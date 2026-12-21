import Foundation

/// The folders the user picked. macOS hands out access as a "bookmark", which is all that is stored.
@MainActor
final class FolderStore {
    struct Folder: Identifiable, Equatable {
        let id: String
        let url: URL
        /// False when the folder is on a disk that is not connected, or was deleted.
        let isAvailable: Bool

        var name: String { FileManager.default.displayName(atPath: url.path) }
        var shortPath: String { (url.path as NSString).abbreviatingWithTildeInPath }
    }

    private static let key = "SVGlanceViewerFolderAccessBookmarks"
    private let defaults: UserDefaults
    private let options: URL.BookmarkCreationOptions
    private(set) var folders: [Folder] = []

    /// `sandboxed` is false only in tests, which cannot make sandbox bookmarks.
    init(defaults: UserDefaults = .standard, sandboxed: Bool = true) {
        self.defaults = defaults
        options = sandboxed ? .withSecurityScope : []
        reload()
    }

    private var bookmarks: [String: Data] {
        get { (defaults.dictionary(forKey: Self.key) ?? [:]).compactMapValues { $0 as? Data } }
        set { defaults.set(newValue, forKey: Self.key) }
    }

    func reload() {
        let open = Dictionary(uniqueKeysWithValues: folders.filter(\.isAvailable).map { ($0.id, $0) })
        folders = bookmarks.map { path, bookmark in
            if let folder = open[path], FileManager.default.fileExists(atPath: folder.url.path) { return folder }
            var isStale = false
            let resolving: URL.BookmarkResolutionOptions = options.contains(.withSecurityScope) ? [.withSecurityScope, .withoutUI] : .withoutUI
            guard let url = try? URL(resolvingBookmarkData: bookmark, options: resolving, bookmarkDataIsStale: &isStale) else {
                // Keep it: the disk may just not be connected right now.
                return Folder(id: path, url: URL(fileURLWithPath: path), isAvailable: false)
            }
            // Access stays on for as long as the folder is in the list, so the viewer and the watcher can share it.
            _ = url.startAccessingSecurityScopedResource()
            if isStale, let fresh = try? url.bookmarkData(options: options) { bookmarks[path] = fresh }
            return Folder(id: path, url: url, isAvailable: FileManager.default.fileExists(atPath: url.path))
        }
        #if DEBUG
        if let paths = ProcessInfo.processInfo.environment["SVGLANCE_TEST_FOLDERS"] {
            folders = paths.split(separator: ":").map { Folder(id: String($0), url: URL(fileURLWithPath: String($0)), isAvailable: true) }
        }
        #endif
        folders.sort { $0.id.localizedStandardCompare($1.id) == .orderedAscending }
    }

    func add(_ url: URL) throws {
        let path = url.standardizedFileURL.path
        bookmarks[path] = try url.bookmarkData(options: options)
        reload()
    }

    func remove(_ folder: Folder) {
        bookmarks[folder.id] = nil
        folders.removeAll { $0.id == folder.id }
        if folder.isAvailable { folder.url.stopAccessingSecurityScopedResource() }
    }

    func contains(_ url: URL) -> Bool {
        let path = url.standardizedFileURL.path
        return folders.contains { $0.isAvailable && (path == $0.id || path.hasPrefix($0.id + "/")) }
    }
}
