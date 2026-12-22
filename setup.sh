#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
# A local bundle is a one-time import, not a push target.
if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    source_path=$(git remote get-url origin 2>/dev/null || true)
    case "$source_path" in
        /*/PurrType.gitbundle|PurrType.gitbundle) git remote remove origin ;;
    esac
fi
if [[ "$#" -gt 0 && "$1" == xcode ]]; then
    open -a Xcode Package.swift
else
    open -a "Visual Studio Code" . || open -a Xcode Package.swift
fi
exec /bin/bash run.sh
