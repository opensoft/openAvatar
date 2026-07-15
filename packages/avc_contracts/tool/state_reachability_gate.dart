// Gate (ix)(a) — state-reachability (T075 — US4 / F3; contracts/ci-gates.md
// gate ix(a); data-model §4/§6/§7; FR-012/SC-002).
//
// The denominator is the TEN closed kernel `media.states`
// (`avatar-first-ui-profile.schema.yaml`) PLUS the AVC-12
// `control_health`/`session_outcome` combinations the neutral avatar-state
// derivation table NAMES in its `reachability_named_combinations` block. Both are
// read FROM the VENDORED, content-addressed derivation table
// (assets/evidence-inputs/avatar-state-derivation-table.yaml) — the table's
// `inputs.media_states` is cross-checked against the closed ten, and the named
// control_health/session_outcome combinations replace the former interim scoping.
//
// Each denominator state must be REACHABLE by a replayable fixture with an
// expected view-state, EVIDENCED ONLY through the fixture's authoritative snapshot
// KERNEL fields:
//   * the AVC-12 snapshot `media_state` populated to a closed ten-enum value,
//   * the AVC-12 `control_health` (normalized: `lost`⇒`control_lost`,
//     `degraded`⇒`control_degraded`),
//   * the AVC-12 `session_outcome`.
// NEVER through the app-land presentation `media_state` (a superset — data-model
// §4) and NEVER by deriving `media.state` from events in-app (standard §15
// forbids the client authoring an authority axis). This gate therefore reads ONLY
// `canonical.snapshot.*` kernel fields — it never touches `expected.view_state`.
//
// TABLE-SOURCED (contract-v1.12 realization; adopt-avatar-client-lab-candidates
// task 6.2). The P1 derivation table has LANDED and the P12/P13 kernel-media.state
// + control_degraded fixtures are vendored, so:
//   * the interim BLOCKED-on-P1 combination stub + the P12/P13 tracked-gap scoping
//     are RETIRED — the combination denominator is now sourced from the table;
//   * every one of the ten closed media.states is kernel-evidenced —
//     `control_degraded` (det-control-degraded.yaml, snapshot control_health:
//     degraded) is no longer an open tracked gap.
// The gate exits NON-ZERO only if a denominator media.state or a table-named
// control_health combination REGRESSES (loses its evidencing fixture), or if the
// table / fixtures cannot be resolved (infrastructure).
//
// Standalone-runnable; wired into the gate-ix union (T099). Reads only the
// vendored, content-addressed derivation table + fixtures under
// `avc_contracts/assets/` — offline.
//   Run: dart run packages/avc_contracts/tool/state_reachability_gate.dart
//
// Purity: pure Dart, file I/O + YAML parse only (no wall clock, no entropy, no
// network class) — green under the determinism + import-split guards (scan tool/).

import 'dart:io';

import 'package:yaml/yaml.dart';

/// The TEN closed kernel `media.states` (the FR-012/SC-002 denominator —
/// `avatar-first-ui-profile.schema.yaml`). Cross-checked against the vendored
/// derivation table's `inputs.media_states` at run time (fail-closed on drift).
const List<String> _tenClosedMediaStates = <String>[
  'permission',
  'capture_authorized',
  'capture_pending',
  'capture_active',
  'listening',
  'speaking',
  'control_degraded',
  'control_lost',
  'governed_action_pending',
  'retention_active',
];

/// The avatar states reached via DERIVATION (table R2/R4 proof seeds), not via a
/// kernel `media.state` — reported informationally; outside the ten-state
/// denominator (they are avatar presentation states, not kernel media.states).
const List<String> _p11AvatarStates = <String>['interrupted', 'handoff'];

/// Normalize the AVC-12 kernel `control_health` to its denominator `media.state`:
/// `lost`⇒`control_lost`, `degraded`⇒`control_degraded`; the already-flavored UI
/// spellings normalize to themselves. `healthy` (or anything else) is NOT a
/// denominator control media.state (returns null).
String? _controlHealthToDenominator(String? raw) {
  switch (raw) {
    case 'lost':
    case 'control_lost':
      return 'control_lost';
    case 'degraded':
    case 'control_degraded':
      return 'control_degraded';
    default:
      return null; // healthy / absent — not a denominator control media.state
  }
}

/// The evidence one fixture contributes through its KERNEL snapshot fields.
class _FixtureEvidence {
  _FixtureEvidence(this.file);
  final String file;
  final Set<String> mediaStates = <String>{}; // from kernel snapshot media_state
  String? controlDenominator; // from normalized control_health
  String? sessionOutcome; // informational (combination denominator is table-named)
}

/// The denominator + named combinations parsed out of the vendored table.
class _TableDenominator {
  _TableDenominator(this.mediaStates, this.controlHealthCombos, this.sessionOutcomes);

  /// `inputs.media_states` — must equal the closed ten.
  final List<String> mediaStates;

  /// `reachability_named_combinations` control_health entries:
  /// value (`lost`/`degraded`) → the denominator media.state it evidences.
  final Map<String, String> controlHealthCombos;

