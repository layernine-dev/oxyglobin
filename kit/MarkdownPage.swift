import Foundation

/// Turns Markdown into HTML with the parser of macOS, which knows tables. HTML in the Markdown is shown as text, except `<br>`, and of
/// pictures only their description is there.
enum MarkdownPage {
    /// With `isInline`, tables and the font have their looks with them, for apps that get only the HTML. Without it, the page needs
    /// a style of its own, as `PagePicture` has.
    static func html(of text: String, isInline: Bool = false) throws -> String {
        let parsed = try AttributedString(
            markdown: text,
            options: .init(interpretedSyntax: .full, failurePolicy: .returnPartiallyParsedIfPossible))
        var page = Page(isInline: isInline)
        for run in parsed.runs { page.add(run, String(parsed[run.range].characters)) }
        page.close(to: 0)
        guard isInline else { return page.out }
        // Without the last line, the cursor stays in the last cell of a table.
        return "<div style=\"font-family: Helvetica, Arial, sans-serif\">\(page.out)\(page.out.hasSuffix("</table>") ? "<p><br></p>" : "")</div>"
    }

    private struct Page {
        typealias Part = PresentationIntent.IntentType
        let isInline: Bool
        var out = ""
        /// What is open now, from the outside to the inside.
        var open: [Part] = []
        var columns: [PresentationIntent.TableColumn] = []
        var nextColumn = 0
        var isHeader = false
        /// The list item whose first paragraph was there already.
        var begunItems: Set<Int> = []
        var isStartOfItem = false

        mutating func add(_ run: AttributedString.Runs.Run, _ text: String) {
            let parts = Array((run.presentationIntent?.components ?? []).reversed())
            var same = 0
            while same < min(open.count, parts.count), open[same].identity == parts[same].identity { same += 1 }
            close(to: same)
            for part in parts[same...] { begin(part) }
            if let last = parts.last?.kind, case .thematicBreak = last { return }
            out += inline(run, text)
            isStartOfItem = false
        }

        mutating func close(to count: Int) {
            while open.count > count { end(open.removeLast()) }
        }

        private mutating func begin(_ part: Part) {
            switch part.kind {
            case .header(let level): out += "<h\(level)>"
            case .paragraph:
                if case .listItem? = open.last?.kind {
                    let isFirst = begunItems.insert(open.last!.identity).inserted
                    out += isFirst ? "" : "<br>"
                    isStartOfItem = isFirst
                } else { out += "<p>" }
            case .orderedList: out += "<ol>"
            case .unorderedList: out += "<ul>"
            case .listItem(let ordinal):
                if case .orderedList? = open.last?.kind { out += "<li value=\"\(ordinal)\">" } else { out += "<li>" }
            case .blockQuote: out += "<blockquote>"
            case .codeBlock: out += "<pre><code>"
            case .thematicBreak: out += "<hr>"
            case .table(let all):
                columns = all
                out += isInline ? "<table style=\"border-collapse: collapse\">" : "<table>"
            case .tableHeaderRow: (isHeader, nextColumn) = (true, 0); out += "<tr>"
            case .tableRow: (isHeader, nextColumn) = (false, 0); out += "<tr>"
            case .tableCell(let column):
                fill(to: column)
                beginCell(column)
                nextColumn = column + 1
            @unknown default: break
            }
            open.append(part)
        }

        private mutating func end(_ part: Part) {
            switch part.kind {
            case .header(let level): out += "</h\(level)>"
            case .paragraph: if case .listItem? = open.last?.kind {} else { out += "</p>" }
            case .orderedList: out += "</ol>"
            case .unorderedList: out += "</ul>"
            case .listItem: out += "</li>"
            case .blockQuote: out += "</blockquote>"
            case .codeBlock:
                if out.hasSuffix("\n") { out.removeLast() }
                out += "</code></pre>"
            case .table: out += "</table>"
            case .tableHeaderRow, .tableRow:
                fill(to: columns.count)
                out += "</tr>"
            case .tableCell: out += isHeader ? "</th>" : "</td>"
            case .thematicBreak: break
            @unknown default: break
            }
        }

        /// The parser says nothing about empty cells.
        private mutating func fill(to column: Int) {
            while nextColumn < column {
                beginCell(nextColumn)
                out += isHeader ? "</th>" : "</td>"
                nextColumn += 1
            }
        }

        private mutating func beginCell(_ column: Int) {
            var side = "left"
            if column < columns.count {
                switch columns[column].alignment {
                case .center: side = "center"
                case .right: side = "right"
                default: break
                }
            }
            let border = isInline ? "; border: 1px solid #999999; padding: 5px 8px" : ""
            out += "<\(isHeader ? "th" : "td") style=\"text-align: \(side)\(border)\">"
        }

        private func inline(_ run: AttributedString.Runs.Run, _ text: String) -> String {
            let look = run.inlinePresentationIntent ?? []
            if look.contains(.inlineHTML), text.range(of: #"^<br\s*/?>$"#, options: [.regularExpression, .caseInsensitive]) != nil { return "<br>" }
            if look.contains(.lineBreak) { return "<br>" }
            var html = text
            if isStartOfItem {
                if html.hasPrefix("[ ] ") { html = "☐ " + html.dropFirst(4) }
                if html.lowercased().hasPrefix("[x] ") { html = "☑ " + html.dropFirst(4) }
            }
            html = escaped(html)
            if look.contains(.code) { html = "<code>\(html)</code>" }
            if look.contains(.strikethrough) { html = "<s>\(html)</s>" }
            if look.contains(.emphasized) { html = "<em>\(html)</em>" }
            if look.contains(.stronglyEmphasized) { html = "<strong>\(html)</strong>" }
            if let link = run.link, ["http", "https", "mailto"].contains(link.scheme?.lowercased() ?? "") {
                html = "<a href=\"\(escaped(link.absoluteString))\">\(html)</a>"
            }
            return html
        }

        private func escaped(_ text: String) -> String {
            text.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
                .replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
        }
    }
}
