# Builds the program that reads the text in a picture. $1 is the folder for it.
set -e
xcrun swiftc -O -target arm64-apple-macos15.0 "$(dirname "$0")/read.swift" -o "$1/read"
