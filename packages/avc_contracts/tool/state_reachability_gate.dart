// Gate (ix)(a) — state-reachability (T075 — US4 / F3; contracts/ci-gates.md
// gate ix(a); data-model §4/§6/§7; FR-012/SC-002).
//
// The denominator is the TEN closed kernel `media.states`
// (`avatar-first-ui-profile.schema.yaml`) plus the AVC-12
// `control_health`/`session_outcome` combinations named by the avatar-state
// derivation table. Each denominator state must be REACHABLE by a replayable
// fixture with an expected view-state, EVIDENCED ONLY through the fixture's
// authoritative snapshot KERNEL fields:
//   * the AVC-12 snapshot `media_state` populated to a closed ten-enum value,
//   * the AVC-12 `control_health` (normalized: `lost`⇒`control_lost`,
//     `degraded`⇒`control_degraded`),
//   * the AVC-12 `session_outcome`.
// NEVER through the app-land presentation `media_state` (a superset — data-model
// §4) and NEVER by deriving `media.state` from events in-app (standard §15
// forbids the client authoring an authority axis). This gate therefore reads ONLY
// `canonical.snapshot.*` kernel fields — it never touches `expected.view_state`.
//
// DECIDABLE-WITH-TRACKED-GAPS (settled law). Today:
//   * `control_lost` is EVIDENCED — `control-lost-failure.yaml`'s snapshot
//     `control_health: control_lost` (the sole evidenceable denominator today);
//   * `control_degraded` has NO `control_health=degraded` fixture anywhere — an
//     OPEN, TRACKED gap (prerequisite P13), NEVER silently satisfied;
//   * the EIGHT non-control `media.states` are fixture-blocked (prerequisite P12)
//     — no landed fixture carries a kernel snapshot `media_state` at all;
//   * `interrupted`/`handoff` fixtures are fixture-blocked (prerequisite P11);
//   * the `control_health`/`session_outcome` COMBINATION denominator is
//     BLOCKED-on-P1 (the derivation table names the combinations; it is not yet
//     landed — a factory-owned escalation).
// The gate is GREEN when every denominator state that is evidenceable TODAY is
// evidenced, while REPORTING the P11/P12/P13/P1 open rows explicitly; it exits
// NON-ZERO only if an evidenceable-today denominator regresses (e.g.
// `control_lost` loses its evidencing fixture). Gaps auto-close when the upstream
// fixture lands (a P12/P13 fixture carrying the kernel field flips its row to
// evidenced with no gate change).
//
// Standalone-runnable; NO melos wiring (deferred to T100/Polish). Reads only the
// vendored, content-addressed fixtures under `avc_contracts/assets/` — offline.
//   Run: dart run packages/avc_contracts/tool/state_reachability_gate.dart
//
// Purity: pure Dart, file I/O + YAML parse only (no wall clock, no entropy, no
// network class) — green under the determinism + import-split guards (scan tool/).

import 'dart:io';

import 'package:yaml/yaml.dart';

/// The TEN closed kernel `media.states` (the FR-012/SC-002 denominator —
/// `avatar-first-ui-profile.schema.yaml`; research.md / contracts/shell-and-ui.md).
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

/// The avatar states with no landed fixture — reported as the P11 open row (they
/// are NOT `media.states`, but gate ix(a)'s output tracks them explicitly).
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
  String? sessionOutcome; // informational (combination denominator is P1)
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

  // Kernel snapshot media_state — a closed ten-enum value if present (P12 has not
  // landed, so this is absent in every seed today).
  final Object? kernelMedia = snapshot['media_state'];
  if (kernelMedia is String && _tenClosedMediaStates.contains(kernelMedia)) {
    ev.mediaStates.add(kernelMedia);
  }
  // AVC-12 control_health → normalized denominator control media.state.
  ev.controlDenominator =
      _controlHealthToDenominator(snapshot['control_health']?.toString());
  // AVC-12 session_outcome (informational — the combination denominator is P1).
  final Object? outcome = snapshot['session_outcome'];
  if (outcome is String) ev.sessionOutcome = outcome;
  return ev;
}

