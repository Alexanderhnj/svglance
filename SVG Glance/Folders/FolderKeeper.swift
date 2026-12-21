import AppKit
import Combine

/// Ties the chosen folders, their watchers and the icon updates together, and says what is going on.
@MainActor
final class FolderKeeper: ObservableObject {
    enum Status: Equatable {
        case idle
        case working(done: Int)
        case removing
    }

    @Published private(set) var folders: [FolderStore.Folder] = []
    @Published private(set) var counts: [String: Int] = [:]
    @Published private(set) var status = Status.idle
    @Published private(set) var note: String?

    private let store: FolderStore
    private let updater = IconUpdater()
    private var watchers: [String: FolderWatcher] = [:]
    private var pending: [(items: [URL], folder: String?)] = []
    private var work: Task<Void, Never>?

    init(store: FolderStore = FolderStore()) {
        self.store = store
        folders = store.folders
    }

    /// Starts watching, and catches up on files that changed while SVGlance was not running.
    func start() {
        refresh()
        for folder in folders where folder.isAvailable { enqueue([folder.url], folder: folder.id) }
        for name in [NSWorkspace.didMountNotification, NSWorkspace.didUnmountNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(disksChanged), name: name, object: nil)
        }
    }

    @objc private func disksChanged() {
        let before = Set(folders.filter(\.isAvailable).map(\.id))
        store.reload()
        refresh()
        for folder in folders where folder.isAvailable && !before.contains(folder.id) { enqueue([folder.url], folder: folder.id) }
    }


    func add(_ urls: [URL]) {
        for url in urls {
            do {
                try store.add(url)
                enqueue([url], folder: url.standardizedFileURL.path)
            } catch {
                note = "macOS did not give access to \(url.lastPathComponent)"
            }
        }
        refresh()
    }

    func updateIcons(in folder: FolderStore.Folder) {
        enqueue([folder.url], folder: folder.id)
    }

    /// Counts the SVGs again, for Settings. New files are not added up while nobody is looking.
    func recount() async {
        for folder in folders where folder.isAvailable {
            let url = folder.url
            let files = await Task.detached(priority: .userInitiated) { IconUpdater.svgFiles(in: url).files.count }.value
            if folders.contains(folder) { counts[folder.id] = files }
        }
    }

    /// Stops watching, and takes the icons away first if asked. The access is needed until that is done.
    func remove(_ folder: FolderStore.Folder, removingIcons: Bool) {
        watchers[folder.id] = nil
        pending.removeAll { $0.folder == folder.id }
        let current = work
        if removingIcons { status = .removing }
        Task {
            if status == .removing || work != nil { current?.cancel(); await current?.value }
            if removingIcons { _ = await updater.removeIcons(in: [folder.url]) }
            store.remove(folder)
            counts[folder.id] = nil
            if status == .removing { status = .idle }
            refresh()
            // Anything that was cut short gets another look. Icons that are right are skipped quickly.
            for other in folders where other.isAvailable { enqueue([other.url], folder: other.id) }
        }
    }

    private func refresh() {
        folders = store.folders
        for id in watchers.keys where !folders.contains(where: { $0.id == id && $0.isAvailable }) { watchers[id] = nil }
        for folder in folders where folder.isAvailable && watchers[folder.id] == nil {
            watchers[folder.id] = FolderWatcher(folder.url) { [weak self] changed in
                Task { @MainActor in self?.enqueue(changed, folder: nil) }
            }
        }
    }

    private func enqueue(_ items: [URL], folder: String?) {
        if let folder, pending.contains(where: { $0.folder == folder }) { return }
        pending.append((items, folder))
        guard work == nil else { return }
        work = Task {
            while !pending.isEmpty, !Task.isCancelled {
                let next = pending.removeFirst()
                let summary = await updater.update(next.items) { summary in
                    Task { @MainActor in if self.work != nil { self.status = .working(done: summary.updated) } }
                }
                if let folder = next.folder, !Task.isCancelled { counts[folder] = summary.found }
                if summary.hitLimit { note = "One folder is very large, so some files were skipped" }
                else if summary.failed > 0 { note = summary.failed == 1 ? "1 file could not get an icon" : "\(summary.failed) files could not get an icon" }
                else if next.folder != nil { note = nil }
            }
            work = nil
            if status != .removing { status = .idle }
        }
    }

    /// The line at the top of the menu.
    var summary: String {
        switch status {
        case .working(let done): return done > 0 ? "Updating icons, \(done) done" : "Looking for SVGs…"
        case .removing: return "Removing icons…"
        case .idle: break
        }
        if let note { return note }
        switch folders.count {
        case 0: return "No folders yet"
        case 1: return "\(folders[0].name) is up to date"
        default: return "\(folders.count) folders up to date"
        }
    }
}
