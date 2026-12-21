import AppKit
import Testing

struct SVGArtworkTests {
    private func problem(_ text: String) -> SVGProblem? {
        do throws(SVGProblem) { _ = try SVGArtwork(data: Data(text.utf8)); return nil } catch { return error }
    }

    private func problem(at url: URL, limit: Int = SVGArtwork.viewerLimit) -> SVGProblem? {
        do throws(SVGProblem) { _ = try SVGArtwork.load(url, limit: limit); return nil } catch { return error }
    }

    @Test func readsTheSize() throws {
        #expect(try Drawing.load(Drawing.whiteStar).size == CGSize(width: 64, height: 64))
        #expect(try Drawing.load(Drawing.svg("<rect/>", size: #"viewBox="0 0 30 10""#)).size == CGSize(width: 30, height: 10))
    }

    @Test func drawsWithoutAViewBox() throws {
        let artwork = try Drawing.load(Drawing.svg(##"<rect width="20" height="20" fill="#ff0000"/>"##, size: #"width="20" height="20""#))
        let image = try #require(artwork.bitmap(longestSide: 40))
        #expect(pixel(image, x: 0.9, y: 0.9).red > 240)
    }

    @Test func readsUTF16() throws {
        let text = #"<?xml version="1.0" encoding="UTF-16"?>"# + Drawing.blackSquare
        #expect(try SVGArtwork(data: #require(text.data(using: .utf16))).size.width == 64)
    }

    @Test func namesTheMistake() {
        #expect(problem("") == .empty)
        #expect(problem(" \n ") == .empty)
        #expect(problem("<svg xmlns=\"http://www.w3.org/2000/svg\">\n<g>\n</a></svg>") == .broken(line: 3))
        if case .broken = problem("hello") {} else { Issue.record("plain text should not open") }
        #expect(problem(Drawing.whiteStar) == nil)
    }

    @Test func namesMissingLockedAndLargeFiles() throws {
        let folder = try TemporaryFolder()
        #expect(problem(at: folder.url.appendingPathComponent("gone.svg")) == .missing)
        let file = try folder.write("a.svg")
        #expect(problem(at: file, limit: 10) == .tooBig(bytes: Drawing.whiteStar.utf8.count, limit: 10))
        try FileManager.default.setAttributes([.posixPermissions: 0], ofItemAtPath: file.path)
        #expect(problem(at: file) == .noAccess)
    }

    @Test func everyProblemHasWords() {
        for problem in [SVGProblem.missing, .noAccess, .tooBig(bytes: 60_000_000, limit: 50_000_000), .empty, .broken(line: 4), .broken(line: nil)] {
            #expect(!problem.title.isEmpty && !problem.detail.isEmpty)
        }
    }

    @Test func turnsClockwise() throws {
        // Red at the top left moves to the top right.
        let artwork = try Drawing.load(Drawing.svg(##"<rect width="20" height="20" fill="#ff0000"/>"##, size: #"viewBox="0 0 80 40""#))
        let image = try #require(artwork.bitmap(longestSide: 80, quarterTurns: 1))
        #expect(image.width == 40 && image.height == 80)
        #expect(pixel(image, x: 0.9, y: 0.05).red > 240)
        #expect(pixel(image, x: 0.1, y: 0.05).alpha == 0)
    }

    @Test func exportKeepsTheShapeAndStaysTransparent() throws {
        let artwork = try Drawing.load(Drawing.svg(#"<circle cx="100" cy="50" r="20"/>"#, size: #"viewBox="0 0 200 100""#))
        #expect(PNGSize.original.longestSide(for: artwork.size) == 200)
        #expect(PNGSize.double.title(for: artwork.size) == "2x, 400 × 200 px")
        #expect(PNGSize.quadruple.longestSide(for: CGSize(width: 9000, height: 10)) == 16_384)
        let data = try #require(artwork.pngData(longestSide: 512, quarterTurns: 0))
        let image = try #require(NSBitmapImageRep(data: data)?.cgImage)
        #expect(image.width == 512 && image.height == 256)
        #expect(pixel(image, x: 0.02, y: 0.02).alpha == 0)
    }
}

/// SVG files come from anywhere. These tests hold the system renderer to what SVGlance promises about it.
struct SVGSafetyTests {
    private let red = "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8DwHwAFBQIAX8jx0gAAAABJRU5ErkJggg=="

    @Test func doesNotLoadOtherFiles() throws {
        let folder = try TemporaryFolder()
        let picture = folder.url.appendingPathComponent("secret.png")
        try #require(Data(base64Encoded: red)).write(to: picture)
        // The renderer draws a red cross for every linked picture. It has to be the same cross whether or not
        // the file is there, or the renderer did look at it.
        func draw(_ link: String) throws -> Data? {
            let file = try folder.write("a.svg", Drawing.svg(#"<image href="\#(link)" xlink:href="\#(link)" width="64" height="64"/>"#))
            return try SVGArtwork.load(file, limit: 1_000_000).pngData(longestSide: 64, quarterTurns: 0)
        }
        let missing = try #require(try draw("not-there.png"))
        for link in [picture.absoluteString, picture.path, "secret.png"] { #expect(try draw(link) == missing) }
    }

    @Test func doesNotReadExternalEntities() throws {
        let folder = try TemporaryFolder()
        let secret = try folder.write("secret.txt", "SECRET")
        let text = #"<!DOCTYPE svg [<!ENTITY x SYSTEM "\#(secret.absoluteString)">]>"#
            + Drawing.svg(#"<text x="0" y="40" font-size="40">&x;</text>"#)
        // Refusing the file is fine too. Showing the other file's text is not.
        guard let image = (try? Drawing.load(text))?.bitmap(longestSide: 64) else { return }
        for x in stride(from: 0.05, to: 1, by: 0.05) { #expect(pixel(image, x: x, y: 0.5).alpha == 0) }
    }

    @Test func doesNotRunScripts() throws {
        let artwork = try Drawing.load(Drawing.svg(
            ##"<rect id="r" width="64" height="64" fill="#00ff00" onload="this.setAttribute('fill','#ff0000')"/>"##
                + ##"<script>document.getElementById("r").setAttribute("fill","#ff0000")</script>"##))
        let colour = try pixel(#require(artwork.bitmap(longestSide: 64)), x: 0.5, y: 0.5)
        #expect(colour.green > 200 && colour.red < 130)
    }

    @Test(.timeLimit(.minutes(1))) func survivesEntityBombs() {
        var text = "<!DOCTYPE svg [<!ENTITY a0 \"aaaaaaaaaa\">"
        for level in 1...12 { text += "<!ENTITY a\(level) \"" + String(repeating: "&a\(level - 1);", count: 10) + "\">" }
        _ = try? Drawing.load(text + "]>" + Drawing.svg("<text>&a12;</text>"))
    }

    @Test(.timeLimit(.minutes(1))) func survivesDeepNesting() {
        _ = try? Drawing.load(Drawing.svg(String(repeating: "<g>", count: 20_000) + String(repeating: "</g>", count: 20_000)))
    }

    @Test func survivesAFileThatUsesItself() throws {
        let artwork = try? Drawing.load(Drawing.svg(##"<g id="a"><use href="#a" xlink:href="#a"/></g>"##))
        _ = artwork?.bitmap(longestSide: 64)
    }
}
