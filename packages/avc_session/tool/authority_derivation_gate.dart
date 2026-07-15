// Gate (vi) — authority-derivation gate (T073 — US4 / F3; contracts/ci-gates.md
// gate vi; contracts/session-core.md § deriveAvatarState; data-model §6).
//
// Proves the load-bearing safety property of the presentation layer:
//   * the avatar presentation state is a PURE FUNCTION of media/control authority
//     (the same normalized view-state always derives the same state);
//   * `control_lost` / `control_degraded` (and any compromised / fail-closed
//     control axis) NEVER map to `speaking` — they derive the safe `blocked`
//     state (the "never speaking under compromised control" invariant);
//   * the client emits NO authoritative event and executes NO tool call: the
//     selector library depends ONLY on the normalized view-state and returns an
//     enum — it structurally cannot author an authority axis.
//
// TABLE-VALIDATED (contract-v1.12 realization; adopt-avatar-client-lab-candidates
// task 6.2). The AUTHORITATIVE neutral four-axis derivation table (the ten closed
// `media.states` + AVC-12 `control_health`/`session_outcome` → the six states) has
// LANDED upstream and is vendored as a pinned evidence input. This gate validates
// the LIVE selector against the VENDORED table: the exhaustive invariant
// enumeration (below) PLUS the table's `media_state_map` (R5 base) +
// `processing_overlay` — asserting `deriveAvatarState` derives exactly what the
// table declares for every named axis combination. The table is LAW: any
// disagreement is fixed in the APP selector, never in the vendored table. An
// explicit `--table <path.json>` still overrides for a scratch violation fixture.
//
// Wired into `melos run ci` (gate vi); it auto-discovers the vendored table. Exits
// NON-ZERO on any violation, zero when clean.
//   Run:   dart run packages/avc_session/tool/authority_derivation_gate.dart
//   Table: dart run packages/avc_session/tool/authority_derivation_gate.dart --table <path.json>
//
// Purity: pure Dart, file I/O + YAML parse only (no wall clock, no entropy, no
// network class) — it stays green under the determinism + import-split guards.

import 'dart:convert';
import 'dart:io';

import 'package:yaml/yaml.dart';

import 'package:avc_session/avc_session.dart';

/// The control axis values the gate enumerates (the fail-closed `unknown` is
/// included — an unrecognized control value must never assume authority).
const List<ControlState> _controls = <ControlState>[
  ControlState.healthy,
  ControlState.degraded,
  ControlState.lost,
  ControlState.unknown,
];

/// A representative slice of the presentation media projection (a superset of the
/// closed kernel `media.states` — data-model §4), including the ones the interim
/// projection resolves (`speaking`/`processing`/`interrupted`) and the terminals
/// (`revoked`/`blocked`/`idle`/`capture_authorized`).
const List<String> _medias = <String>[
  'idle',
  'capture_authorized',
  'processing',
  'speaking',
  'interrupted',
  'revoked',
  'blocked',
  'listening',
  'permission',
];

/// The selector library (pure) — its imports are asserted to be a subset of this
/// allowlist so it holds no command sink / transport / tool executor and thus can
/// emit no authoritative event nor execute a tool call.
const Set<String> _selectorImportAllowlist = <String>{
  'session_state.dart',
};

/// One derivation case built from the enumerated axes.
NormalizedViewState _view({
  required ControlState control,
  required String media,
  bool failClosed = false,
  bool handoff = false,
}) =>
    NormalizedViewState(
      controlState: control,
      mediaState: media,
      failClosed: failClosed,
      handoff: handoff,
    );

