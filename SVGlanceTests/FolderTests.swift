import AppKit
import CoreServices
import Testing

struct FinderIconTests {
    private func hasIcon(_ url: URL) -> Bool {
        var info = [UInt8](repeating: 0, count: 32)
        return getxattr(url.path, "com.apple.FinderInfo", &info, 32, 0, 0) == 32 && info[8] & 0x04 != 0
    }

    private func picture(_ size: CGFloat, _ draw: @escaping (CGRect) -> Void) -> NSImage {
        let image = NSImage(size: NSSize(width: size, height: size))
        image.lockFocus()
        draw(CGRect(x: 0, y: 0, width: size, height: size))
        image.unlockFocus()
        return image
    }

    @Test func givesAnIconOnceAndLeavesTheDrawingAlone() throws {
        let folder = try TemporaryFolder()
        let file = try folder.write("star.svg")
        #expect(FinderIcon.update(file) == .updated)
        #expect(hasIcon(file))
        #expect(try String(contentsOf: file, encoding: .utf8) == Drawing.whiteStar)
        #expect(FinderIcon.update(file) == .upToDate)
    }

    @Test func keepsTheModifiedDate() throws {
        let folder = try TemporaryFolder()
        let file = try folder.write("star.svg")
        let date = Date(timeIntervalSince1970: 1_600_000_000)
        func modified() throws -> Date? { try FileManager.default.attributesOfItem(atPath: file.path)[.modificationDate] as? Date }
        try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: file.path)
        #expect(FinderIcon.update(file) == .updated)
        #expect(try modified() == date)
        #expect(FinderIcon.update(file) == .upToDate)
        #expect(FinderIcon.remove(file))
        #expect(try modified() == date)
    }

    @Test func noticesAnEditOfTheSameLength() throws {
        let folder = try TemporaryFolder()
        let file = try folder.write("star.svg")
        _ = FinderIcon.update(file)
        let handle = try FileHandle(forWritingTo: file)
        try handle.write(contentsOf: Data(Drawing.whiteStar.replacingOccurrences(of: "white", with: "green").utf8))
        try handle.close()
        #expect(FinderIcon.update(file) == .updated)
    }

    @Test func drawsAgainAfterAChange() throws {
        let folder = try TemporaryFolder()
        let file = try folder.write("star.svg")
        _ = FinderIcon.update(file)
        let handle = try FileHandle(forWritingTo: file)
        try handle.truncate(atOffset: 0)
        try handle.write(contentsOf: Data(Drawing.blackSquare.utf8))
        try handle.close()
        #expect(FinderIcon.update(file) == .updated)
    }

    @Test func leavesIconsTheUserPicked() throws {
        let folder = try TemporaryFolder()
        let file = try folder.write("star.svg")
        let own = picture(256) { NSColor.systemPink.setFill(); $0.fill() }
        #expect(NSWorkspace.shared.setIcon(own, forFile: file.path))
        #expect(FinderIcon.update(file) == .skipped)
        #expect(!FinderIcon.remove(file))
        #expect(hasIcon(file))
    }

    @Test func removesOnlyItsOwnIcons() throws {
        let folder = try TemporaryFolder()
        let file = try folder.write("star.svg")
        #expect(!FinderIcon.remove(file))
        _ = FinderIcon.update(file)
        #expect(FinderIcon.remove(file))
        #expect(!hasIcon(file))
        #expect(getxattr(file.path, XATTR_RESOURCEFORK_NAME, nil, 0, 0, 0) == -1, "nothing is left behind")
        #expect(try String(contentsOf: file, encoding: .utf8) == Drawing.whiteStar)
        #expect(FinderIcon.update(file) == .updated)
    }

    @Test func replacesIconsFromEarlierVersions() throws {
        let folder = try TemporaryFolder()
        let file = try folder.write("star.svg")
        // The checkerboard that versions up to 0.1.5 drew: two greys, no rounded corners, no mark.
        let old = picture(256) { rect in
            for row in 0..<16 {
                for column in 0..<16 {
                    NSColor(srgbRed: (row + column) % 2 == 0 ? 0.82 : 0.69, green: (row + column) % 2 == 0 ? 0.82 : 0.69,
                            blue: (row + column) % 2 == 0 ? 0.82 : 0.69, alpha: 1).setFill()
                    CGRect(x: column * 16, y: row * 16, width: 16, height: 16).fill()
                }
            }
        }
        #expect(NSWorkspace.shared.setIcon(old, forFile: file.path))
        #expect(FinderIcon.isOldSVGlanceIcon(file))
        #expect(FinderIcon.update(file) == .updated)
        #expect(!FinderIcon.isOldSVGlanceIcon(file))
    }

    @Test func aBrokenFileKeepsTheNormalIcon() throws {
        let folder = try TemporaryFolder()
        let file = try folder.write("star.svg")
        _ = FinderIcon.update(file)
        try Data("<svg".utf8).write(to: file)
        #expect(FinderIcon.update(file) == .skipped)
        #expect(!hasIcon(file))
    }

    @Test func doesNotFollowLinks() throws {
        let folder = try TemporaryFolder()
        let target = try folder.write("elsewhere/real.svg")
        let link = folder.url.appendingPathComponent("link.svg")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)
        #expect(FinderIcon.update(link) == .failed)
        #expect(!hasIcon(target))
    }
}

