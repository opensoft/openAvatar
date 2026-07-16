// Intake `expected.view_state` CONFORMANCE runner (Tier B; change
// enable-avatar-patient-intake-demo, task 3.1/3.6).
//
// A NEW ADDITIVE gate (design D3): gate (iii) replay_determinism asserts only
// that two folds of a seed are byte-identical, NEVER that a fold matches the
// seed's declared `expected.view_state`. That is why the five `intake-*`
// fixtures pass CI today while projecting the wrong terminal state (the
// happy-path ends `blocked`, the slot/outcome/command-results axes are absent).
//
// This runner folds EACH of the five `intake-*` deterministic seeds through the
// SAME M0 replay path the app + gate (iii) use — the REAL fixture loader (T024)
// -> `m0FramesFromSeed` (T038) -> the REAL `FixtureScenarioTransport` on a
// `VirtualClock` (T027) -> `foldTransport` (T038) -> the normalized view-state —
// and asserts the folded view-state MATCHES the seed's declared
// `expected.view_state` on every declared axis:
//   outcome_slot, asked_slots, filled_slots, command_results,
//   pending_confirmation, governed_commands_enabled (= !governedActionsPaused),
//   session_outcome, media_state, control_state, workflow_projection,
//   state_revision, presentation_mode.
// Only the axes a seed actually DECLARES in `expected.view_state` are compared
// (an undeclared axis is not asserted). The runner exits non-zero if any seed
// diverges on any declared axis, or if fewer than the five intake seeds are
// found — it is fail-closed like gate (iii).
//
// OFFLINE + deterministic: reads YAML from the vendored assets, folds in-process,
// opens no network resource, and reads no wall clock (the virtual clock is
// injected via the transport). Wired into `melos run ci` as a NEW step that does
// NOT modify gate (iii) or the other eight gates.
//
// Usage:
//   dart run packages/avc_session/tool/intake_view_state_conformance.dart
//   dart run packages/avc_session/tool/intake_view_state_conformance.dart <seedsDir>

import 'dart:convert';
import 'dart:io';

import 'package:yaml/yaml.dart';

import 'package:avc_contracts/fixtures/fixtures.dart';
import 'package:avc_adapters_fixture/avc_adapters_fixture.dart';
import 'package:avc_session/avc_session.dart';

/// Vendored location of the deterministic seeds, relative to the avc_contracts
/// package root.
const String _deterministicRelPath =
    'assets/contract-v1.8/examples/avatar-first-ui/fixtures/deterministic';

/// The five curated intake seeds, in fixed demo order.
const List<String> _intakeSeedFiles = <String>[
  'intake-happy-path.yaml',
  'intake-ask-only-the-gap.yaml',
  'intake-idempotency-conflict.yaml',
  'intake-supersede-correction.yaml',
  'intake-decline-withdraw.yaml',
];

/// Resolve the vendored deterministic-seeds directory across both invocation
/// working directories: `dart run` from the app root (CWD = apps/avatar-client-lab)
/// and `melos exec` / `dart test` in-package (CWD = packages/avc_session).
Directory _resolveDeterministicDir() {
  const List<String> candidates = <String>[
    'packages/avc_contracts/$_deterministicRelPath',
    '../avc_contracts/$_deterministicRelPath',
    _deterministicRelPath,
  ];
  for (final String candidate in candidates) {
    if (Directory(candidate).existsSync()) {
      return Directory(candidate);
    }
  }
  return Directory(candidates.first);
}

/// One deterministic replay of [seed] through the M0 replay path → the folded
/// normalized view-state.
Future<NormalizedViewState> _foldSeed(SeedPayload seed) async {
  final List<InboundFrame> frames = m0FramesFromSeed(seed);
  final FixtureScenarioTransport transport = FixtureScenarioTransport(
    frames: frames,
    clock: VirtualClock(start: DateTime.utc(2026)),
  );
  final SessionState state = await foldTransport(transport);
  return state.viewState;
}

/// The folded value for a declared `expected.view_state` [axis], or the sentinel
/// [_absent] when the axis maps to no view-state field.
Object? _foldedAxis(NormalizedViewState vs, String axis) {
  switch (axis) {
    case 'presentation_mode':
      return vs.presentationMode.name;
    case 'media_state':
      return vs.mediaState;
    case 'control_state':
      return vs.controlState.name;
    case 'workflow_projection':
      return vs.workflowProjection;
    case 'state_revision':
      return vs.stateRevision;
    case 'session_outcome':
      return vs.sessionOutcome;
    case 'governed_commands_enabled':
      return !vs.governedActionsPaused;
    case 'outcome_slot':
      return vs.outcomeSlot;
    case 'asked_slots':
      return vs.askedSlots;
    case 'filled_slots':
      return vs.filledSlots;
    case 'command_results':
      return vs.commandResults;
    case 'pending_confirmation':
      return vs.pendingConfirmation;
    default:
      return _absent;
  }
}

