import Foundation

/// Keeps the icons in the chosen folders right, one file at a time and off the main thread.
actor IconUpdater {
    struct Summary: Equatable, Sendable {
        var found = 0
        var updated = 0
        var failed = 0
        var hitLimit = false
    }

    /// A guard against choosing a whole disk by accident.
    static let entryLimit = 200_000

    func update(_ items: [URL], progress: @Sendable (Summary) -> Void = { _ in }) -> Summary {
        forEachSVG(in: items, progress: progress) { url, summary in
            switch FinderIcon.update(url) {
            case .updated: summary.updated += 1
            case .failed: summary.failed += 1
            case .upToDate, .skipped: break
            }
        }
    }

    func removeIcons(in items: [URL]) -> Summary {
        forEachSVG(in: items) { url, summary in
            if FinderIcon.remove(url) { summary.updated += 1 }
        }
    }

    private func forEachSVG(
        in items: [URL], progress: @Sendable (Summary) -> Void = { _ in }, _ work: (URL, inout Summary) -> Void
    ) -> Summary {
        var summary = Summary()
        var lastReport = Date.distantPast
        for item in items {
            let (files, hitLimit) = Self.svgFiles(in: item)
            summary.hitLimit = summary.hitLimit || hitLimit
            for url in files {
                if Task.isCancelled { return summary }
                summary.found += 1
                autoreleasepool { work(url, &summary) }
                if Date().timeIntervalSince(lastReport) > 0.2 {
                    progress(summary)
                    lastReport = Date()
                }
            }
        }
        return summary
    }

    /// Every SVG at or under `item`. Hidden folders, packages and `node_modules` are left alone.
    static func svgFiles(in item: URL, entryLimit: Int = entryLimit) -> (files: [URL], hitLimit: Bool) {
        if item.isSVG { return (FileManager.default.fileExists(atPath: item.path) ? [item] : [], false) }
        guard let entries = FileManager.default.enumerator(
            at: item, includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants])
        else { return ([], false) }

        var files: [URL] = []
        var count = 0
        while let url = entries.nextObject() as? URL {
            count += 1
            if count > entryLimit || Task.isCancelled { return (files, count > entryLimit) }
            if url.lastPathComponent == "node_modules" {
                entries.skipDescendants()
            } else if url.isSVG, (try? url.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true {
                files.append(url)
            }
        }
        return (files, false)
    }
}

extension URL {
    var isSVG: Bool { pathExtension.lowercased() == "svg" }
}
