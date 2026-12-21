import AppKit

/// Reads, writes and removes the custom icon of one SVG file. The drawing itself is never touched: macOS
/// keeps the icon next to the file's contents, in its resource fork.
enum FinderIcon {
    enum Outcome: Equatable {
        case updated, upToDate, skipped, failed
    }

    /// Bump this when the look changes, so existing icons are drawn again once.
    static let style = 2
    private static let markName = "com.svglance.icon"

    /// Gives the file an icon, unless it already has the right one or one the user picked themselves.
    static func update(_ url: URL) -> Outcome {
        guard let before = FileState(url) else { return .failed }
        // Reading an iCloud file that is not on this Mac would download it.
        if before.isInCloudOnly { return .skipped }
        let mark = readMark(url)
        if let mark, mark == before.mark { return .upToDate }
        if mark == nil, before.hasCustomIcon, !isOldSVGlanceIcon(url) { return .skipped }

        guard before.size <= SVGArtwork.iconLimit, let drawing = try? Data(contentsOf: url),
              let artwork = try? SVGArtwork(data: drawing), let icon = image(for: artwork)
        else {
            // A file that can't be drawn keeps the normal document icon instead of an outdated picture.
            if mark != nil { remove(url) }
            return .skipped
        }
        guard setIcon(icon, of: url, drawing: drawing, date: before.changed) else { return .failed }
        // Look at the date before the contents. If someone saves the file in the meantime, one of the two is off,
        // and without a mark the next look draws it again.
        guard let after = FileState(url), (try? Data(contentsOf: url)) == drawing else { return .updated }
        writeMark(after.mark, to: url)
        return .updated
    }

    /// Setting an icon also sets the file's modified date to now. The drawing did not change, so put the date back,
    /// unless someone saved the file at the same moment.
    private static func setIcon(_ icon: NSImage?, of url: URL, drawing: Data?, date: timespec) -> Bool {
        guard NSWorkspace.shared.setIcon(icon, forFile: url.path) else { return false }
        if let drawing, (try? Data(contentsOf: url)) == drawing {
            let times = [timespec(tv_sec: 0, tv_nsec: Int(UTIME_OMIT)), date]
            utimensat(AT_FDCWD, url.path, times, AT_SYMLINK_NOFOLLOW)
        }
        return true
    }

    /// Takes away an icon SVGlance made. Icons from anywhere else stay.
    @discardableResult
    static func remove(_ url: URL) -> Bool {
        guard let state = FileState(url), readMark(url) != nil || (state.hasCustomIcon && isOldSVGlanceIcon(url)) else { return false }
        guard setIcon(nil, of: url, drawing: try? Data(contentsOf: url), date: state.changed) else { return false }
        removexattr(url.path, markName, 0)
        // macOS leaves an empty resource fork behind, which is always this long. Anything longer is not ours.
        if getxattr(url.path, XATTR_RESOURCEFORK_NAME, nil, 0, 0, 0) == 286 { removexattr(url.path, XATTR_RESOURCEFORK_NAME, 0) }
        return true
    }

    static func image(for artwork: SVGArtwork) -> NSImage? {
        let icon = NSImage(size: NSSize(width: 256, height: 256))
        // Exactly the sizes Finder needs. macOS scales these for everything in between.
        for (pixels, points) in [(512, 256), (64, 32), (32, 16)] {
            guard let bitmap = IconTile.bitmap(artwork, pixels: pixels) else { return nil }
            let representation = NSBitmapImageRep(cgImage: bitmap)
            representation.size = NSSize(width: points, height: points)
            icon.addRepresentation(representation)
        }
        return icon
    }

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
            var finderInfo = [UInt8](repeating: 0, count: 32)
            // Bit 0x0400 of the Finder flags says "has a custom icon".
            hasCustomIcon = getxattr(url.path, "com.apple.FinderInfo", &finderInfo, 32, 0, 0) == 32 && finderInfo[8] & 0x04 != 0
        }
    }

    private static func readMark(_ url: URL) -> String? {
        var buffer = [UInt8](repeating: 0, count: 128)
        let length = getxattr(url.path, markName, &buffer, buffer.count, 0, 0)
        return length > 0 ? String(decoding: buffer[..<length], as: UTF8.self) : nil
    }

    private static func writeMark(_ mark: String, to url: URL) {
        let bytes = Array(mark.utf8)
        setxattr(url.path, markName, bytes, bytes.count, 0, 0)
    }
}
