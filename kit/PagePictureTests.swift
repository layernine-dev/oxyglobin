import AppKit

@main struct PagePictureTests {
    @MainActor static func main() async throws {
        func picture(_ html: String) async throws -> NSBitmapImageRep { NSBitmapImageRep(data: try await PagePicture.png(of: html))! }
        func table(_ columns: Int) -> String { "<table><tr>\(String(repeating: "<td>2027-01-01</td>", count: columns))</tr></table>" }

        let small = try await picture(table(1))
        precondition(small.size.width < 200 && small.size.height < 100, "a small table makes a small picture")
        precondition(small.pixelsWide == Int(small.size.width) * 2, "it is sharp")
        for line in ["Hallo Welt", "Treffen um 11:15 Uhr", "<b>Zebrafink Quittung 4711</b>", "one", "a few more words"] {
            let short = try await picture("<p>\(line)</p>")
            var ink = 0
            for y in (short.pixelsHigh - 30)..<short.pixelsHigh {
                for x in 0..<short.pixelsWide where short.colorAt(x: x, y: y)!.brightnessComponent < 0.9 { ink += 1 }
            }
            precondition(ink == 0, "“\(line)” stays on its line")
        }
        for isDark in [false, true] {
            let page = NSBitmapImageRep(data: try await PagePicture.png(of: "<p>Hello</p>", isDark: isDark))!
            var (least, most) = (1.0, 0.0)
            for y in 0..<page.pixelsHigh {
                for x in 0..<page.pixelsWide {
                    let light = page.colorAt(x: x, y: y)!.brightnessComponent
                    let isEdge = x == 0 || y == 0 || x == page.pixelsWide - 1 || y == page.pixelsHigh - 1
                    if isEdge { precondition(isDark ? light < 0.2 : light > 0.9, "its color reaches every edge") }
                    (least, most) = (min(least, light), max(most, light))
                }
            }
            precondition(least < 0.3 && most > 0.8, "the text can be read")
        }
        let text = try await picture("<p>\(String(repeating: "word ", count: 300))</p>")
        precondition(text.size.width <= PagePicture.widest && text.size.height > 100, "long text has lines")
        let wide = try await picture(table(20))
        precondition(wide.size.width > PagePicture.widest, "a wide table is not cut off")
        do {
            _ = try await PagePicture.png(of: String(repeating: "<p>a</p>", count: 2000))
            preconditionFailure("a page without an end makes no picture")
        } catch is PagePicture.TooLong {}
        print("PagePicture: ok")
    }
}