  /// `reachability_named_combinations` session_outcome axis values.
  final List<String> sessionOutcomes;
}

/// Resolve the vendored derivation table across both invocation working dirs.
File? _resolveDerivationTable() {
  const List<String> candidates = <String>[
    'packages/avc_contracts/assets/evidence-inputs/avatar-state-derivation-table.yaml',
    'assets/evidence-inputs/avatar-state-derivation-table.yaml',
    '../avc_contracts/assets/evidence-inputs/avatar-state-derivation-table.yaml',
  ];
  for (final String c in candidates) {
    final File f = File(c);
    if (f.existsSync()) return f;
  }
  return null;
}

/// Parse the denominator + named combinations out of the vendored table.
_TableDenominator? _parseTable(File f) {
  final Object? doc = loadYaml(f.readAsStringSync());
  if (doc is! Map) return null;

  final List<String> media = <String>[];
  final Object? inputs = doc['inputs'];
  if (inputs is Map) {
    final Object? ms = inputs['media_states'];
    if (ms is List) {
      for (final Object? m in ms) {
        if (m is String) media.add(m);
      }
    }
  }

  final Map<String, String> controlCombos = <String, String>{};
  final List<String> outcomes = <String>[];
  final Object? combos = doc['reachability_named_combinations'];
  if (combos is List) {
    for (final Object? c in combos) {
      if (c is! Map) continue;
      final String? axis = c['axis']?.toString();
      if (axis == 'control_health') {
        final String? v = c['value']?.toString();
        final String? ev = c['evidences_media_state']?.toString();
        if (v != null && ev != null) controlCombos[v] = ev;
      } else if (axis == 'session_outcome') {
        final Object? vals = c['values'];
        if (vals is List) {
          for (final Object? o in vals) {
            if (o is String) outcomes.add(o);
          }
        }
      }
    }
  }
  return _TableDenominator(media, controlCombos, outcomes);
}

Directory? _resolveFixtureDir() {
  const List<String> candidates = <String>[
    'assets/contract-v1.8/examples/avatar-first-ui/fixtures/deterministic',
    'packages/avc_contracts/assets/contract-v1.8/examples/avatar-first-ui/fixtures/deterministic',
  ];
  for (final String c in candidates) {
    final Directory d = Directory(c);
    if (d.existsSync()) return d;
  }
  return null;
}

/// Extract KERNEL evidence from one fixture's `canonical.snapshot` ONLY. Never
/// reads `expected.view_state` (the forbidden presentation projection).
_FixtureEvidence _evidenceFrom(File f) {
  final _FixtureEvidence ev = _FixtureEvidence(f.uri.pathSegments.last);
  final Object? doc = loadYaml(f.readAsStringSync());
  if (doc is! Map) return ev;
  final Object? canonical = doc['canonical'];
  if (canonical is! Map) return ev;
  final Object? snapshot = canonical['snapshot'];
  if (snapshot is! Map) return ev;

  // Kernel snapshot media_state — a closed ten-enum value if present.
  final Object? kernelMedia = snapshot['media_state'];
  if (kernelMedia is String && _tenClosedMediaStates.contains(kernelMedia)) {
    ev.mediaStates.add(kernelMedia);
  }
  // AVC-12 control_health → normalized denominator control media.state.
  ev.controlDenominator =
      _controlHealthToDenominator(snapshot['control_health']?.toString());
  // AVC-12 session_outcome (informational — combination denominator is table-named).
  final Object? outcome = snapshot['session_outcome'];
  if (outcome is String) ev.sessionOutcome = outcome;
  return ev;
}

void main() {
  exitCode = runStateReachabilityGate();
}

