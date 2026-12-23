#!/bin/sh
# Installs or updates flutter-toolkit for the current user on macOS and Linux.
# Usage: install.sh [git-ref]
# Set TOOLKIT_SOURCE to a local copy of the repository to install that instead.
set -eu

ref=${1:-main}
source=${TOOLKIT_SOURCE:-https://github.com/PushparajManickam/flutter_devops_toolkit.git}

for tool in git dart; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    echo "$tool is not on PATH. Install it first: see docs/installation.md." >&2
    exit 1
  fi
done

if [ -d "$source" ]; then
  dart pub global activate --source path "$source"
else
  dart pub global activate --source git "$source" --git-ref "$ref"
fi

bin=${PUB_CACHE:-$HOME/.pub-cache}/bin
"$bin/flutter-toolkit" --version

case ":$PATH:" in
  *":$bin:"*) ;;
  *)
    echo
    echo "Add the command to your PATH, for example in ~/.zshrc or ~/.bashrc:"
    echo "  export PATH=\"\$PATH:$bin\""
    ;;
esac
