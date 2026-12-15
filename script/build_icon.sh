#!/usr/bin/env bash
set -euo pipefail
source_png="$1"
destination="$2"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
icons="$work/Clearstep.iconset"
mkdir -p "$icons"
for points in 16 32 128 256 512; do
  for scale in 1 2; do
    suffix=""
    if [[ "$scale" == 2 ]]; then suffix="@2x"; fi
    pixels=$((points * scale))
    /usr/bin/sips -z "$pixels" "$pixels" "$source_png" --out "$icons/icon_${points}x${points}${suffix}.png" >/dev/null
  done
done
/usr/bin/iconutil -c icns -o "$destination" "$icons"