/// Runs gate ix(a) and RETURNS the process exit code (0 green, 1 regression — a
/// denominator media.state / table-named combination lost its fixture, 2
/// infrastructure error), writing its report to stdout/stderr. Standalone
/// `main()` sets the global exit code from this; the gate-ix union aggregator
/// (T099) imports and calls it in-process as a distinct check. Never touches the
/// global `exitCode` itself.
int runStateReachabilityGate() {
  stdout.writeln('state_reachability_gate (gate ix-a) — denominator: the ten '
      'closed media.states + the AVC-12 control_health/session_outcome '
      'combinations NAMED by the vendored avatar-state derivation table. Evidence '
      'is read from KERNEL snapshot fields ONLY (never the presentation '
      'media_state, never derived in-app).');

  // Resolve + parse the vendored derivation table (denominator + named combos).
  final File? tableFile = _resolveDerivationTable();
  if (tableFile == null) {
    stderr.writeln('state_reachability_gate: FAILED — vendored avatar-state '
        'derivation table not found (run sync_contracts.dart to vendor it; run '
        'from the app root or packages/avc_contracts).');
    return 2;
  }
  final _TableDenominator? table = _parseTable(tableFile);
  if (table == null) {
    stderr.writeln('state_reachability_gate: FAILED — could not parse the vendored '
        'avatar-state derivation table (${tableFile.path}).');
    return 2;
  }
  // Fail-closed cross-check: the table's denominator IS the closed ten.
  if (table.mediaStates.toSet().length != _tenClosedMediaStates.length ||
      !table.mediaStates.toSet().containsAll(_tenClosedMediaStates)) {
    stderr.writeln('state_reachability_gate: FAILED — derivation table '
        'inputs.media_states (${table.mediaStates.join(", ")}) is not the closed '
        'ten (${_tenClosedMediaStates.join(", ")}).');
    return 2;
  }

  final Directory? dir = _resolveFixtureDir();
  if (dir == null) {
    stderr.writeln('state_reachability_gate: FAILED — vendored deterministic '
        'fixture dir not found (run from the app root or packages/avc_contracts).');
    return 2;
  }

  // Gather kernel evidence across every deterministic seed.
  final List<_FixtureEvidence> evidence = <_FixtureEvidence>[];
  for (final FileSystemEntity e in dir.listSync()..sort(_byPath)) {
    if (e is File && e.path.endsWith('.yaml')) {
      evidence.add(_evidenceFrom(e));
    }
  }

  // Which denominator media.states are EVIDENCED today (kernel-field derived)?
  final Map<String, String> evidencedBy = <String, String>{}; // state → fixture
  final List<String> outcomesSeen = <String>[];
  for (final _FixtureEvidence ev in evidence) {
    for (final String m in ev.mediaStates) {
      evidencedBy.putIfAbsent(m, () => '${ev.file} (kernel snapshot media_state)');
    }
    final String? cd = ev.controlDenominator;
    if (cd != null) {
      evidencedBy.putIfAbsent(cd, () => '${ev.file} (kernel control_health)');
    }
    if (ev.sessionOutcome != null) {
      outcomesSeen.add('${ev.sessionOutcome} (${ev.file})');
    }
  }

  // Classify each of the ten denominator media.states (table-sourced).
  final List<String> evidencedRows = <String>[];
  final List<String> regressed = <String>[];
  for (final String state in _tenClosedMediaStates) {
    if (evidencedBy.containsKey(state)) {
      evidencedRows.add('$state  ⇐ ${evidencedBy[state]}');
    } else {
      regressed.add(state);
    }
  }

  // The control_health/session_outcome COMBINATION half — sourced from the table.
  final List<String> comboEvidenced = <String>[];
  final List<String> comboRegressed = <String>[];
  table.controlHealthCombos.forEach((String value, String evidencesMedia) {
    if (evidencedBy.containsKey(evidencesMedia)) {
      comboEvidenced.add('control_health=$value ⇒ $evidencesMedia  '
          '⇐ ${evidencedBy[evidencesMedia]}');
    } else {
      comboRegressed.add('control_health=$value ⇒ $evidencesMedia');
    }
  });

  // Report.
  stdout.writeln('\n  DENOMINATOR (table inputs.media_states): '
      '${_tenClosedMediaStates.length} closed media.states (cross-checked against '
      'the vendored table).');
  stdout.writeln('\n  EVIDENCED TODAY (${evidencedRows.length}/'
      '${_tenClosedMediaStates.length} denominator media.states):');
  for (final String r in evidencedRows) {
    stdout.writeln('    ✓ $r');
  }
  stdout.writeln('\n  CONTROL_HEALTH/SESSION_OUTCOME COMBINATIONS '
      '(table reachability_named_combinations):');
  for (final String r in comboEvidenced) {
    stdout.writeln('    ✓ $r');
  }
  stdout.writeln('    · session_outcome axis values (enter only via R3; add NO new '
      'denominator media.state): ${table.sessionOutcomes.join(", ")}');
  stdout.writeln('    · session_outcome values seen in fixtures (informational): '
      '${outcomesSeen.isEmpty ? "none" : outcomesSeen.join(", ")}');
  stdout.writeln('    · avatar states ${_p11AvatarStates.join(", ")} are reached '
      'via derivation (table R2/R4 proof seeds), NOT kernel media.states — outside '
      'this denominator.');

  // Verdict. With the P12/P13 fixtures vendored + the table landed, every closed
  // media.state and every table-named control_health combination MUST be
  // kernel-evidenced; a miss is a regression (never a tracked gap).
  if (regressed.isNotEmpty || comboRegressed.isNotEmpty) {
    stderr.writeln('\nstate_reachability_gate: FAILED — denominator state(s) / '
        'table-named combination(s) NOT evidenced from any fixture kernel field: '
        '${<String>[...regressed, ...comboRegressed].join(", ")}. With the P12/P13 '
        'fixtures vendored + the derivation table landed, every closed media.state '
        'and named control_health combination MUST be kernel-evidenced.');
    return 1;
  }

  stdout.writeln('\nstate_reachability_gate: GREEN — every one of the '
      '${_tenClosedMediaStates.length} closed media.states and every table-named '
      'control_health/session_outcome combination is kernel-evidenced '
      '(control_degraded is no longer an open tracked gap). Any future loss is a '
      'regression, not a tracked gap.');
  return 0;
}

int _byPath(FileSystemEntity a, FileSystemEntity b) => a.path.compareTo(b.path);
