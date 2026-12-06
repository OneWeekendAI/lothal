#!/usr/bin/env bash
# Boot an exported Lothal headless and fail if any script did not compile.
#
#   release/boot_gate.sh build/Lothal.app            # macOS bundle
#   release/boot_gate.sh path/to/Lothal.x86_64       # any other exported executable
#
# WHY: v0.6.0 shipped an app that could not compile src/ui/design_app.gd. mission_runner.gd used
# SimRealityHarness, which lives in tests/, and export_presets.cfg excludes tests/*. The editor sees
# the whole project, so every test passed; only the EXPORT was broken, and only booting the export
# shows it ("Identifier SimRealityHarness not declared", then SCRIPT ERROR / Compile Error lines).
# tests/test_export_leaks.gd catches the cause statically; this catches the symptom on the artifact.
#
# The boot runs under a scratch HOME (inside $HOME, never /var/folders), so it cannot read or write
# the real Lothal user data. It is bounded by its own watchdog (no `timeout` on stock macOS), which
# only ever signals the one process it started.
set -uo pipefail

TARGET="${1:-}"
[ -n "$TARGET" ] || { echo "usage: release/boot_gate.sh <Lothal.app | executable>" >&2; exit 2; }
if [ -d "$TARGET" ]; then
  BIN="$TARGET/Contents/MacOS/Lothal"
else
  BIN="$TARGET"
fi
[ -x "$BIN" ] || { echo "error: boot gate: no executable at $BIN" >&2; exit 1; }

FRAMES="${LOTHAL_BOOT_FRAMES:-300}"
LIMIT_S="${LOTHAL_BOOT_LIMIT_S:-180}"
SCRATCH="$(mktemp -d "$HOME/.lothal-boot-gate.XXXXXX")"
LOG="$SCRATCH/boot.log"
trap 'rm -rf "$SCRATCH"' EXIT

HOME="$SCRATCH" XDG_DATA_HOME="$SCRATCH/xdg" "$BIN" --headless --quit-after "$FRAMES" >"$LOG" 2>&1 &
child=$!
waited=0
timed_out=0
while kill -0 "$child" 2>/dev/null; do
  if [ "$waited" -ge "$LIMIT_S" ]; then
    kill -TERM "$child" 2>/dev/null || true
    sleep 3
    kill -KILL "$child" 2>/dev/null || true
    timed_out=1
    break
  fi
  sleep 1
  waited=$((waited + 1))
done
wait "$child" 2>/dev/null
code=$?

BAD="$(grep -E 'SCRIPT ERROR|Parse Error|Compile Error' "$LOG" || true)"
COUNT=0
[ -z "$BAD" ] || COUNT=$(printf '%s\n' "$BAD" | wc -l | tr -d ' ')

if [ "$timed_out" = 1 ]; then
  echo "error: boot gate: $BIN did not exit within ${LIMIT_S}s of --quit-after $FRAMES" >&2
  tail -n 20 "$LOG" >&2
  exit 1
fi
if [ "$COUNT" -ne 0 ]; then
  echo "error: boot gate: the exported app printed $COUNT script error line(s) on a headless boot." >&2
  echo "       It would not run on a user's machine. First lines:" >&2
  printf '%s\n' "$BAD" | head -n 12 | sed 's/^/  /' >&2
  grep -m 5 'not declared\|Could not find' "$LOG" | sed 's/^/  /' >&2 || true
  exit 1
fi
if [ "$code" -ne 0 ]; then
  echo "error: boot gate: $BIN exited $code on a headless boot (--quit-after $FRAMES)." >&2
  tail -n 20 "$LOG" >&2
  exit 1
fi
echo "  boot gate: $BIN booted headless for $FRAMES frames, 0 script errors"
