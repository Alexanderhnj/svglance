// Renders an SVG or HTML file to PNG with WebKit, which supports the filters the app icon uses.
// Usage: swift scripts/render-svg.swift <input> <width> <height> <output.png> [<input> ...more sets of four]
import AppKit
import WebKit

@MainActor
final class Renderer: NSObject, WKNavigationDelegate {
    private var jobs: [[String]]
    private var webView: WKWebView?

    init(jobs: [[String]]) { self.jobs = jobs }

    func next() {
        guard let job = jobs.first else { exit(0) }
        let size = CGSize(width: Double(job[1])!, height: Double(job[2])!)
        let url = URL(fileURLWithPath: job[0])
        let view = WKWebView(frame: CGRect(origin: .zero, size: size))
        view.setValue(false, forKey: "drawsBackground")
        view.navigationDelegate = self
        webView = view
        if url.pathExtension == "svg" {
            let svg = try! Data(contentsOf: url).base64EncodedString()
            view.loadHTMLString(
                "<style>*{margin:0}img{display:block;width:100vw;height:100vh}</style><img src='data:image/svg+xml;base64,\(svg)'>",
                baseURL: nil)
        } else {
            view.loadFileURL(url, allowingReadAccessTo: URL(fileURLWithPath: FileManager.default.currentDirectoryPath))
        }
    }

    func webView(_ view: WKWebView, didFinish navigation: WKNavigation!) {
        let job = jobs.removeFirst()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            view.takeSnapshot(with: nil) { image, error in
                guard let image else { fatalError("\(job[0]): \(String(describing: error))") }
                let width = Int(job[1])!, height = Int(job[2])!
                let context = CGContext(
                    data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
                context.interpolationQuality = .high
                NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
                image.draw(in: NSRect(x: 0, y: 0, width: width, height: height))
                let png = NSBitmapImageRep(cgImage: context.makeImage()!).representation(using: .png, properties: [:])!
                try! png.write(to: URL(fileURLWithPath: job[3]))
                print(job[3])
                self.next()
            }
        }
    }
}

let arguments = Array(CommandLine.arguments.dropFirst())
MainActor.assumeIsolated {
    let renderer = Renderer(jobs: stride(from: 0, to: arguments.count, by: 4).map { Array(arguments[$0..<$0 + 4]) })
    NSApplication.shared.setActivationPolicy(.prohibited)
    renderer.next()
    NSApplication.shared.run()
}
