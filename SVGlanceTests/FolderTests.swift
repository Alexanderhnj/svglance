import AppKit
import CoreServices
import Testing

/// Draws in the test itself. The app uses its helper.
private let drawHere: IconUpdater.Draw = { drawing in
    (try? SVGArtwork(data: drawing)).flatMap(IconFile.data).map(IconHelper.Answer.icon) ?? .notDrawable
}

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

    @Test func givesAnIconOnceAndLeavesTheDrawingAlone() async throws {
        let folder = try TemporaryFolder()
        let file = try folder.write("star.svg")
        #expect(await FinderIcon.update(file, draw: drawHere) == .updated)
        #expect(hasIcon(file))
        #expect(try String(contentsOf: file, encoding: .utf8) == Drawing.whiteStar)
        #expect(await FinderIcon.update(file, draw: drawHere) == .upToDate)
    }

    @Test func keepsTheModifiedDate() async throws {
        let folder = try TemporaryFolder()
        let file = try folder.write("star.svg")
        let date = Date(timeIntervalSince1970: 1_600_000_000)
        func modified() throws -> Date? { try FileManager.default.attributesOfItem(atPath: file.path)[.modificationDate] as? Date }
        try FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: file.path)
        #expect(await FinderIcon.update(file, draw: drawHere) == .updated)
        #expect(try modified() == date)
        #expect(await FinderIcon.update(file, draw: drawHere) == .upToDate)
        #expect(FinderIcon.remove(file))
        #expect(try modified() == date)
    }

    @Test func noticesAnEditOfTheSameLength() async throws {
        let folder = try TemporaryFolder()
        let file = try folder.write("star.svg")
        _ = await FinderIcon.update(file, draw: drawHere)
        let handle = try FileHandle(forWritingTo: file)
        try handle.write(contentsOf: Data(Drawing.whiteStar.replacingOccurrences(of: "white", with: "green").utf8))
        try handle.close()
        #expect(await FinderIcon.update(file, draw: drawHere) == .updated)
    }

    @Test func drawsAgainAfterAChange() async throws {
        let folder = try TemporaryFolder()
        let file = try folder.write("star.svg")
        _ = await FinderIcon.update(file, draw: drawHere)
        let handle = try FileHandle(forWritingTo: file)
        try handle.truncate(atOffset: 0)
        try handle.write(contentsOf: Data(Drawing.blackSquare.utf8))
        try handle.close()
        #expect(await FinderIcon.update(file, draw: drawHere) == .updated)
    }

    @Test func leavesIconsTheUserPicked() async throws {
        let folder = try TemporaryFolder()
        let file = try folder.write("star.svg")
        let own = picture(256) { NSColor.systemPink.setFill(); $0.fill() }
        #expect(NSWorkspace.shared.setIcon(own, forFile: file.path))
        #expect(await FinderIcon.update(file, draw: drawHere) == .skipped)
        #expect(!FinderIcon.remove(file))
        #expect(hasIcon(file))
    }

    @Test func removesOnlyItsOwnIcons() async throws {
        let folder = try TemporaryFolder()
        let file = try folder.write("star.svg")
        #expect(!FinderIcon.remove(file))
        _ = await FinderIcon.update(file, draw: drawHere)
        #expect(FinderIcon.remove(file))
        #expect(!hasIcon(file))
        #expect(getxattr(file.path, XATTR_RESOURCEFORK_NAME, nil, 0, 0, 0) == -1, "nothing is left behind")
        #expect(try String(contentsOf: file, encoding: .utf8) == Drawing.whiteStar)
        #expect(await FinderIcon.update(file, draw: drawHere) == .updated)
    }

    @Test func replacesIconsFromEarlierVersions() async throws {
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
        #expect(await FinderIcon.update(file, draw: drawHere) == .updated)
        #expect(!FinderIcon.isOldSVGlanceIcon(file))
    }

    @Test func macOSReadsTheIcon() async throws {
        let folder = try TemporaryFolder()
        let file = try folder.write("star.svg")
        _ = await FinderIcon.update(file, draw: drawHere)
        let icon = NSWorkspace.shared.icon(forFile: file.path)
        for size in [16.0, 32, 128, 256] {
            var place = CGRect(x: 0, y: 0, width: size, height: size)
            let image = try #require(icon.cgImage(forProposedRect: &place, context: nil, hints: nil))
            #expect(pixel(image, x: 0.5, y: 0.5).red > 230, "the star at \(size) points")
            #expect(pixel(image, x: 0.5, y: 0.9).red < 110, "the tile at \(size) points")
        }
        let space = getxattr(file.path, XATTR_RESOURCEFORK_NAME, nil, 0, 0, 0)
        #expect(space > 0 && space < 40_000)
    }

    @Test func leavesLockedFilesAlone() async throws {
        let folder = try TemporaryFolder()
        let file = try folder.write("star.svg")
        try FileManager.default.setAttributes([.posixPermissions: 0o444], ofItemAtPath: file.path)
        #expect(await FinderIcon.update(file, draw: drawHere) == .skipped)
        #expect(!hasIcon(file))
    }

    @Test func aBrokenFileKeepsTheNormalIcon() async throws {
        let folder = try TemporaryFolder()
        let file = try folder.write("star.svg")
        _ = await FinderIcon.update(file, draw: drawHere)
        try Data("<svg".utf8).write(to: file)
        #expect(await FinderIcon.update(file, draw: drawHere) == .skipped)
        #expect(!hasIcon(file))
    }

    @Test func doesNotFollowLinks() async throws {
        let folder = try TemporaryFolder()
        let target = try folder.write("elsewhere/real.svg")
        let link = folder.url.appendingPathComponent("link.svg")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: target)
        #expect(await FinderIcon.update(link, draw: drawHere) == .failed)
        #expect(!hasIcon(target))
    }
}

