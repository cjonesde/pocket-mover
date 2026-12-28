#!/bin/bash
set -euo pipefail

usage() {
  echo "Usage: ./install.sh [--folder PATH] [--no-desktop]"
}

folder=""
desktop=yes
while [ $# -gt 0 ]; do
  case "$1" in
    --folder) folder="${2:?--folder needs a path}"; shift 2 ;;
    --no-desktop) desktop=no; shift ;;
    -h|--help) usage; exit 0 ;;
    *) usage; exit 1 ;;
  esac
done

if [ -n "$folder" ] && [ ! -d "$folder" ]; then
  echo "This folder does not exist: $folder" >&2
  exit 1
fi

project="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$project"
bundle="$project/build/Pocket Mover.app"
installed="$HOME/Applications/Pocket Mover.app"
shortcut="$HOME/Desktop/Pocket Mover"

if pgrep -xq PocketMover; then
  echo "Quit Pocket Mover first." >&2
  exit 1
fi

swift build -c release --product PocketMover
binary="$(swift build -c release --show-bin-path)/PocketMover"

mkdir -p "$bundle/Contents/MacOS" "$bundle/Contents/Resources"
cp "$binary" "$bundle/Contents/MacOS/PocketMover"
cp Resources/Info.plist "$bundle/Contents/Info.plist"
cp Resources/PocketMover.icns "$bundle/Contents/Resources/PocketMover.icns"

identity="$(security find-identity -v -p codesigning | awk '/Developer ID Application|Apple Development/ {print $2; exit}')"
codesign --force --options runtime --sign "${identity:--}" "$bundle"
codesign --verify --strict "$bundle"

mkdir -p "$HOME/Applications"
ditto "$bundle" "$installed"

if [ -n "$folder" ]; then
  defaults write de.cjones.pocket-mover destination "$(cd "$folder" && pwd)"
fi

if [ "$desktop" = yes ]; then
  if [ -e "$shortcut" ] && [ ! -L "$shortcut" ]; then
    echo "Left your existing Desktop item alone: $shortcut" >&2
  else
    ln -sfn "$installed" "$shortcut"
  fi
fi

echo "Installed: $installed"