/// Sentinel for an axis this runner does not map (never a legal folded value).
const Object _absent = Object();

/// Recursively lower a value (YamlMap/YamlList included) into a plain
/// JSON-encodable structure with maps keyed by their string keys, so two shapes
/// compare by canonical bytes regardless of insertion order or Yaml wrappers.
Object? _plain(Object? value) {
  if (value is Map) {
    return <String, Object?>{
      for (final MapEntry<Object?, Object?> e in value.entries)
        e.key.toString(): _plain(e.value),
    };
  }
  if (value is List) {
    return <Object?>[for (final Object? e in value) _plain(e)];
  }
  return value;
}

/// A canonical, order-independent serialization of [value] for equality.
String _canonical(Object? value) => jsonEncode(_sort(_plain(value)));

Object? _sort(Object? value) {
  if (value is Map) {
    final List<String> keys =
        value.keys.map((Object? k) => k.toString()).toList()..sort();
    return <String, Object?>{for (final String k in keys) k: _sort(value[k])};
  }
  if (value is List) {
    return <Object?>[for (final Object? e in value) _sort(e)];
  }
  return value;
}

Future<void> main(List<String> args) async {
  final Directory dir =
      args.isNotEmpty ? Directory(args.first) : _resolveDeterministicDir();

  if (!dir.existsSync()) {
    stderr.writeln(
      'intake conformance: FAILED to run — deterministic seeds directory not '
      'found at "${dir.path}".',
    );
    exitCode = 2;
    return;
  }

  final List<String> failures = <String>[];
  var checked = 0;

  for (final String name in _intakeSeedFiles) {
    final File file = File('${dir.path}/$name');
    if (!file.existsSync()) {
      stderr.writeln('intake conformance: FAILED to run — missing seed "$name".');
      exitCode = 2;
      return;
    }

    final Object? doc = loadYaml(file.readAsStringSync());
    final FixtureRecord record = const FixtureLoader().loadUiExampleFixture(doc);
    final FixturePayload payload = record.payload;
    if (payload is! SeedPayload) {
      stderr.writeln('intake conformance: FAILED to run — "$name" is not a '
          'deterministic seed.');
      exitCode = 2;
      return;
    }
    final Map<String, Object?>? expected =
        (record.expectation as ExpectedViewState).viewState;
    if (expected == null) {
      stderr.writeln('intake conformance: FAILED to run — "$name" declares no '
          'expected.view_state.');
      exitCode = 2;
      return;
    }

    final NormalizedViewState vs = await _foldSeed(payload);
    final List<String> diffs = <String>[];
    for (final MapEntry<String, Object?> e in expected.entries) {
      final Object? want = e.value;
      final Object? got = _foldedAxis(vs, e.key);
      if (identical(got, _absent)) {
        diffs.add('  ${e.key}: UNMAPPED axis (no view-state field)');
        continue;
      }
      if (_canonical(got) != _canonical(want)) {
        diffs.add('  ${e.key}: want ${_canonical(want)} got ${_canonical(got)}');
      }
    }

    checked++;
    if (diffs.isEmpty) {
      stdout.writeln('  [OK ] $name (${record.id}) — view-state conforms');
    } else {
      stdout.writeln('  [BAD] $name (${record.id}) — ${diffs.length} axis diverge:');
      for (final String d in diffs) {
        stdout.writeln(d);
      }
      failures.add(name);
    }
  }

  if (checked != _intakeSeedFiles.length) {
    stderr.writeln('intake conformance: FAILED — checked $checked of '
        '${_intakeSeedFiles.length} intake seeds.');
    exitCode = 2;
    return;
  }

  if (failures.isEmpty) {
    stdout.writeln(
      'intake view-state conformance: OK — all ${_intakeSeedFiles.length} intake '
      'seeds fold to their declared expected.view_state.',
    );
    return;
  }

  stderr.writeln(
    'intake view-state conformance: FAILED — ${failures.length} seed(s) diverge '
    'from expected.view_state: ${failures.join(', ')}.',
  );
  exitCode = 1;
}
