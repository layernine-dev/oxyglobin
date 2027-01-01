// What the plugin has done outside of the app. One program, because each takes room of its own.
//   clip read /path/of/picture.png                            writes the text in a picture
//   markdown='**Hello**' clip paint /path/of/picture.png      draws Markdown into a new PNG file
//   markdown='**Hello**' clip html                            writes it as HTML
import Foundation

@main struct Clip {
    static func main() async {
        let words = CommandLine.arguments.dropFirst()
        if words.count == 2, words.first == "read" { return readPicture(words.last!) }
        guard let text = ProcessInfo.processInfo.environment["markdown"] else { exit(2) }
        do {
            if words.count == 2, words.first == "paint" {
                umask(0o077) // Only the user can read the file.
                let picture = try await PagePicture.png(of: MarkdownPage.html(of: text))
                try picture.write(to: URL(fileURLWithPath: words.last!))
            } else if words == ["html"] {
                print(try MarkdownPage.html(of: text, isInline: true))
            } else {
                exit(2)
            }
        } catch {
            FileHandle.standardError.write(Data("\(error)\n".utf8))
            exit(error is PagePicture.TooLong ? 3 : 1)
        }
    }
}
