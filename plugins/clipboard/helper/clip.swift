// What the plugin has done outside of the app. One program, because each takes room of its own.
//   clip read /path/of/picture.png                            writes the text in a picture
//   markdown='**Hello**' clip paint /path/of/picture.png dark draws Markdown into a new PNG file. Or `light`, or `system`
//   markdown='**Hello**' clip html                            writes it as HTML
import AppKit

@main struct Clip {
    @MainActor static func main() async {
        let words = CommandLine.arguments.dropFirst()
        if words.count == 2, words.first == "read" { return readPicture(words.last!) }
        guard let text = ProcessInfo.processInfo.environment["markdown"] else { exit(2) }
        do {
            if words.count == 3, words.first == "paint" {
                umask(0o077) // Only the user can read the file.
                let isDark = words.last == "dark" || (words.last == "system" && isMacDark)
                let picture = try await PagePicture.png(of: MarkdownPage.html(of: text), isDark: isDark)
                try picture.write(to: URL(fileURLWithPath: words[words.startIndex + 1]))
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

    /// Asks AppKit, because the setting `AppleInterfaceStyle` can be missing although macOS is dark.
    @MainActor private static var isMacDark: Bool {
        NSApplication.shared.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
    }
}
