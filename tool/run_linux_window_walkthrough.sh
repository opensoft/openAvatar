#!/usr/bin/env bash
# The REAL-WINDOW patient-intake walkthrough (capability
# demo-walkthrough-evidence; change harden-patient-intake-demo-release § 5.2).
#
# Drives the XF_LAB harness as an ACTUAL desktop application on the Linux
# platform device — the checked-in GTK runner (packages/app/linux/) builds and
# launches lib/main_lab.dart, and the integration suite walks THAT window. A
# widget-only run cannot satisfy this step: the limitation being closed is the
# absence of a platform window and runner.
#
# Order is deliberate and fail-closed:
#   1. verify the pinned toolchain (four independent surfaces) before anything
#      is built;
#   2. start from an EMPTY checkpoint directory, so a stale PNG can never be
#      mistaken for this run's evidence;
#   3. drive the window under a virtual display;
#   4. fail on an EMPTY checkpoint set rather than passing silently, and print
#      each retained checkpoint's SHA-256 so the dated record is transcribed
#      from real output.
#
# The checkpoints land in BUILD OUTPUT (gitignored). CI uploads that directory as
# the run's artifact; the copies that accompany a dated `Status: record` report
# are committed beside that report.
#
# Offline: no step here makes a network call (provisioning already happened).
# Run from anywhere:  ./tool/run_linux_window_walkthrough.sh
set -euo pipefail

workspace_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
app_root="$workspace_root/packages/app"
walkthrough_test="integration_test/patient_intake_demo_walkthrough_test.dart"

# The virtual-display geometry, named ONCE so the evidence record can state it
# exactly. It is deliberately larger than the 1440x900 kiosk viewport the
# walkthrough asserts, so the kiosk surface is presented at its exact declared
# size rather than being constrained by the window.
screen_geometry="${AVATAR_WALKTHROUGH_SCREEN:-1600x1000x24}"

# Where the named checkpoints are retained. Exported so the suite writes here,
# and defaulted to the SAME path the suite falls back to when the environment
# does not propagate.
export AVATAR_WALKTHROUGH_CHECKPOINT_DIR="$app_root/build/window-walkthrough"

cd "$workspace_root"

# 1. Fail closed on ANY toolchain drift before building (.fvmrc, the lock, the
#    installed framework + its bundled Dart, the executing Dart).
dart run packages/avc_contracts/tool/verify_toolchain.dart

flutter config --enable-linux-desktop

# 2. An empty starting point — this run's checkpoints, and only this run's.
rm -rf -- "$AVATAR_WALKTHROUGH_CHECKPOINT_DIR"
mkdir -p "$AVATAR_WALKTHROUGH_CHECKPOINT_DIR"

cd "$app_root"

# 3. The walkthrough itself: the Linux DEVICE (not the in-process widget
#    binding), the exact XF_LAB opt-in, under a virtual display.
xvfb-run -a -s "-screen 0 $screen_geometry" \
  flutter test \
  --device-id linux \
  --no-pub \
  --dart-define=XF_LAB=true \
  "$walkthrough_test"

# 4. A walkthrough that captured nothing is a FAILED walkthrough.
checkpoints="$(find "$AVATAR_WALKTHROUGH_CHECKPOINT_DIR" -maxdepth 1 -type f -name '*.png' | sort)"
if [ -z "$checkpoints" ]; then
  printf '%s\n' 'run_linux_window_walkthrough: no checkpoint was retained' >&2
  exit 1
fi

printf '%s\n' \
  "run_linux_window_walkthrough: OK" \
  "  display:     Xvfb -screen 0 $screen_geometry" \
  "  checkpoints: $AVATAR_WALKTHROUGH_CHECKPOINT_DIR"
printf '%s\n' "$checkpoints" | while IFS= read -r checkpoint; do
  printf '  %s\n' "$(sha256sum "$checkpoint")"
done