struct ScopeTests {
    @Test func findsTheRightFiles() throws {
        let folder = try TemporaryFolder()
        let names = [
            "a.svg", "B.SVG", "sub/deep/c.svg", "v1.2/d.svg", "note.txt", ".hidden/e.svg", "node_modules/pkg/f.svg",
            "App.app/Contents/g.svg", "Library/h.svg", "private/i.svg",
        ]
        for name in names { try folder.write(name) }
        try FileManager.default.createDirectory(at: folder.url.appendingPathComponent("folder.svg"), withIntermediateDirectories: true)
        let scope = Scope(roots: [folder.url.path], leftOut: [folder.url.path + "/private"], home: folder.url.path)
        let expected = ["B.SVG", "a.svg", "c.svg", "d.svg"]
        #expect(scope.files(in: folder.url).files.map(\.lastPathComponent).sorted() == expected)
        #expect(scope.files(in: folder.url, entryLimit: 2).hitLimit)

        // Changes reported by the watcher have to follow the same rules.
        let covered = names.filter { $0.lowercased().hasSuffix("svg") && scope.covers(folder.url.path + "/" + $0) }
        #expect(covered.map { ($0 as NSString).lastPathComponent }.sorted() == expected)
        #expect(!scope.covers(folder.url.path + "-other/a.svg"))
        #expect(!scope.covers(folder.url.path + "/node_modules"))
    }

    @Test func iCloudDriveCountsEvenInsideLibrary() throws {
        let folder = try TemporaryFolder()
        let cloud = folder.url.path + "/Library/Mobile Documents/com~apple~CloudDocs"
        try folder.write("Library/Mobile Documents/com~apple~CloudDocs/a.svg")
        let scope = Scope(roots: [folder.url.path, cloud], home: folder.url.path)
        #expect(scope.covers(cloud + "/a.svg"))
        #expect(scope.files(in: URL(fileURLWithPath: cloud)).files.count == 1)
        #expect(scope.files(in: folder.url).files.isEmpty)
    }
}

struct IconUpdaterTests {
    @Test func secondLookChangesNothing() async throws {
        let folder = try TemporaryFolder()
        for number in 1...5 { try folder.write("\(number).svg") }
        let updater = IconUpdater { drawHere }
        let scope = Scope(roots: [folder.url.path])
        #expect(await updater.update([folder.url], in: scope).updated == 5)
        #expect(await updater.update([folder.url], in: scope) == IconUpdater.Summary(found: 5))
        #expect(await updater.removeIcons(in: [folder.url], scope: scope) == 5)
    }

