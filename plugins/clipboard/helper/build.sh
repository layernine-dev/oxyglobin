# Builds the program that reads the text in a picture and shows what Markdown looks like. $1 is the folder for it.
set -e
here="$(dirname "$0")"
kit="$here/../../../kit"
xcrun swiftc -Osize -target arm64-apple-macos26.0 -Xlinker -dead_strip -Xlinker -x -parse-as-library \
    "$kit/PagePicture.swift" "$kit/MarkdownPage.swift" "$here"/*.swift -o "$1/clip"
