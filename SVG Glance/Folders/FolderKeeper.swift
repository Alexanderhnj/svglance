import AppKit
import Combine

/// Ties the places, their watchers and the icon updates together, and says what is going on.
@MainActor
final class FolderKeeper: ObservableObject {
    enum Status: Equatable {
        case idle
        case working(done: Int)
        case removing
    }

    @Published private(set) var coversHome = false
    @Published private(set) var folders: [Places.Folder] = []
    @Published private(set) var leftOut: [Places.Folder] = []
    /// How many SVGs there are in all places together.
    @Published private(set) var count: Int?
    /// Names of the folders macOS keeps SVGlance out of.
    @Published private(set) var blocked: [String] = []
    @Published private(set) var status = Status.idle
    @Published private(set) var note: String?

    private let places: Places
    private let updater: IconUpdater
    private var scope = Scope(roots: [])
    private var watchers: [String: FolderWatcher] = [:]
    private var pending: [URL] = []
    private var wantsFullLook = false
    private var work: Task<Void, Never>?

    init(places: Places = Places(), updater: IconUpdater = IconUpdater()) {
        self.places = places
        self.updater = updater
        coversHome = places.coversHome
        folders = places.folders
        leftOut = places.leftOut
    }

    var isActive: Bool { coversHome || !folders.isEmpty }

    /// Starts watching, and catches up on files that changed while SVGlance was not running.
    func start() {
        refresh()
        for name in [NSWorkspace.didMountNotification, NSWorkspace.didUnmountNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(disksChanged), name: name, object: nil)
        }
    }

    @objc private func disksChanged() {
        if places.scope != scope { refresh() } else { folders = places.folders }
    }

    // MARK: Changes from the user

    func coverHome() {
        places.coversHome = true
        refresh()
    }

    func stopCoveringHome(removingIcons: Bool) {
        let home = scope.home
        let roots = scope.roots.filter { ($0 + "/").hasPrefix(home + "/") }
        let old = Scope(roots: roots, leftOut: scope.leftOut, home: home)
        places.coversHome = false
        stop(roots, scope: old, removingIcons: removingIcons)
    }

    func add(_ urls: [URL]) {
        let paths = urls.map(\.standardizedFileURL.path)
        places.leftOut.removeAll { paths.contains($0.id) }
        places.folders += paths.map(Places.Folder.init)
        refresh()
    }

    func remove(_ folder: Places.Folder, removingIcons: Bool) {
        places.folders.removeAll { $0 == folder }
        let path = Places.realPath(folder.id)
        stop([path], scope: Scope(roots: [path], home: scope.home), removingIcons: removingIcons)
    }

    /// Keeps SVGlance out of a folder, and takes its icons away.
    func leaveOut(_ urls: [URL]) {
        let paths = urls.map(\.standardizedFileURL.path)
        places.folders.removeAll { paths.contains($0.id) }
        places.leftOut += paths.map(Places.Folder.init)
        let real = paths.map(Places.realPath)
        stop(real, scope: Scope(roots: real, home: scope.home), removingIcons: true)
    }

    func includeAgain(_ folder: Places.Folder) {
        places.leftOut.removeAll { $0 == folder }
        refresh()
    }

    /// Looks at everything once more, for example after macOS gave access to a folder.
    func lookAgain() { refresh() }

    func recount() async {
        let scope = scope
        let count = await updater.count(in: scope)
        if scope == self.scope { self.count = count }
    }

    // MARK: Work

    /// Whatever was under way stops first, so nothing puts an icon back after it was removed.
    private func stop(_ roots: [String], scope: Scope, removingIcons: Bool) {
        watchers = [:]
        pending = []
        wantsFullLook = false
        self.scope = Scope(roots: [])
        publish()
        let current = work
        current?.cancel()
        if removingIcons { status = .removing }
        Task {
            await current?.value
            if removingIcons {
                _ = await updater.removeIcons(in: roots.map { URL(fileURLWithPath: $0) }, scope: scope)
                status = .idle
            }
            // Anything that was cut short gets another look. Icons that are right are skipped quickly.
            refresh()
        }
    }

    private func publish() {
        coversHome = places.coversHome
        folders = places.folders
        leftOut = places.leftOut
    }

    private func refresh() {
        publish()
        scope = places.scope
        let scope = scope
        watchers = Dictionary(uniqueKeysWithValues: scope.roots.compactMap { root in
            // Library changes all the time and is not ours, so macOS need not even mention it.
            let ignoring = root == scope.home ? [root + "/Library"] : []
            return FolderWatcher(URL(fileURLWithPath: root), ignoring: ignoring) { [weak self] changed in
                let changed = changed.filter { scope.covers($0.path) }
                if !changed.isEmpty { Task { @MainActor in self?.enqueue(changed) } }
            }.map { (root, $0) }
        })
        wantsFullLook = isActive
        if !isActive { (count, note, blocked) = (nil, nil, []) }
        run()
    }

    private func enqueue(_ items: [URL]) {
        pending += items
        run()
    }

    private func run() {
        guard work == nil, status != .removing, wantsFullLook || !pending.isEmpty else { return }
        work = Task(priority: .utility) {
            while !Task.isCancelled, wantsFullLook || !pending.isEmpty {
                let isFull = wantsFullLook, scope = scope
                let items = isFull ? scope.roots.map { URL(fileURLWithPath: $0) } : pending
                pending = []
                wantsFullLook = false
                if isFull { blocked = coversHome ? await updater.blockedFolders(in: places.home).map { FileManager.default.displayName(atPath: $0) } : [] }
                let summary = await updater.update(items, in: scope) { summary in
                    Task { @MainActor in if self.work != nil, self.status != .removing { self.status = .working(done: summary.updated) } }
                }
                if Task.isCancelled { break }
                if isFull { count = summary.found }
                if summary.failed > 0 { note = summary.failed == 1 ? "1 file could not get an icon" : "\(summary.failed) files could not get an icon" }
                else if isFull { note = summary.hitLimit ? "Some files were skipped, because there are so many" : nil }
            }
            work = nil
            if status != .removing { status = .idle }
            run()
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
        if !isActive { return "Finder icons are off" }
        if !blocked.isEmpty { return "No access to \(blocked.formatted(.list(type: .and)))" }
        return "All SVGs are up to date"
    }
}
