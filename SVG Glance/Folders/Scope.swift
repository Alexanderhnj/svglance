import Foundation

/// Which places SVGlance looks after, and what it leaves alone inside them.
struct Scope: Equatable, Sendable {
    var roots: [String]
    var leftOut: [String] = []
    var home = NSHomeDirectory()

    /// Files in these are made by tools, by the thousands, and nobody looks at them in Finder.
    private static let skippedNames: Set = ["node_modules", "DerivedData"]
    /// Far more than any real home folder. It only stops something endless.
    static let entryLimit = 5_000_000

    /// Whether a changed file or folder is one of ours. Follows the same rules as `files(in:)`.
    func covers(_ path: String) -> Bool {
        guard !isLeftOut(path) else { return false }
        return roots.contains { root in
            guard path != root else { return true }
            guard path.hasPrefix(root + "/") else { return false }
            var place = root
            let names = path.dropFirst(root.count + 1).split(separator: "/")
            return names.enumerated().allSatisfy { index, name in
                place += "/" + name
                if name.hasPrefix(".") || isSkippedFolder(place) { return false }
                // Only a folder with an ending can be an app or another package.
                return index == names.count - 1 || !name.contains(".") || !isPackage(place)
            }
        }
    }

    /// Every SVG at or under `item`. Hidden folders, packages and folders made by tools are left alone.
    func files(in item: URL, entryLimit: Int = entryLimit) -> (files: [URL], hitLimit: Bool) {
        if item.isSVG, !item.hasDirectoryPath || !isFolder(item) { return (FileManager.default.fileExists(atPath: item.path) ? [item] : [], false) }
        guard !isPackage(item.path), let entries = FileManager.default.enumerator(
            at: item, includingPropertiesForKeys: [.isRegularFileKey], options: [.skipsHiddenFiles, .skipsPackageDescendants])
        else { return ([], false) }

        var files: [URL] = []
        var count = 0
        while true {
            // A home folder has a lot of entries, and each of them leaves something in the pool.
            let isDone = autoreleasepool { () -> Bool in
                guard let url = entries.nextObject() as? URL else { return true }
                count += 1
                if count > entryLimit || Task.isCancelled { return true }
                if isSkippedFolder(url.path) || isLeftOut(url.path) {
                    entries.skipDescendants()
                } else if url.isSVG, (try? url.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true {
                    files.append(url)
                }
                return false
            }
            if isDone { return (files, count > entryLimit) }
        }
    }

    private func isSkippedFolder(_ path: String) -> Bool {
        path == home + "/Library" ? !roots.contains(path) : Self.skippedNames.contains((path as NSString).lastPathComponent)
    }

    private func isLeftOut(_ path: String) -> Bool { leftOut.contains { path == $0 || path.hasPrefix($0 + "/") } }

    private func isPackage(_ path: String) -> Bool {
        (try? URL(fileURLWithPath: path).resourceValues(forKeys: [.isPackageKey]))?.isPackage == true
    }

    private func isFolder(_ url: URL) -> Bool { (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true }
}

extension URL {
    var isSVG: Bool { pathExtension.lowercased() == "svg" }
}