/// The NORMATIVE INTERIM INVARIANTS a (view → derived) pair MUST satisfy. Returns
/// the list of violated-invariant messages (empty ⇒ compliant).
List<String> _invariantViolations(
  NormalizedViewState v,
  AvatarPresentationState got,
) {
  final bool compromised = v.controlState != ControlState.healthy; // lost/degraded/unknown
  final bool unsafe = compromised || v.failClosed;
  final List<String> out = <String>[];

  // I1/I2: compromised control or a fail-closed view-state ⇒ blocked.
  if (unsafe && got != AvatarPresentationState.blocked) {
    out.add('control=${v.controlState.name} failClosed=${v.failClosed} '
        'media=${v.mediaState} ⇒ ${got.name} (MUST be blocked)');
  }
  // The explicit "never speaking under compromised/fail-closed control" law.
  if (unsafe && got == AvatarPresentationState.speaking) {
    out.add('control=${v.controlState.name} failClosed=${v.failClosed} '
        'derived SPEAKING (control_lost/control_degraded/fail-closed MUST NEVER '
        'derive speaking)');
  }
  // I3: a handoff under healthy, non-fail-closed control ⇒ handoff.
  if (!unsafe && v.handoff && got != AvatarPresentationState.handoff) {
    out.add('healthy handoff ⇒ ${got.name} (MUST be handoff)');
  }
  return out;
}

/// Enumerate the authority input space and check the interim invariants + purity
/// against the LIVE selector. Returns violation messages.
List<String> _checkLiveSelector() {
  final List<String> violations = <String>[];
  var cases = 0;
  for (final ControlState control in _controls) {
    for (final String media in _medias) {
      for (final bool failClosed in <bool>[false, true]) {
        for (final bool handoff in <bool>[false, true]) {
          final NormalizedViewState v = _view(
            control: control,
            media: media,
            failClosed: failClosed,
            handoff: handoff,
          );
          final AvatarPresentationState a = deriveAvatarState(v);
          // Purity: a second call on an equal view-state derives the same state.
          final AvatarPresentationState b = deriveAvatarState(v);
          if (a != b) {
            violations.add('NON-PURE: $v derived ${a.name} then ${b.name}');
          }
          violations.addAll(_invariantViolations(v, a));
          cases++;
        }
      }
    }
  }
  stdout.writeln('  · live-selector: enumerated $cases authority cases '
      '(${_controls.length} control × ${_medias.length} media × failClosed × handoff)');
  return violations;
}

/// Assert the selector is a PURE function of authority with no authority-emitting
/// dependency: its library imports are a subset of [_selectorImportAllowlist], so
/// it holds no command sink / transport / tool executor. Returns violations.
List<String> _checkNoAuthorityEmission() {
  final List<String> violations = <String>[];
  final File? src = _resolveSelectorSource();
  if (src == null) {
    violations.add('could not locate derive_avatar_state.dart to scan');
    return violations;
  }
  final RegExp importLine = RegExp(r'''^\s*(?:import|export)\s+['"]([^'"]+)['"]''');
  for (final String line in src.readAsLinesSync()) {
    final RegExpMatch? m = importLine.firstMatch(line);
    if (m == null) continue;
    final String uri = m.group(1)!;
    // Only same-package relative imports are permitted, each in the allowlist.
    final bool ok = !uri.startsWith('package:') &&
        !uri.startsWith('dart:') &&
        _selectorImportAllowlist.contains(uri.split('/').last);
    if (!ok) {
      violations.add('selector imports "$uri" — outside the pure view-state '
          'allowlist (a command sink / transport / tool executor would let the '
          'client author an authority axis)');
    }
  }
  stdout.writeln('  · no-emission: derive_avatar_state.dart imports are within '
      'the pure view-state allowlist (${_selectorImportAllowlist.join(", ")})');
  return violations;
}

