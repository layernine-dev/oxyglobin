import AppKit

@main struct MarkdownPageTests {
    @MainActor static func main() throws {
        func check(_ text: String, _ wanted: String) throws {
            let html = try MarkdownPage.html(of: text)
            precondition(html == wanted, "\(text)\n  gives \(html)\n  not   \(wanted)")
        }
        try check("# A *b*\n\nc **d** `<e>`\n\n---\n\n> q", "<h1>A <em>b</em></h1><p>c <strong>d</strong> <code>&lt;e&gt;</code></p><hr><blockquote><p>q</p></blockquote>")
        try check("- [x] a\n- b\n  1. c\n", "<ul><li>☑ a</li><li>b<ol><li value=\"1\">c</li></ol></li></ul>")
        try check("```\na\n\n b\n```", "<pre><code>a\n\n b</code></pre>")
        try check("[a](https://a.example) [b](javascript:x)", "<p><a href=\"https://a.example\">a</a> b</p>")
        try check("| ü | n |\n|---|---:|\n| | 1<br>2 |\n| a | |", """
            <table><tr><th style="text-align: left">ü</th><th style="text-align: right">n</th></tr>\
            <tr><td style="text-align: left"></td><td style="text-align: right">1<br>2</td></tr>\
            <tr><td style="text-align: left">a</td><td style="text-align: right"></td></tr></table>
            """)

        // As an app reads it from the clipboard.
        let html = "<meta charset=\"utf-8\">" + (try MarkdownPage.html(of: "| ü |\n|---|\n| a |", isInline: true))
        let pasted = NSAttributedString(html: Data(html.utf8), documentAttributes: nil)!
        func blocks(_ at: Int) -> Int { (pasted.attribute(.paragraphStyle, at: at, effectiveRange: nil) as? NSParagraphStyle)?.textBlocks.count ?? 0 }
        precondition(pasted.string.hasPrefix("ü") && blocks(0) == 1, "a table stays a table")
        precondition(blocks(pasted.length - 1) == 0, "the cursor is below the table afterwards")
        print("MarkdownPage: ok")
    }
}
