import AppKit
import Testing

struct BackdropTests {
    @Test func picksABackdropTheDrawingShowsUpOn() throws {
        #expect(try Drawing.load(Drawing.whiteStar).tone == .light)
        #expect(try Drawing.load(Drawing.blackSquare).tone == .dark)
        #expect(Backdrop.automatic.resolved(for: .light).isDark)
        #expect(!Backdrop.automatic.resolved(for: .dark).isDark)
        #expect(Backdrop.grey.resolved(for: .light) == .grey)
    }

    @Test func aWhiteDrawingStandsOutOnItsTile() throws {
        for size in [16, 32, 64, 512] {
            let image = try #require(IconTile.bitmap(Drawing.load(Drawing.whiteStar), pixels: size))
            #expect(pixel(image, x: 0.5, y: 0.5).red > 230, "the star at \(size) pixels")
            #expect(pixel(image, x: 0.5, y: 0.93).red < 110, "the tile at \(size) pixels")
            #expect(pixel(image, x: 0, y: 0).alpha < 128, "round corners at \(size) pixels")
        }
    }
}

struct CanvasGeometryTests {
    private func geometry(_ artwork: CGSize = CGSize(width: 100, height: 50)) -> CanvasGeometry {
        var geometry = CanvasGeometry()
        geometry.artwork = artwork
        geometry.canvas = CGRect(x: 0, y: 0, width: 800, height: 600)
        geometry.clear = CGRect(x: 0, y: 0, width: 800, height: 550)
        return geometry
    }

    @Test func fitsInTheClearPart() {
        let geometry = geometry()
        #expect(geometry.clear.contains(geometry.frame))
        #expect(abs(geometry.frame.midY - 275) < 0.01)
    }

    @Test func zoomKeepsThePointUnderThePointer() {
        var geometry = geometry()
        geometry.fit()
        let point = CGPoint(x: 500, y: 300)
        func place(_ g: CanvasGeometry) -> CGPoint {
            CGPoint(x: (point.x - g.frame.minX) / g.frame.width, y: (point.y - g.frame.minY) / g.frame.height)
        }
        let before = place(geometry)
        geometry.zoom(to: geometry.scale * 3, around: point)
        let after = place(geometry)
        #expect(abs(before.x - after.x) < 0.0001 && abs(before.y - after.y) < 0.0001)
    }

    @Test(arguments: [1.0, 2.0]) func theDrawingSitsOnWholePixels(screenScale: CGFloat) {
        for width in stride(from: 401.0, to: 900, by: 37) {
            var geometry = geometry(CGSize(width: 24, height: 24))
            geometry.canvas.size.width = width
            geometry.clear.size.width = width
            for zoom in [nil, 3.7, 41.3] as [CGFloat?] {
                if let zoom { geometry.zoom(to: zoom, around: CGPoint(x: 123, y: 217)) }
                let visible = geometry.visible(screenScale: screenScale)
                for edge in [visible.minX, visible.minY, visible.maxX, visible.maxY] {
                    #expect((edge * screenScale).rounded() == edge * screenScale)
                }
                #expect(visible.contains(geometry.frame.intersection(geometry.canvas)))
            }
        }
    }

    @Test func theDrawingCannotBeLost() {
        var geometry = geometry()
        geometry.zoom(to: 1)
        geometry.pan(by: CGPoint(x: 100_000, y: -100_000))
        #expect(geometry.frame.intersects(geometry.clear))
    }

    @Test func turningSwapsTheSides() {
        var geometry = geometry()
        geometry.quarterTurns = 1
        #expect(geometry.turnedArtwork == CGSize(width: 50, height: 100))
        #expect(geometry.clear.contains(geometry.frame))
    }

    @Test func extremeShapesStayFinite() {
        for size in [CGSize(width: 1, height: 100_000), CGSize(width: 0.01, height: 0.01)] {
            var geometry = geometry(size)
            geometry.zoom(to: .greatestFiniteMagnitude)
            geometry.zoom(to: 0)
            #expect(geometry.frame.width.isFinite && geometry.frame.width > 0)
        }
    }
}