    @Test func aCrashDoesNotStopTheOtherFiles() async throws {
        let folder = try TemporaryFolder()
        try folder.write("a.svg")
        let bad = try folder.write("b.svg", Drawing.blackSquare)
        try folder.write("c.svg")
        let calls = Calls()
        let updater = IconUpdater { { drawing in
            if drawing == Data(Drawing.blackSquare.utf8) { await calls.add(); return .noAnswer }
            return await drawHere(drawing)
        } }
        let scope = Scope(roots: [folder.url.path])
        #expect(await updater.update([folder.url], in: scope).updated == 2)
        #expect(await calls.count == 2, "one more chance")
        _ = await updater.update([folder.url], in: scope)
        #expect(await calls.count == 2, "not over and over")
        try Data(Drawing.whiteStar.utf8).write(to: bad)
        #expect(await updater.update([folder.url], in: scope).updated == 1)
    }

    @Test func looksAtNestedFoldersOnce() {
        let items = ["/a/b", "/a", "/a/b/c", "/ab", "/a b"].map { URL(fileURLWithPath: $0) }
        #expect(IconUpdater.withoutNested(items).map(\.path).sorted() == ["/a", "/a b", "/ab"])
    }

    private actor Calls {
        var count = 0
        func add() { count += 1 }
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
struct PlacesTests {
    /// Runs with settings of its own, and removes them again.
    private func withDefaults(_ test: (UserDefaults) async throws -> Void) async rethrows {
        let name = NSTemporaryDirectory() + "svglance-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer {
            defaults.removePersistentDomain(forName: name)
            try? FileManager.default.removeItem(atPath: name + ".plist")
        }
        try await test(defaults)
    }

    @Test func remembersEverything() async throws {
        let home = try TemporaryFolder(), other = try TemporaryFolder()
        try home.write("inside/a.svg")
        await withDefaults { defaults in
            let places = Places(defaults: defaults, home: home.url.path)
            #expect(places.scope.roots.isEmpty)
            places.coversHome = true
            places.folders = [Places.Folder(other.url.path), Places.Folder(home.url.path + "/inside"), Places.Folder("/Volumes/not connected")]
            let again = Places(defaults: defaults, home: home.url.path)
            #expect(again.scope.roots == [home.url.path, other.url.path], "no folder twice, and none that is not there")
            #expect(again.folders.count == 3)
            #expect(again.folders.filter(\.isAvailable).count == 2)
        }
    }

    @Test(.timeLimit(.minutes(1))) func coversAWholeHomeAndCleansUpAgain() async throws {
        let home = try TemporaryFolder()
        let first = try home.write("Pictures/a.svg")
        let skipped = try home.write("Work/b.svg")
        try await withDefaults { defaults in
            let keeper = FolderKeeper(places: Places(defaults: defaults, home: home.url.path), updater: IconUpdater { drawHere })
            @MainActor func wait(_ what: @MainActor () -> Bool) async throws {
                let deadline = Date().addingTimeInterval(15)
                while !what() {
                    try #require(Date() < deadline, "took too long, status \(keeper.status), \(keeper.summary)")
                    try await Task.sleep(for: .milliseconds(50))
                }
            }
            func hasIcon(_ url: URL) -> Bool { getxattr(url.path, XATTR_RESOURCEFORK_NAME, nil, 0, 0, 0) > 0 }
            keeper.start()
            #expect(!keeper.isActive)
            keeper.coverHome()
            try await wait { hasIcon(first) && hasIcon(skipped) && keeper.status == .idle }
            #expect(keeper.count == 2)
            // A file that shows up later, in a folder that did not exist yet.
            let late = try home.write("New/Folder/c.svg")
            try await wait { hasIcon(late) }
            keeper.leaveOut([home.url.appendingPathComponent("Work")])
            try await wait { !hasIcon(skipped) && keeper.status == .idle }
            #expect(hasIcon(first))
            keeper.stopCoveringHome(removingIcons: true)
            try await wait { !hasIcon(first) && !hasIcon(late) && keeper.status == .idle }
            #expect(!keeper.isActive)
        }
    }
}
