import AppKit

/// Reads, writes and removes the custom icon of one SVG file. The drawing itself is never touched: macOS
/// keeps the icon next to the file's contents, in its resource fork.
enum FinderIcon {
    enum Outcome: Equatable {
        case updated, upToDate, skipped, failed
        /// The helper crashed or took too long on this file.
        case noAnswer
    }

    /// Bump this when the look changes, so existing icons are drawn again once.
    static let style = 2
    private static let markName = "com.svglance.icon"
    private static let finderInfoName = "com.apple.FinderInfo"

    /// Gives the file an icon, unless it already has the right one or one the user picked themselves.
    static func update(_ url: URL, draw: IconUpdater.Draw) async -> Outcome {
        guard let before = FileState(url) else { return .failed }
        // Reading an iCloud file that is not on this Mac would download it.
        if before.isInCloudOnly { return .skipped }
        let mark = readMark(url)
        if let mark, mark == before.mark { return .upToDate }
        if mark == nil, before.hasCustomIcon, !isOldSVGlanceIcon(url) { return .skipped }

        var answer = IconHelper.Answer.notDrawable
        var drawing = Data()
        if before.size <= SVGArtwork.iconLimit {
            guard let data = try? Data(contentsOf: url) else { return .skipped }
            drawing = data
            answer = await draw(data)
        }
        switch answer {
        case .noAnswer:
            return .noAnswer
        case .notDrawable:
            // A file that can't be drawn keeps the normal document icon instead of an outdated picture.
            if mark != nil { remove(url) }
            return .skipped
        case .icon(let icon):
            // Saved while it was being drawn. The watcher reports that too, so the next look gets it right.
            guard FileState(url)?.mark == before.mark else { return .skipped }
            var info = finderInfo(url) ?? [UInt8](repeating: 0, count: 32)
            info[8] |= customIconFlag
            guard write(IconFile.resourceFork(with: icon), XATTR_RESOURCEFORK_NAME, to: url), write(Data(info), finderInfoName, to: url) else {
                // Locked and read-only files are not ours to change.
                return [EACCES, EPERM, EROFS, ENOTSUP].contains(errno) ? .skipped : .failed
            }
            restoreDate(before.changed, of: url, drawing: drawing)
            NSWorkspace.shared.noteFileSystemChanged(url.path)
            // Look at the date before the contents. If someone saves the file in the meantime, one of the two is off,
            // and without a mark the next look draws it again.
            guard let after = FileState(url), (try? Data(contentsOf: url)) == drawing else { return .updated }
            _ = write(Data(after.mark.utf8), markName, to: url)
            return .updated
        }
    }

    /// Changing the icon also sets the file's modified date to now. The drawing did not change, so put the date back,
    /// unless someone saved the file at the same moment.
    private static func restoreDate(_ date: timespec, of url: URL, drawing: Data?) {
        guard let drawing, (try? Data(contentsOf: url)) == drawing else { return }
        utimensat(AT_FDCWD, url.path, [timespec(tv_sec: 0, tv_nsec: Int(UTIME_OMIT)), date], AT_SYMLINK_NOFOLLOW)
    }

    /// Takes away an icon SVGlance made. Icons from anywhere else stay.
    @discardableResult
    static func remove(_ url: URL) -> Bool {
        guard let state = FileState(url), readMark(url) != nil || (state.hasCustomIcon && isOldSVGlanceIcon(url)) else { return false }
        let drawing = try? Data(contentsOf: url)
        if var info = finderInfo(url) {
            info[8] &= ~customIconFlag
            if info.allSatisfy({ $0 == 0 }) { removexattr(url.path, finderInfoName, XATTR_NOFOLLOW) }
            else { _ = write(Data(info), finderInfoName, to: url) }
        }
        removexattr(url.path, XATTR_RESOURCEFORK_NAME, XATTR_NOFOLLOW)
        removexattr(url.path, markName, XATTR_NOFOLLOW)
        restoreDate(state.changed, of: url, drawing: drawing)
        NSWorkspace.shared.noteFileSystemChanged(url.path)
        return FileState(url)?.hasCustomIcon == false
    }

    /// Changes whenever the file is saved or replaced.
    static func identity(_ url: URL) -> String { url.path + (FileState(url)?.mark ?? "") }

    /// Versions up to 0.1.5 left no mark, but always drew the same two greys into the corners.
    static func isOldSVGlanceIcon(_ url: URL) -> Bool {
        let icon = NSWorkspace.shared.icon(forFile: url.path)
        let side = 256
        guard let context = CGContext.bitmap(width: side, height: side) else { return false }
        context.asCurrent { icon.draw(in: CGRect(x: 0, y: 0, width: side, height: side)) }
        guard let pixels = context.data?.assumingMemoryBound(to: UInt8.self) else { return false }
        func isGrey(_ x: Int, _ y: Int, _ value: Int) -> Bool {
            let pixel = pixels + y * context.bytesPerRow + x * 4
            return pixel[3] == 255 && (0..<3).allSatisfy { abs(Int(pixel[$0]) - value) <= 10 }
        }
        let near = 8, far = side - 9
        return isGrey(near, near, 209) != isGrey(near, near, 176) && [(near, near), (near, far), (far, near), (far, far)]
            .allSatisfy { isGrey($0, $1, 200) || isGrey($0, $1, 209) || isGrey($0, $1, 160) || isGrey($0, $1, 176) }
    }

    // MARK: The mark

    private struct FileState {
        let size: Int64
        let mark: String
        let changed: timespec
        let hasCustomIcon: Bool
        let isInCloudOnly: Bool

        init?(_ url: URL) {
            var info = stat()
            guard lstat(url.path, &info) == 0, info.st_mode & S_IFMT == S_IFREG else { return nil }
            size = info.st_size
            mark = "\(FinderIcon.style):\(info.st_size):\(info.st_mtimespec.tv_sec).\(info.st_mtimespec.tv_nsec)"
            changed = info.st_mtimespec
            isInCloudOnly = info.st_flags & UInt32(SF_DATALESS) != 0
            hasCustomIcon = finderInfo(url).map { $0[8] & customIconFlag != 0 } ?? false
        }
    }

    private static func readMark(_ url: URL) -> String? {
        var buffer = [UInt8](repeating: 0, count: 128)
        let length = getxattr(url.path, markName, &buffer, buffer.count, 0, XATTR_NOFOLLOW)
        return length > 0 ? String(decoding: buffer[..<length], as: UTF8.self) : nil
    }

    /// The Finder flag that says "has its own icon".
    private static let customIconFlag: UInt8 = 0x04

    private static func finderInfo(_ url: URL) -> [UInt8]? {
        var info = [UInt8](repeating: 0, count: 32)
        return getxattr(url.path, finderInfoName, &info, 32, 0, XATTR_NOFOLLOW) == 32 ? info : nil
    }

    private static func write(_ data: Data, _ name: String, to url: URL) -> Bool {
        data.withUnsafeBytes { setxattr(url.path, name, $0.baseAddress, $0.count, 0, XATTR_NOFOLLOW) } == 0
    }
}
