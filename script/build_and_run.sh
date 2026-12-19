#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mode="${1:-run}"
app="Security Workspace"
bundle="$PWD/.build/mac/Build/Products/Release/$app.app"
installed="/Applications/$app.app"
register="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
previous=""
product="$bundle"
./script/build
./script/verify "$bundle"
if pgrep -x "$app" >/dev/null; then
  echo "Quit Security Workspace before continuing." >&2; exit 1
fi
if [[ "$mode" == --install ]]; then
  if [ -e "$installed" ]; then
    ./script/verify "$installed"
    previous="$(mktemp -d "$PWD/.build/rollback.XXXXXX")/$app.app"
    "$register" -u "$installed" || true
    mv "$installed" "$previous"
  fi
  restore_previous() {
    if [[ -d "$previous" ]] && ! pgrep -x "$app" >/dev/null; then
      if [[ -e "$installed" ]]; then mv "$installed" "$previous.failed"; fi
      mv "$previous" "$installed"
      "$register" -f "$installed" || true
    fi
  }
  trap restore_previous ERR
  ditto "$bundle" "$installed"
  ./script/verify "$installed"
  bundle="$installed"
fi
case "$mode" in
  --debug) exec lldb -- "$bundle/Contents/MacOS/$app" ;;
  --logs|--telemetry) open -n "$bundle"; exec /usr/bin/log stream --info --predicate 'process == "Security Workspace"' ;;
  run|--verify|--install) open -n "$bundle"; sleep 3; pgrep -x "$app" >/dev/null ;;
  *) echo 'Usage: build_and_run.sh [--install|--verify|--debug|--logs|--telemetry]'; exit 2 ;;
esac
if [[ "$mode" == --install ]]; then
  ps -ax -o comm= | grep -Fx "$installed/Contents/MacOS/$app" >/dev/null
  trap - ERR
  "$register" -f "$installed"
  for obsolete in "$previous" "$product"; do
    [[ -d "$obsolete" && "$obsolete" == "$PWD/.build/"* && "$obsolete" == *"/$app.app" ]] || continue
    if ps -ax -o comm= | grep -Fx "$obsolete/Contents/MacOS/$app" >/dev/null; then continue; fi
    ./script/verify "$obsolete"
    "$register" -u "$obsolete" || true
    rm -rf -- "$obsolete"
  done
fi
