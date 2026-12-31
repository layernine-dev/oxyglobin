#!/bin/bash
set -euo pipefail
here="$(dirname "$0")"
export MACOSX_DEPLOYMENT_TARGET="$(xcrun --sdk macosx --show-sdk-version)"
xcrun swiftc -j 2 -O -parse-as-library "$here/../../../kit/WindowLayout.swift" "$here"/*.swift -o "$1/magnets"
