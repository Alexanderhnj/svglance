import Foundation

/// Keeps the icons right, one file at a time and off the main thread.
actor IconUpdater {
    typealias Draw = @Sendable (Data) async -> IconHelper.Answer

    struct Summary: Equatable, Sendable {
        var found = 0
        var updated = 0
        var failed = 0
        var hitLimit = false
    }

    private let makeDraw: @Sendable () -> Draw
    /// Files the helper could not get through. They are tried again after a change, or the next time SVGlance starts.
    private var gaveUpOn: Set<String> = []

    /// Tests draw right here, without the helper.
    init(makeDraw: @escaping @Sendable () -> Draw = { let helper = IconHelper(); return { await helper.draw($0) } }) {
        self.makeDraw = makeDraw
    }

    func update(_ items: [URL], in scope: Scope, progress: @Sendable (Summary) -> Void = { _ in }) async -> Summary {
        var draw = makeDraw()
        var summary = Summary()
        var lastReport = Date.distantPast
        for item in Self.withoutNested(items) {
            let (files, hitLimit) = scope.files(in: item)
            summary.hitLimit = summary.hitLimit || hitLimit
            for url in files {
                if Task.isCancelled { return summary }
                summary.found += 1
                let id = FinderIcon.identity(url)
                if gaveUpOn.contains(id) { continue }
                var outcome = await FinderIcon.update(url, draw: draw)
                if outcome == .noAnswer {
                    // The helper may have been stopped for another reason, so give it one more chance.
                    draw = makeDraw()
                    outcome = await FinderIcon.update(url, draw: draw)
                    if outcome == .noAnswer { gaveUpOn.insert(id) }
                }
                switch outcome {
                case .updated: summary.updated += 1
                case .failed: summary.failed += 1
                case .upToDate, .skipped, .noAnswer: break
                }
                if Date().timeIntervalSince(lastReport) > 0.2 {
                    progress(summary)
                    lastReport = Date()
                }
            }
        }
        return summary
    }

    func removeIcons(in items: [URL], scope: Scope) -> Int {
        items.flatMap { scope.files(in: $0).files }.reduce(0) { count, url in
            autoreleasepool { FinderIcon.remove(url) ? count + 1 : count }
        }
    }

    func count(in scope: Scope) -> Int { scope.roots.reduce(0) { $0 + scope.files(in: URL(fileURLWithPath: $1)).files.count } }

    /// The folders macOS keeps SVGlance out of. The first look makes macOS ask the user.
    func blockedFolders(in home: String) -> [String] {
        ["Desktop", "Documents", "Downloads"].map { home + "/" + $0 }.filter { path in
            guard let folder = opendir(path) else { return errno == EPERM || errno == EACCES }
            closedir(folder)
            return false
        }
    }

    /// Unpacking or cloning something reports every folder in it. Looking at the outermost one covers the rest.
    static func withoutNested(_ items: [URL]) -> [URL] {
        var last = ""
        return items.sorted { $0.path + "/" < $1.path + "/" }.filter { item in
            if !last.isEmpty, (item.path + "/").hasPrefix(last) { return false }
            last = item.path + "/"
            return true
        }
    }
}
