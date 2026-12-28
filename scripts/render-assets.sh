#!/bin/bash
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."
work="$(mktemp -d)"
swift run RenderAssets "$work"

iconset="$work/PocketMover.iconset"
mkdir "$iconset"
for size in 16 32 128 256 512; do
  sips -z "$size" "$size" "$work/icon.png" --out "$iconset/icon_${size}x${size}.png" >/dev/null
  double=$((size * 2))
  sips -z "$double" "$double" "$work/icon.png" --out "$iconset/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$iconset" -o Resources/PocketMover.icns

mkdir -p docs
sips -z 256 256 "$work/icon.png" --out docs/icon.png >/dev/null
cp "$work/moving.png" "$work/uploading.png" docs/
echo "Rendered into Resources and docs. All screens: $work"
