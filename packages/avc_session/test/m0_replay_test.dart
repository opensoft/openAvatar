// M0 replay-determinism test (T031 — US1 / M0; gate iii / SC-001).
//
// The load-bearing determinism property of the whole feature: folding the
// vendored deterministic seed `offline-acceptance.yaml` TWICE through the pure
// session-core reducer yields a BYTE-IDENTICAL normalized view-state
// (contracts/ci-gates.md gate iii; contracts/session-core.md § Determinism
// obligation). And the M0 baseline: the seed stops at `capture_authorized` and
// emits NO speaking event, so the derived avatar state is `listening`.
//
// The pipeline is driven through the REAL Foundational surfaces, never ad-hoc
// YAML traversal:
//   * the REAL fixture loader (T024, avc_contracts) parses + NORMALIZES the seed
//     into a `SeedPayload` (locked decision 6 — inputs+canonical, not rewritten);
//   * the intended M0 replay entrypoint `m0FramesFromSeed` (T038) maps the
//     normalized `canonical` block into the ordered `InboundFrame` scenario
//     (data-model §3): each `canonical.events[i]` → an `Avc04EventFrame` with a
//     monotonic 1-based `sequence` and `eventClass` from `authority`;
//     `canonical.snapshot` → an `Avc12SnapshotFrame`;
//   * the REAL `FixtureScenarioTransport` (T027, avc_adapters_fixture) replays the
//     ordered frames on a `VirtualClock`;
//   * the intended `foldTransport` (T038) folds them through `reduce`.
//
// TDD posture (LAW): authored RED-first. The intended `m0_replay.dart` (T038),
// `session_state.dart` (T034), `reduce.dart` (T036), and `derive_avatar_state.dart`
// (T037) do not exist yet → these imports fail to resolve TODAY. T036 + T037 +
// T038 (with T034) make this suite green.
//
// Purity note: the pure package permits file reads (dart:io) + YAML parse in the
// TEST caller (matching fixture_loader_test.dart); the reducer + loader stay pure
// normalizers over already-parsed documents. No clock/entropy/network is touched.

import 'dart:io';

import 'package:test/test.dart';
import 'package:yaml/yaml.dart';

import 'package:avc_contracts/fixtures/fixtures.dart';
import 'package:avc_adapters_fixture/avc_adapters_fixture.dart';
// The full US1 session-core surface — `SessionState`/`NormalizedViewState`,
// `deriveAvatarState`, and the M0 replay entrypoint (`m0FramesFromSeed`/
// `foldTransport`, T038) — is re-exported by the package barrel.
import 'package:avc_session/avc_session.dart';

/// The vendored seed lives under the sibling `avc_contracts` package (the sole
/// vendoring owner). Resolve it across `dart test` CWDs (in-package =
/// packages/avc_session; app root = apps/avatar-client-lab).
const String _seedRelPath =
    'assets/contract-v1.8/examples/avatar-first-ui/fixtures/deterministic/'
    'offline-acceptance.yaml';

String _resolveSeed() {
  final List<String> candidates = <String>[
    '../avc_contracts/$_seedRelPath',
    'packages/avc_contracts/$_seedRelPath',
    _seedRelPath,
  ];
  for (final String candidate in candidates) {
    if (FileSystemEntity.typeSync(candidate) != FileSystemEntityType.notFound) {
      return candidate;
    }
  }
  return candidates.first;
}

/// Load + NORMALIZE the seed through the REAL loader → its `FixtureRecord`.
FixtureRecord _loadSeedRecord() {
  final String path = _resolveSeed();
  final File file = File(path);
  if (!file.existsSync()) {
    fail('Vendored offline-acceptance seed not found at "$path" — it is '
        'vendored under avc_contracts/assets/ by sync_contracts.dart (T011).');
  }
  final Object? doc = loadYaml(file.readAsStringSync());
  return const FixtureLoader().loadUiExampleFixture(doc);
}

/// One deterministic replay: seed → frames (T038) → REAL transport (T027) →
/// fold (T038) → normalized view-state.
Future<NormalizedViewState> _replayOnce(SeedPayload seed) async {
  final List<InboundFrame> frames = m0FramesFromSeed(seed);
  final FixtureScenarioTransport transport = FixtureScenarioTransport(
    frames: frames,
    clock: VirtualClock(start: DateTime.utc(2026)),
  );
  final SessionState state = await foldTransport(transport);
  return state.viewState;
}

void main() {
  test('M0 replay determinism — folding offline-acceptance.yaml TWICE yields a '
      'byte-identical normalized view-state (gate iii / SC-001)', () async {
    final SeedPayload seed = _loadSeedRecord().payload as SeedPayload;
    final NormalizedViewState a = await _replayOnce(seed);
    final NormalizedViewState b = await _replayOnce(seed);
    expect(a.toCanonical(), equals(b.toCanonical()),
        reason: 'the reducer is pure/synchronous — two folds are byte-identical');
  });

  test('M0 listening baseline — the seed stops at capture_authorized, emits no '
      'speaking event; the avatar baseline is listening', () async {
    final SeedPayload seed = _loadSeedRecord().payload as SeedPayload;
    final NormalizedViewState v = await _replayOnce(seed);

    expect(v.mediaState, 'capture_authorized',
        reason: 'the M0 seed stops at capture_authorized (no speaking event)');
    expect(v.controlState, ControlState.healthy);
    expect(deriveAvatarState(v), AvatarPresentationState.listening,
        reason: 'no speaking event → the listening baseline');
    expect(deriveAvatarState(v), isNot(AvatarPresentationState.speaking));
  });

  test('the replayed view-state matches the seed\'s own declared expected '
      'projection (the seed is self-describing)', () async {
    final FixtureRecord record = _loadSeedRecord();
    final Map<String, Object?> expected =
        (record.expectation as ExpectedViewState).viewState!;
    final NormalizedViewState v = await _replayOnce(record.payload as SeedPayload);

    expect(v.mediaState, expected['media_state']);
    expect(v.controlState.name, expected['control_state']);
    expect(v.workflowProjection, expected['workflow_projection']);
    expect(v.presentationMode.name, expected['presentation_mode']);
  });
}
