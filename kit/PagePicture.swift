import AppKit
import WebKit

/// Makes a picture of HTML, such as a table for a chat that only takes pictures. For a helper, because WebKit takes a lot of
/// memory, which is gone when the program ends. Nothing in the page runs, and nothing is loaded from the web.
@MainActor
enum PagePicture {
    struct TooLong: Error {}
    struct Failed: Error {}

    /// In points. Only what cannot be broken into lines, such as a table with many columns, gets wider.
    static let widest = 640.0
    private static let longest = 8000.0
    /// Pixels for each point.
    private static let scale = 2.0

    private struct Colors { let back, text, line, fill, quiet, link: String }
    private static let light = Colors(back: "#ffffff", text: "#1d1d1f", line: "#d2d2d7", fill: "#f2f2f5", quiet: "#6e6e73", link: "#0066cc")
    private static let dark = Colors(back: "#1c1c1e", text: "#f5f5f7", line: "#48484a", fill: "#2c2c2e", quiet: "#a1a1a6", link: "#6cb4ff")

    private static func style(_ c: Colors) -> String { """
        * { box-sizing: border-box } html { background: \(c.back); -webkit-print-color-adjust: exact }
        body { margin: 0; padding: 18px; width: fit-content; max-width: \(Int(widest))px; color: \(c.text);
            font: 15px/1.45 -apple-system, sans-serif; overflow-wrap: break-word }
        body > :first-child { margin-top: 0 } body > :last-child { margin-bottom: 0 }
        h1 { font-size: 22px } h2 { font-size: 19px } h3, h4, h5, h6 { font-size: 16px }
        h1, h2, h3, h4, h5, h6 { line-height: 1.25; margin: 18px 0 8px }
        p, ul, ol, pre, blockquote, table { margin: 10px 0 } ul, ol { padding-left: 24px }
        table { border-collapse: collapse; font-variant-numeric: tabular-nums }
        th, td { border: 1px solid \(c.line); padding: 7px 12px; text-align: left; vertical-align: top }
        th { background: \(c.fill); font-weight: 600 }
        code, pre { font: 13px/1.45 ui-monospace, monospace; background: \(c.fill); border-radius: 5px }
        code { padding: 1px 4px } pre { padding: 10px 12px; white-space: pre-wrap } pre code { padding: 0 }
        blockquote { margin-left: 0; padding-left: 12px; border-left: 3px solid \(c.line); color: \(c.quiet) }
        a { color: \(c.link) } hr { border: 0; border-top: 1px solid \(c.line) }
        """ }

    /// A PNG file that is as small as the page allows. `html` is what goes into the body.
    static func png(of html: String, isDark: Bool = false) async throws -> Data {
        _ = NSApplication.shared
        let settings = WKWebViewConfiguration()
        settings.websiteDataStore = .nonPersistent()
        settings.defaultWebpagePreferences.allowsContentJavaScript = false
        let view = WKWebView(frame: CGRect(x: 0, y: 0, width: widest, height: 100), configuration: settings)
        view.appearance = NSAppearance(named: isDark ? .darkAqua : .aqua)
        let waiter = Waiter()
        view.navigationDelegate = waiter
        try await waiter.load("""
            <!doctype html><meta charset="utf-8">
            <meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; img-src data:">
            <style>\(style(isDark ? dark : light))</style><body>\(html)</body>
            """, in: view)
        // Not `offsetWidth`, which can round down, and then the last word gets a line that has no room.
        let size = try await view.evaluateJavaScript("""
            [Math.max(document.body.getBoundingClientRect().width, ...[...document.querySelectorAll("table")].map(t => t.getBoundingClientRect().right + 18)),
                document.body.getBoundingClientRect().height]
            """) as? [Double]
        guard let size, size[0] >= 1, size[1] >= 1 else { throw Failed() }
        guard size[0] <= longest, size[1] <= longest else { throw TooLong() }
        let area = CGRect(x: 0, y: 0, width: size[0].rounded(.up), height: size[1].rounded(.up))
        view.frame = area
        // As a PDF first, because a snapshot has only as many pixels as the screen.
        let wanted = WKPDFConfiguration()
        wanted.rect = area
        return try draw(try await view.pdf(configuration: wanted), area.size)
    }

    private static func draw(_ pdf: Data, _ size: CGSize) throws -> Data {
        guard let source = CGDataProvider(data: pdf as CFData), let page = CGPDFDocument(source)?.page(at: 1),
            let colors = CGColorSpace(name: CGColorSpace.sRGB),
            let canvas = CGContext(
                data: nil, width: Int(size.width * scale), height: Int(size.height * scale), bitsPerComponent: 8, bytesPerRow: 0,
                space: colors, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
        else { throw Failed() }
        canvas.scaleBy(x: scale, y: scale)
        canvas.drawPDFPage(page)
        guard let image = canvas.makeImage() else { throw Failed() }
        let bitmap = NSBitmapImageRep(cgImage: image)
        bitmap.size = size // So that it is not shown twice as large.
        guard let png = bitmap.representation(using: .png, properties: [:]) else { throw Failed() }
        return png
    }

    private final class Waiter: NSObject, WKNavigationDelegate {
        private var waiting: CheckedContinuation<Void, Error>?

        func load(_ page: String, in view: WKWebView) async throws {
            try await withCheckedThrowingContinuation { waiting = $0; view.loadHTMLString(page, baseURL: nil) }
        }

        private func end(_ result: Result<Void, Error>) {
            waiting?.resume(with: result)
            waiting = nil
        }

        func webView(_ view: WKWebView, didFinish navigation: WKNavigation!) { end(.success(())) }
        func webView(_ view: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { end(.failure(error)) }
        func webView(_ view: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { end(.failure(error)) }
        func webViewWebContentProcessDidTerminate(_ view: WKWebView) { end(.failure(Failed())) }
    }
}