void main() {
  exitCode = runStateReachabilityGate();
}

/// Runs gate ix(a) and RETURNS the process exit code (0 green-with-tracked-gaps,
/// 1 regression — an evidenceable-today denominator state lost its fixture, 2
/// infrastructure error), writing its report to stdout/stderr. Standalone
/// `main()` sets the global exit code from this; the gate-ix union aggregator
/// (T099) imports and calls it in-process as a distinct check. Never touches the
/// global `exitCode` itself.
int runStateReachabilityGate() {
  stdout.writeln('state_reachability_gate (gate ix-a) — denominator: the ten '
      'closed media.states + AVC-12 control_health/session_outcome combinations '
      '(P1). Evidence is read from KERNEL snapshot fields ONLY (never the '
      'presentation media_state, never derived in-app).');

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

  // Classify each of the ten denominator states.
  final List<String> evidencedRows = <String>[];
  final List<String> openP12 = <String>[]; // 8 non-control, fixture-blocked
  final List<String> openP13 = <String>[]; // control_degraded, fixture-blocked
  final List<String> regressed = <String>[]; // evidenceable today but MISSING
  for (final String state in _tenClosedMediaStates) {
    if (evidencedBy.containsKey(state)) {
      evidencedRows.add('$state  ⇐ ${evidencedBy[state]}');
    } else if (state == 'control_degraded') {
      openP13.add(state);
    } else if (state == 'control_lost') {
      // Evidenceable today; a miss is a regression, not a tracked gap.
      regressed.add(state);
    } else {
      openP12.add(state); // one of the eight non-control media.states
    }
  }

  // Report.
  stdout.writeln('\n  EVIDENCED TODAY (${evidencedRows.length}/'
      '${_tenClosedMediaStates.length} denominator media.states):');
  for (final String r in evidencedRows) {
    stdout.writeln('    ✓ $r');
  }
  stdout.writeln('\n  OPEN TRACKED GAPS (never silently satisfied):');
  stdout.writeln('    · P13 control_degraded: ${openP13.join(", ")}  '
      '(no control_health=degraded fixture anywhere upstream)');
  stdout.writeln('    · P12 eight non-control media.states: ${openP12.join(", ")}  '
      '(no landed fixture carries a kernel snapshot media_state)');
  stdout.writeln('    · P11 avatar states: ${_p11AvatarStates.join(", ")}  '
      '(no interrupted/handoff fixture)');
  stdout.writeln('    · P1  control_health/session_outcome COMBINATIONS: '
      'BLOCKED-on-P1 (the derivation table naming the combinations is not landed)');
  stdout.writeln('\n  session_outcome values seen (informational — combination '
      'denominator is P1): ${outcomesSeen.isEmpty ? "none" : outcomesSeen.join(", ")}');

  // Verdict. The sole denominator state evidenceable TODAY is control_lost; its
  // regression is the only hard failure. Everything else is a KNOWN tracked
  // prerequisite (P11/P12/P13/P1) — reported open, never silently satisfied.
  final bool controlLostEvidenced = evidencedBy.containsKey('control_lost');
  if (regressed.isNotEmpty || !controlLostEvidenced) {
    stderr.writeln('\nstate_reachability_gate: FAILED — evidenceable-today '
        'denominator state(s) NOT evidenced from any fixture kernel field: '
        '${regressed.join(", ")}. control_lost MUST be evidenceable today '
        '(control-lost-failure.yaml snapshot control_health).');
    return 1;
  }

  stdout.writeln('\nstate_reachability_gate: GREEN-WITH-TRACKED-GAPS — every '
      'denominator state evidenceable today is evidenced (control_lost); the '
      'remaining rows are the explicit, tracked P11/P12/P13/P1 prerequisites '
      '(gaps auto-close when the upstream fixture/table lands).');
  return 0;
}

int _byPath(FileSystemEntity a, FileSystemEntity b) => a.path.compareTo(b.path);