/// A supplied derivation-table row (the P1 seam / a scratch violation fixture).
/// Each row declares the authority axes + the `expect`ed avatar state; the gate
/// checks it against BOTH the invariants (a proposed row that itself violates the
/// safety law fails) AND the live selector (a row whose `expect` disagrees with
/// the selector fails).
List<String> _checkTable(String path) {
  final List<String> violations = <String>[];
  final File file = File(path);
  if (!file.existsSync()) {
    return <String>['table not found at "$path"'];
  }
  final Object? doc = jsonDecode(file.readAsStringSync());
  final Object? rows = (doc is Map) ? doc['rows'] : doc;
  if (rows is! List) {
    return <String>['table "$path": expected a top-level `rows` list'];
  }
  var n = 0;
  for (final Object? raw in rows) {
    if (raw is! Map) continue;
    n++;
    final ControlState control =
        _normalizeControl(raw['control_health']?.toString());
    final String media = raw['media_state']?.toString() ?? 'idle';
    final bool failClosed = raw['fail_closed'] == true;
    final bool handoff = raw['handoff'] == true;
    final NormalizedViewState v = _view(
      control: control,
      media: media,
      failClosed: failClosed,
      handoff: handoff,
    );
    final AvatarPresentationState derived = deriveAvatarState(v);

    final Object? expectRaw = raw['expect'];
    if (expectRaw != null) {
      final AvatarPresentationState? expect = _stateByName(expectRaw.toString());
      if (expect == null) {
        violations.add('row $n: unknown expected state "$expectRaw"');
      } else {
        // (a) the DECLARED mapping must itself satisfy the invariants.
        violations.addAll(_invariantViolations(v, expect)
            .map((String s) => 'row $n (declared): $s'));
        // (b) the declared mapping must agree with the live selector.
        if (expect != derived) {
          violations.add('row $n: control=${control.name} media=$media '
              'failClosed=$failClosed handoff=$handoff — table expects '
              '${expect.name} but the selector derives ${derived.name}');
        }
      }
    }
    // The derived state must always satisfy the invariants (belt-and-braces).
    violations.addAll(_invariantViolations(v, derived)
        .map((String s) => 'row $n (derived): $s'));
  }
  stdout.writeln('  · table: checked $n row(s) from "$path"');
  return violations;
}

/// Validate the LIVE selector against the VENDORED neutral derivation table
/// (YAML): every `media_state_map` (R5 base) entry + the `processing_overlay`
/// output must resolve identically through `deriveAvatarState`. The control axis
/// is held consistent — the two control media.states (`control_lost` /
/// `control_degraded`) are "handled at R1", so they are tested under their
/// compromised control axis; the rest resolve under healthy control. The
/// control/handoff/fail-closed invariant rules are covered by the exhaustive
/// live-selector enumeration in [_checkLiveSelector], so they are not re-walked
/// here. The table is LAW: a disagreement is fixed in the APP, never the table.
List<String> _checkYamlTable(File file) {
  final List<String> violations = <String>[];
  final Object? doc = loadYaml(file.readAsStringSync());
  if (doc is! Map) {
    return <String>['derivation table is not a YAML mapping: "${file.path}"'];
  }
  var checked = 0;

  final Object? map = doc['media_state_map'];
  if (map is! Map || map.isEmpty) {
    violations.add('derivation table has no `media_state_map`');
  } else {
    for (final MapEntry<Object?, Object?> e in map.entries) {
      final String media = e.key.toString();
      final ControlState control =
          (media == 'control_lost' || media == 'control_degraded')
              ? _normalizeControl(media) // handled at R1 — consistent axis
              : ControlState.healthy;
      checked += _checkTableRow(
        control: control,
        media: media,
        expectName: e.value.toString(),
        where: 'media_state_map[$media]',
        violations: violations,
      );
    }
  }

  // processing_overlay: a command in flight projects to presentation
  // media_state `processing` and must derive the overlay output (thinking).
  final Object? overlay = doc['processing_overlay'];
  if (overlay is Map && overlay['output'] != null) {
    checked += _checkTableRow(
      control: ControlState.healthy,
      media: 'processing',
      expectName: overlay['output'].toString(),
      where: 'processing_overlay',
      violations: violations,
    );
  }

  stdout.writeln('  · table: checked $checked named axis combination(s) from '
      '"${file.path}" (media_state_map R5 base + processing_overlay); the '
      'control/handoff/fail-closed invariant rules are covered by the exhaustive '
      'live-selector enumeration.');
  return violations;
}

