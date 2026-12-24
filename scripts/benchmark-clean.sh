#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cp scripts/benchmark-clean.swift "$tmp/main.swift"
swiftc -O Sources/PurrTypeVoice/{Clean,FinalText,Vocabulary}.swift "$tmp/main.swift" -o "$tmp/benchmark"
"$tmp/benchmark"
