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
