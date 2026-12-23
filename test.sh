#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
src=Sources/PurrTypeVoice
if [[ "$(uname -s)" == Darwin ]]; then
    cat "$src"/{Clean,FinalText,SlopScore,PromptStructure,SmartV2,SmartV3,SmartV4,Packets,DictationStream,SessionFlow,Capture,Motion,Vocabulary,PastePolicy,Engine}.swift test.swift Tests/*.swift | xcrun swift -D PURRTYPE_FORMATTER_EVAL -swift-version 5 -
else
    echo "Portable Swift tests only. Core Audio requires macOS."
    { cat "$src"/{Clean,FinalText,SlopScore,PromptStructure,SmartV2,SmartV3,SmartV4,Packets,DictationStream,SessionFlow,Motion,Vocabulary,PastePolicy,Engine}.swift
      sed '/^\/\/ Exercise the actual Core Audio/,/^print("16, 44.1/d' test.swift
      cat Tests/*.swift
    } | swift -D PURRTYPE_FORMATTER_EVAL -swift-version 5 -
fi
# Exercise the shipping formatter without historical eval code or mode routing.
cat "$src"/{Clean,FinalText,PromptStructure,Vocabulary}.swift Tests/ProseCleanup.swift | swift -swift-version 5 -
