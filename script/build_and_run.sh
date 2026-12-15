#!/usr/bin/env bash
set -euo pipefail

mode="${1:-run}"
case "$mode" in
  run|--verify|--build-only|--debug|--logs|--telemetry) ;;
  *) echo "Usage: $0 [--build-only|--verify|--debug|--logs|--telemetry]" >&2; exit 2 ;;
esac

cd "$(dirname "${BASH_SOURCE[0]}")/.."
root="$PWD"
dist="$root/dist"
bundle="$dist/Clearstep.app"
stage="$(mktemp -d "$root/.build-stage.XXXXXX")"
trap 'rm -rf "$stage"' EXIT

export CLANG_MODULE_CACHE_PATH="${CLANG_MODULE_CACHE_PATH:-$root/.build/ModuleCache}"
swift_options=(--manifest-cache local)
if [[ -n "${CLEARSTEP_SWIFT_BUILD_SYSTEM:-}" ]]; then
  swift_options+=(--build-system "$CLEARSTEP_SWIFT_BUILD_SYSTEM")
fi
if [[ "${CLEARSTEP_DISABLE_SWIFTPM_SANDBOX:-0}" == 1 ]]; then
  swift_options+=(--disable-sandbox)
fi
bin_path="$(swift build "${swift_options[@]}" -c release --show-bin-path)"
swift build "${swift_options[@]}" -c release --product Clearstep
staged_bundle="$stage/Clearstep.app"
mkdir -p "$staged_bundle/Contents/MacOS" "$dist"
cp "$bin_path/Clearstep" "$staged_bundle/Contents/MacOS/Clearstep"
mkdir -p "$staged_bundle/Contents/Resources"
"$root/script/build_icon.sh" "$root/Assets/Clearstep.png" "$staged_bundle/Contents/Resources/Clearstep.icns"
cp "$root/script/Info.plist" "$staged_bundle/Contents/Info.plist"
codesign --force --sign "${CLEARSTEP_SIGN_IDENTITY:--}" --timestamp=none "$staged_bundle"
codesign --verify --strict "$staged_bundle"

# Stop only an instance launched from this checkout.
if [[ "$mode" != --build-only ]]; then
  while read -r pid path; do
    if [[ "$path" == "$bundle/Contents/MacOS/Clearstep" ]]; then
      kill "$pid" 2>/dev/null || true
    fi
  done < <(ps -axo pid=,command=)
fi

if [[ -d "$bundle" ]]; then
  mv "$bundle" "$stage/previous.app"
fi
if ! mv "$staged_bundle" "$bundle"; then
  if [[ -d "$stage/previous.app" ]]; then mv "$stage/previous.app" "$bundle"; fi
  exit 1
fi

if [[ "$mode" == --build-only ]]; then
  echo "$bundle"
  exit 0
fi
if [[ "$mode" == --debug ]]; then
  exec lldb -- "$bundle/Contents/MacOS/Clearstep"
fi
/usr/bin/open -n "$bundle"
case "$mode" in
  --verify)
    for _ in {1..30}; do
      if ps -axo command= | /usr/bin/grep -Fx "$bundle/Contents/MacOS/Clearstep" >/dev/null; then
        echo "Running $bundle"
        exit 0
      fi
      sleep 0.2
    done
    echo "Clearstep did not remain running." >&2
    exit 1
    ;;
  --logs|--telemetry)
    exec /usr/bin/log stream --info --style compact --predicate 'process == "Clearstep"'
    ;;
esac
