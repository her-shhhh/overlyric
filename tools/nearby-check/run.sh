#!/bin/zsh
# Offline check of "Listen for Songs Nearby": plays a sound file into the real listener in place of the
# microphone, in real time (no microphone, no permission, nothing out loud), and checks that the song is
# heard, placed at the right second, given lyrics, dropped when it stops and found again. About 2 minutes.
#   ./tools/nearby-check/run.sh <sound file, 25 s or more of one song> [seconds into the song where the file starts] [title]
# Needs the network (the song lookup and lrclib).
#   ./tools/nearby-check/run.sh --microphone
# opens the real microphone for ten seconds and checks what arrives (nothing kept, nothing looked up). It
# needs the terminal to be allowed the microphone already, and doesn't ask.
set -euo pipefail
HERE=${0:A:h}
REPO=${HERE:h:h}
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
mkdir -p "$WORK/src"
# The whole app (minus its entry point) and Core, without the module import (compiled as one unit here).
for f in $REPO/Sources/Overlyric/*.swift $REPO/Sources/Overlyric/Styles/*.swift $REPO/Sources/OverlyricCore/*.swift; do
  [[ ${f:t} == main.swift ]] && continue
  sed '/^import OverlyricCore/d' "$f" > "$WORK/src/${f:t}"
done
swiftc -swift-version 5 -O -target "$(uname -m)-apple-macosx14.0" "$WORK"/src/*.swift "$HERE/main.swift" -o "$WORK/nearby-check"
"$WORK/nearby-check" "$@"
