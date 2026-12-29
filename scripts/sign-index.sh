#!/bin/bash
set -euo pipefail

find repo -mindepth 3 -maxdepth 3 -type f -regextype posix-extended \
  -regex '.*/(icon|featureGraphic|promoGraphic|tvBanner)_[^/]{43}=\.(png|jpg|jpeg)' -delete

"${FDROID:-fdroid}" update

missing=$(jq -r '.. | objects | .name? | strings | select(startswith("/"))' repo/index-v2.json | sort -u | while read -r file; do
  [ -f "repo$file" ] || echo "$file"
done)
[ -z "$missing" ] || { echo "Files missing from the repository:" "$missing" >&2; exit 1; }