struct IconUpdaterTests {
    @Test func findsTheRightFiles() async throws {
        let folder = try TemporaryFolder()
        for name in ["a.svg", "B.SVG", "sub/deep/c.svg", "note.txt", ".hidden/d.svg", "node_modules/pkg/e.svg", "App.app/Contents/f.svg"] {
            try folder.write(name)
        }
        try FileManager.default.createDirectory(at: folder.url.appendingPathComponent("folder.svg"), withIntermediateDirectories: true)
        let names = IconUpdater.svgFiles(in: folder.url).files.map(\.lastPathComponent).sorted()
        #expect(names == ["B.SVG", "a.svg", "c.svg"])
        #expect(IconUpdater.svgFiles(in: folder.url, entryLimit: 2).hitLimit)
    }

    @Test func secondLookChangesNothing() async throws {
        let folder = try TemporaryFolder()
        for number in 1...5 { try folder.write("\(number).svg") }
        let updater = IconUpdater()
        #expect(await updater.update([folder.url]).updated == 5)
        #expect(await updater.update([folder.url]) == IconUpdater.Summary(found: 5))
        #expect(await updater.removeIcons(in: [folder.url]).updated == 5)
    }
}

struct FolderWatcherTests {
    @Test func ignoresIconChangesAndOtherFiles() {
        let isFile = kFSEventStreamEventFlagItemIsFile
        #expect(FolderWatcher.item(path: "/a/b.svg", flags: isFile | kFSEventStreamEventFlagItemModified) != nil)
        #expect(FolderWatcher.item(path: "/a/b.svg", flags: isFile | kFSEventStreamEventFlagItemXattrMod | kFSEventStreamEventFlagItemFinderInfoMod) == nil)
        #expect(FolderWatcher.item(path: "/a/b.png", flags: isFile | kFSEventStreamEventFlagItemCreated) == nil)
        #expect(FolderWatcher.item(path: "/a/new", flags: kFSEventStreamEventFlagItemIsDir | kFSEventStreamEventFlagItemRenamed) != nil)
        #expect(FolderWatcher.item(path: "/a", flags: kFSEventStreamEventFlagMustScanSubDirs) != nil)
    }

    @Test(.timeLimit(.minutes(1))) func seesNewFilesInSubfolders() async throws {
        let folder = try TemporaryFolder()
        try folder.write("sub/first.svg")
        let (changes, continuation) = AsyncStream.makeStream(of: [URL].self)
        let watcher = try #require(FolderWatcher(folder.url, latency: 0.1) { continuation.yield($0) })
        try folder.write("sub/second.svg")
        for await changed in changes where changed.contains(where: { $0.lastPathComponent == "second.svg" }) { break }
        withExtendedLifetime(watcher) {}
    }
}

@MainActor
struct FolderStoreTests {
    /// Runs with settings of its own, and removes them again.
    private func withDefaults(_ test: (UserDefaults) throws -> Void) rethrows {
        let name = NSTemporaryDirectory() + "svglance-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer {
            defaults.removePersistentDomain(forName: name)
            try? FileManager.default.removeItem(atPath: name + ".plist")
        }
        try test(defaults)
    }

    @Test func remembersFolders() throws {
        let folder = try TemporaryFolder()
        try withDefaults { defaults in
            try FolderStore(defaults: defaults, sandboxed: false).add(folder.url)
            let again = FolderStore(defaults: defaults, sandboxed: false)
            #expect(again.folders.map(\.id) == [folder.url.path])
            #expect(again.contains(folder.url.appendingPathComponent("a.svg")))
            #expect(!again.contains(URL(fileURLWithPath: folder.url.path + "-other/a.svg")))
            again.remove(again.folders[0])
            #expect(FolderStore(defaults: defaults, sandboxed: false).folders.isEmpty)
        }
    }

    @Test func keepsAFolderThatIsNotThereRightNow() throws {
        var folder: TemporaryFolder? = try TemporaryFolder()
        try withDefaults { defaults in
            try FolderStore(defaults: defaults, sandboxed: false).add(folder!.url)
            folder = nil
            let again = FolderStore(defaults: defaults, sandboxed: false)
            #expect(again.folders.count == 1)
            #expect(again.folders.first?.isAvailable == false)
        }
    }
}