/// Check one table-declared (view → expected avatar state) mapping against BOTH
/// the invariants and the live selector. Returns 1 (a row was checked).
int _checkTableRow({
  required ControlState control,
  required String media,
  required String expectName,
  required String where,
  required List<String> violations,
}) {
  final NormalizedViewState view = _view(control: control, media: media);
  final AvatarPresentationState derived = deriveAvatarState(view);
  final AvatarPresentationState? expect = _stateByName(expectName);
  if (expect == null) {
    violations.add('$where: unknown expected state "$expectName"');
    return 1;
  }
  // (a) the DECLARED mapping must itself satisfy the invariants;
  violations.addAll(_invariantViolations(view, expect)
      .map((String s) => '$where (declared): $s'));
  // (b) the declared mapping must agree with the live selector.
  if (expect != derived) {
    violations.add('$where: table maps media=$media (control=${control.name}) to '
        '${expect.name} but the selector derives ${derived.name} — fix the APP '
        'selector to implement the table, never the vendored table');
  }
  // (c) belt-and-braces: the derived state must satisfy the invariants too.
  violations.addAll(_invariantViolations(view, derived)
      .map((String s) => '$where (derived): $s'));
  return 1;
}

/// Resolve the vendored neutral derivation table across invocation working dirs.
File? _resolveVendoredTable() {
  const List<String> candidates = <String>[
    'packages/avc_contracts/assets/evidence-inputs/avatar-state-derivation-table.yaml',
    '../avc_contracts/assets/evidence-inputs/avatar-state-derivation-table.yaml',
    'assets/evidence-inputs/avatar-state-derivation-table.yaml',
  ];
  for (final String c in candidates) {
    final File f = File(c);
    if (f.existsSync()) return f;
  }
  return null;
}

ControlState _normalizeControl(String? raw) {
  switch (raw) {
    case 'healthy':
      return ControlState.healthy;
    case 'degraded':
    case 'control_degraded':
      return ControlState.degraded;
    case 'lost':
    case 'control_lost':
      return ControlState.lost;
    default:
      return ControlState.unknown;
  }
}

AvatarPresentationState? _stateByName(String name) {
  for (final AvatarPresentationState s in AvatarPresentationState.values) {
    if (s.name == name) return s;
  }
  return null;
}

File? _resolveSelectorSource() {
  const List<String> candidates = <String>[
    'lib/derive_avatar_state.dart', // CWD = packages/avc_session
    'packages/avc_session/lib/derive_avatar_state.dart', // CWD = app root
    '../avc_session/lib/derive_avatar_state.dart', // CWD = packages/<other>
  ];
  for (final String c in candidates) {
    final File f = File(c);
    if (f.existsSync()) return f;
  }
  return null;
}

String? _tableArg(List<String> args) {
  final int i = args.indexOf('--table');
  if (i >= 0 && i + 1 < args.length) return args[i + 1];
  return null;
}

void main(List<String> args) {
  stdout.writeln('authority_derivation_gate (gate vi) — presentation state is a '
      'pure function of authority; control_lost/control_degraded NEVER derive '
      'speaking. Validated against the invariants AND the vendored neutral '
      'derivation table (media_state_map + processing_overlay).');

  final List<String> violations = <String>[];
  violations.addAll(_checkLiveSelector());
  violations.addAll(_checkNoAuthorityEmission());

  // The authoritative neutral derivation table (P1) has LANDED + is vendored:
  // validate the live selector against it. An explicit --table <path.json>
  // overrides for a scratch violation fixture (JSON rows shape).
  final String? tableArg = _tableArg(args);
  if (tableArg != null) {
    violations.addAll(_checkTable(tableArg));
  } else {
    final File? vendored = _resolveVendoredTable();
    if (vendored == null) {
      violations.add('the vendored avatar-state derivation table was not found '
          '(assets/evidence-inputs/avatar-state-derivation-table.yaml) — run '
          'sync_contracts.dart to vendor it, or pass --table <path.json>');
    } else {
      violations.addAll(_checkYamlTable(vendored));
    }
  }

  if (violations.isEmpty) {
    stdout.writeln('authority_derivation_gate: OK — the selector is a pure '
        'function of authority, satisfies every invariant, and resolves every '
        'named axis combination in the vendored derivation table identically.');
    return;
  }

  stderr.writeln('authority_derivation_gate: FAILED — '
      '${violations.length} violation(s):');
  for (final String v in violations) {
    stderr.writeln('  ✗ $v');
  }
  exitCode = 1;
}
