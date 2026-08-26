#!/usr/bin/env bash
# Reproducible Linux release builds for BOTH entrypoints (capability
# demo-release-packaging; change harden-patient-intake-demo-release § 3.3).
#
# ONE checked-in runner (packages/app/linux/), ONE Dart codebase, TWO retained
# bundles:
#
#   production — `--target lib/main.dart`, WITHOUT the XF_LAB define. Naked by
#                default: no profile bundle, no fixtures, no harness.
#   lab        — `--target lib/main_lab.dart --dart-define=XF_LAB=true`, plus the
#                vendored deterministic seeds and the lab-only demo profile
#                bundle copied BESIDE the binary (main_lab.dart resolves both
#                from `Platform.resolvedExecutable`'s directory first).
#
# Order is deliberate and fail-closed: the toolchain is verified before anything
# is built, then the static release-surface gate runs, and only then does a
# single byte get compiled. A packaged build is EVIDENCE for the production
# compile-out boundary — never the authority; `gate-production-boundary` remains
# the authority.
#
# Offline: no network call is made by any step here (provisioning already
# happened). Run from anywhere:  ./tool/build_linux_releases.sh
set -euo pipefail

workspace_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
app_root="$workspace_root/packages/app"
artifact_root="$app_root/build/release-bundles"
bundle_root="$app_root/build/linux/x64/release/bundle"
fixture_root="$workspace_root/packages/avc_contracts/assets/contract-v1.8/examples/avatar-first-ui/fixtures/deterministic"
demo_profile_root="$app_root/demo/profile"

cd "$workspace_root"

# 1. Fail closed on ANY toolchain drift before building (four surfaces: .fvmrc,
#    the lock, the installed framework + its bundled Dart, the executing Dart).
dart run packages/avc_contracts/tool/verify_toolchain.dart

# 2. Fail closed on ANY release-surface drift: runner file set, locked
#    application id, both targets, the exact XF_LAB opt-in, the bundled fixture
#    and demo-bundle wiring, and the production harness compile-out assertion.
dart run packages/avc_contracts/tool/demo_release_surface_gate.dart

flutter config --enable-linux-desktop

cd "$app_root"

# 3. Build from a CLEAN state, unconditionally: incremental
#    `.dart_tool/flutter_build` state can leave `build/native_assets/linux`
#    missing and fail the CMake install, and a release build must never depend on
#    incremental state anyway.
flutter clean

# 4. PRODUCTION target — the harness is compiled OUT (no XF_LAB define).
flutter build linux --release --no-pub --target lib/main.dart
rm -rf -- "$artifact_root/production"
mkdir -p "$artifact_root/production"
cp -a "$bundle_root/." "$artifact_root/production/"

# 5. LAB target — the fixture-replay harness compiled IN by the exact opt-in.
flutter build linux --release --no-pub --target lib/main_lab.dart \
  --dart-define=XF_LAB=true
rm -rf -- "$artifact_root/lab"
mkdir -p "$artifact_root/lab"
cp -a "$bundle_root/." "$artifact_root/lab/"

# 6. The lab bundle's disk-backed inputs, beside the binary: the vendored
#    deterministic seeds and the LAB-ONLY demo profile bundle. Neither is copied
#    into the production bundle — production stays naked.
mkdir -p "$artifact_root/lab/fixtures/deterministic"
cp -a "$fixture_root/." "$artifact_root/lab/fixtures/deterministic/"
mkdir -p "$artifact_root/lab/demo/profile"
cp -a "$demo_profile_root/." "$artifact_root/lab/demo/profile/"

# 7. A demo with nothing to replay, or with no identity to present, is a failed
#    build — never a silently empty one.
if ! find "$artifact_root/lab/fixtures/deterministic" -maxdepth 1 -type f -name '*.yaml' -print -quit | grep -q .; then
  printf '%s\n' 'build_linux_releases: lab fixture bundle is empty' >&2
  exit 1
fi
if [ ! -s "$artifact_root/lab/demo/profile/profile.yaml" ]; then
  printf '%s\n' 'build_linux_releases: lab demo profile bundle is missing' >&2
  exit 1
fi

printf '%s\n' \
  "build_linux_releases: OK" \
  "  production: $artifact_root/production" \
  "  lab:        $artifact_root/lab"
