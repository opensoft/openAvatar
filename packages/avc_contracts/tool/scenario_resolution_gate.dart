// Gate (ix)(b) — scenario-resolution (T098 — Polish/Phase 9; contracts/ci-gates.md
// gate ix(b); data-model §1/§11; plan.md gate ix / P-ledger; FR-040/SC-010).
//
// The UNION of two vendored, content-addressed enumeration sources —
//   (1) the 42 inherited ACR/SCO/RBG/AFU scenarios from the P2 client acceptance
//       map (assets/evidence-inputs/client-acceptance-map.yaml), and
//   (2) the 22 avatar-client-lab capability scenarios from the P10 machine-
//       readable capability-scenario register
//       (assets/evidence-inputs/capability-scenario-register.yaml) —
// where EACH inherited scenario resolves to a FIXTURE, a GOLDEN, or a NAMED
// SUCCESSOR, and EACH of the 9 requirements / 22 capability scenarios carries a
// stable ACL-* id + resolves to a named anchoring gate. The interim P10 checklist
// (a spec transcription enforced by a digest + exactly-22 count only, with a
// sync-time title-match faithfulness guard) is RETIRED: the register's titles +
// counts are machine-checked fail-closed upstream
// (validate-avatar-client.py::check_capability_scenario_register), the pinned
// per-file SHA-256 freezes it (verify_pin / gate ii), and this gate now
// per-scenario-resolves the 22 exactly like the inherited 42 (task 6.1).
//
// RESOLUTION RULES (offline-decidable, over VENDORED assets only):
//   * client_evidence_class: fixture WITH a `fixture:` path that resolves to a
//     vendored seed  → RESOLVED (the seed is replayed by gates i/iii).
//   * client_evidence_class: fixture WITH a `fixture:` path that does NOT resolve
//     to any vendored file → GENUINE VIOLATION (fabricated resolution — the map
//     claims a landed seed that is not there).
//   * client_evidence_class: fixture WITHOUT a `fixture:` path → TRACKED GAP: the
//     resolution class is valid but the evidencing SEED has not landed (an
//     upstream, factory-delivered P-row — plan.md blocked-task ledger
//     P7/P8/P11/P12/P13; never self-served, never silently green).
//   * client_evidence_class: golden → RESOLVED: the scenario resolves TO a
//     frame-exact golden; gate (iv) (Linux-only) owns golden frame-exactness /
//     landed-ness — ix(b) does not re-run flutter (goldens are not vendored
//     assets), it confirms the resolution PATH is declared. Distinct checks,
//     neither subsuming the other.
//   * client_evidence_class: successor WITH a `successor_change:` or
//     `discharge_via:` → RESOLVED (named successor — the evidence lands in the
//     named change, by design).
//   * client_evidence_class: successor WITHOUT any successor named → GENUINE
//     VIOLATION (unresolved successor).
//   * unknown / missing client_evidence_class → GENUINE VIOLATION.
//
// SCO-001-S05 (successor) resolves via the P9 successor register discharge. The
// acceptance map names `discharge_via:
// contracts/avatar-client/evidence-register.implement-avatar-client-lab.yaml`.
// That successor register is FACTORY-SIDE (locked decision 7 / plan P9): landed
// upstream but NOT a bundle member and NOT vendored into the app (its manifest
// registration is deferred to release realization — research R8). So ix(b)
// resolves SCO-001-S05 as a NAMED-SUCCESSOR discharge, corroborated OFFLINE from
// vendored assets:
//   (a) the vendored base kernel evidence-register.yaml carries SCO-001-S05 as a
//       terminal `deferred` entry whose owner_change is `implement-avatar-client-lab`
//       — confirming the deferred scenario is real and owned by THIS change; and
//   (b) IF a future sync vendors the successor register into assets/, this gate
//       auto-confirms its `discharges_deferred: true` + owner_change entry
//       (forward-compatible). It is NEVER read from a sibling openxFactory
//       checkout at CI (offline law — gate ix never reads openxFactory at CI).
//
// GREEN-WITH-TRACKED-GAPS (settled law, exactly like gate ix(a)): the gate is
// GREEN when every inherited scenario either resolves or is an explicit,
// enumerated tracked gap (fixture seed pending upstream), the inherited count is
// exactly 42, and the capability checklist count is exactly 22. It exits
// NON-ZERO only on a GENUINE VIOLATION: a fabricated/unresolvable inherited
// scenario, an inherited count != 42, or a capability checklist count != 22.
// Gaps auto-close when the upstream seed / P10 machine-readable register lands.
//
// Standalone-runnable; NO melos wiring (aggregated in T099/gate ix + T100 melos
// ci). Reads ONLY the vendored, content-addressed assets under
// avc_contracts/assets/ — fully offline, no network class, no wall clock, no
// entropy (green under the determinism + import-split guards; scan tool/).
//   Run: dart run packages/avc_contracts/tool/scenario_resolution_gate.dart
//
// Testability overrides (unset in CI ⇒ vendored defaults, offline):
//   AVC_IXB_ASSETS_ROOT      — override the assets root.
//   AVC_IXB_ACCEPTANCE_MAP   — override the P2 client acceptance map path.
//   AVC_IXB_REGISTER         — override the P10 capability-scenario register path.

import 'dart:io';

import 'package:yaml/yaml.dart';

/// The inherited scenario denominator is FIXED at 42 (settled law; the P2 map's
/// self-declared `expected_scenario_count`).
const int _expectedInheritedScenarios = 42;

/// The inherited requirement denominator is FIXED at 13 (the P2 map's
/// self-declared `expected_requirement_count`).
const int _expectedInheritedRequirements = 13;

/// The capability-scenario denominator is FIXED at 22 (settled law; the P10
/// register's self-declared `expected_scenario_count`).
const int _expectedCapabilityScenarios = 22;

/// The capability-requirement denominator is FIXED at 9 (the P10 register's
/// self-declared `expected_requirement_count`; design D2 Option B).
const int _expectedCapabilityRequirements = 9;

/// The closed set of recognized anchoring gates a capability scenario may name
/// (the register's `proposed_anchoring_gate`, PROPOSED-not-transcribed). Each is a
/// real member of the offline gate suite; an unrecognized gate fails closed.
const Set<String> _recognizedAnchoringGates = <String>{
  'content_addressed_pin', // gate ii verify_pin
  'replay_determinism', // gate iii
  'authority_derivation', // gate vi
  'golden', // gate iv
  'accessibility', // gate v
  'production_boundary', // gate vii
  'fail_closed_seam', // gate viii
  'evidence_completeness', // gate ix
};

/// The ACL-* id patterns the register self-declares (machine_check block).
final RegExp _aclRequirementId = RegExp(r'^ACL-\d{3}$');
final RegExp _aclScenarioId = RegExp(r'^ACL-\d{3}-S\d{2}$');

/// The valid, closed set of client evidence classes (P2 map `evidence_classes`).
const Set<String> _validEvidenceClasses = <String>{'fixture', 'golden', 'successor'};

/// The two vendored bundle roots a repo-relative fixture path may live under.
const List<String> _bundleDirs = <String>['contract-v1.7', 'contract-v1.8'];

/// One inherited scenario's parsed shape.
class _Scenario {
  _Scenario({
    required this.id,
    required this.title,
    required this.requirement,
    required this.evidenceClass,
    required this.gate,
    required this.fixture,
    required this.successorChange,
    required this.dischargeVia,
  });
  final String id;
  final String title;
  final String requirement;
  final String? evidenceClass;
  final String? gate;
  final String? fixture; // repo-relative seed path, if declared
  final String? successorChange;
  final String? dischargeVia;
}

/// A resolution verdict for one scenario.
enum _Verdict { resolved, trackedGap, violation }

class _Resolution {
  _Resolution(this.scenario, this.verdict, this.detail);
  final _Scenario scenario;
  final _Verdict verdict;
  final String detail;
}

String? _env(String key) {
  final String? v = Platform.environment[key];
  return (v == null || v.isEmpty) ? null : v;
}

/// Resolve the assets root — env override, else the two standalone-run candidates.
Directory? _resolveAssetsRoot() {
  final String? override = _env('AVC_IXB_ASSETS_ROOT');
  if (override != null) {
    final Directory d = Directory(override);
    return d.existsSync() ? d : null;
  }
  const List<String> candidates = <String>[
    'assets',
    'packages/avc_contracts/assets',
  ];
  for (final String c in candidates) {
    final Directory d = Directory(c);
    if (d.existsSync()) return d;
  }
  return null;
}

File? _resolveInput(String? envKey, Directory assetsRoot, String relPath) {
  final String? override = envKey == null ? null : _env(envKey);
  if (override != null) {
    final File f = File(override);
    return f.existsSync() ? f : null;
  }
  final File f = File('${assetsRoot.path}/$relPath');
  return f.existsSync() ? f : null;
}

/// True if a repo-relative fixture path resolves to a vendored seed under either
/// bundle dir (the vendoring convention is `<bundle>/<repo-relative-path>`).
bool _fixtureIsLanded(Directory assetsRoot, String repoRelPath) {
  for (final String bundle in _bundleDirs) {
    if (File('${assetsRoot.path}/$bundle/$repoRelPath').existsSync()) return true;
  }
  return false;
}

/// Parse the inherited scenarios out of the P2 client acceptance map.
List<_Scenario> _parseInherited(YamlMap map) {
  final List<_Scenario> out = <_Scenario>[];
  final Object? blocks = map['inherited_scenarios'];
  if (blocks is! YamlList) return out;
  for (final Object? block in blocks) {
    if (block is! YamlMap) continue;
    final String requirement = block['requirement']?.toString() ?? '<unknown>';
    final Object? scenarios = block['scenarios'];
    if (scenarios is! YamlList) continue;
    for (final Object? s in scenarios) {
      if (s is! YamlMap) continue;
      out.add(_Scenario(
        id: s['id']?.toString() ?? '<no-id>',
        title: s['title']?.toString() ?? '',
        requirement: requirement,
        evidenceClass: s['client_evidence_class']?.toString(),
        gate: s['gate']?.toString(),
        fixture: s['fixture']?.toString(),
        successorChange: s['successor_change']?.toString(),
        dischargeVia: s['discharge_via']?.toString(),
      ));
    }
  }
  return out;
}

/// One capability scenario parsed from the P10 register: its stable id + verbatim
/// title, the requirement it belongs to, and its proposed anchoring gate.
class _CapabilityScenario {
  _CapabilityScenario({
    required this.requirementId,
    required this.id,
    required this.title,
    required this.anchoringGate,
  });
  final String requirementId;
  final String id;
  final String title;
  final String? anchoringGate;
}

/// Parse the requirement ids + the flattened scenarios out of the P10 machine-
/// readable capability-scenario register (nested `requirements[].scenarios[]`).
({List<String> requirementIds, List<_CapabilityScenario> scenarios}) _parseRegister(
    YamlMap reg) {
  final List<String> requirementIds = <String>[];
  final List<_CapabilityScenario> scenarios = <_CapabilityScenario>[];
  final Object? reqs = reg['requirements'];
  if (reqs is! YamlList) {
    return (requirementIds: requirementIds, scenarios: scenarios);
  }
  for (final Object? r in reqs) {
    if (r is! YamlMap) continue;
    final String reqId = r['id']?.toString() ?? '<no-id>';
    requirementIds.add(reqId);
    final Object? scen = r['scenarios'];
    if (scen is! YamlList) continue;
    for (final Object? s in scen) {
      if (s is! YamlMap) continue;
      scenarios.add(_CapabilityScenario(
        requirementId: reqId,
        id: s['id']?.toString() ?? '<no-id>',
        title: s['title']?.toString() ?? '',
        anchoringGate: s['proposed_anchoring_gate']?.toString(),
      ));
    }
  }
  return (requirementIds: requirementIds, scenarios: scenarios);
}

/// Does the vendored base kernel evidence-register.yaml carry SCO-001-S05 as a
/// deferred entry owned by `implement-avatar-client-lab`? (offline corroboration)
bool _baseRegisterDefersSco001S05(Directory assetsRoot) {
  final File f = File(
      '${assetsRoot.path}/contract-v1.7/contracts/avatar-client/evidence-register.yaml');
  if (!f.existsSync()) return false;
  final Object? doc = loadYaml(f.readAsStringSync());
  if (doc is! YamlMap) return false;
  final Object? entries = doc['entries'];
  if (entries is! YamlList) return false;
  for (final Object? e in entries) {
    if (e is! YamlMap) continue;
    if (e['scenario_id']?.toString() == 'SCO-001-S05' &&
        e['status']?.toString() == 'deferred' &&
        e['owner_change']?.toString() == 'implement-avatar-client-lab') {
      return true;
    }
  }
  return false;
}

/// If a future sync vendors the successor register into assets/, confirm it
/// discharges SCO-001-S05. Returns the discharge status string, or null if the
/// register is not vendored (factory-side today — the expected state).
String? _successorRegisterDischargeStatus(Directory assetsRoot, String dischargeVia) {
  // dischargeVia is repo-relative (contracts/avatar-client/...); it vendors under
  // the v1.7 kernel bundle by the standard convention.
  final File f = File('${assetsRoot.path}/contract-v1.7/$dischargeVia');
  if (!f.existsSync()) return null;
  final Object? doc = loadYaml(f.readAsStringSync());
  if (doc is! YamlMap) return null;
  final Object? entries = doc['entries'];
  if (entries is! YamlList) return null;
  for (final Object? e in entries) {
    if (e is! YamlMap) continue;
    if (e['scenario_id']?.toString() == 'SCO-001-S05' &&
        e['discharges_deferred'] == true &&
        e['owner_change']?.toString() == 'implement-avatar-client-lab') {
      return e['status']?.toString() ?? 'declared';
    }
  }
  return null;
}

/// Classify ONE inherited scenario into a resolution verdict.
_Resolution _classify(_Scenario s, Directory assetsRoot,
    {required bool baseDefersSco001S05, required String? successorRegStatus}) {
  final String? cls = s.evidenceClass;
  if (cls == null || !_validEvidenceClasses.contains(cls)) {
    return _Resolution(s, _Verdict.violation,
        'unknown/missing client_evidence_class (${cls ?? "none"})');
  }
  switch (cls) {
    case 'fixture':
      final String? path = s.fixture;
      if (path == null) {
        return _Resolution(s, _Verdict.trackedGap,
            'fixture class, no landed seed — upstream P-row pending'
            '${s.gate == null ? "" : " (anchors gate ${s.gate})"}');
      }
      if (_fixtureIsLanded(assetsRoot, path)) {
        return _Resolution(s, _Verdict.resolved, 'fixture $path');
      }
      return _Resolution(s, _Verdict.violation,
          'fixture class names a seed that is NOT vendored: $path');
    case 'golden':
      return _Resolution(s, _Verdict.resolved,
          'golden (gate iv, Linux-only owns frame-exactness)');
    case 'successor':
      final bool named = (s.successorChange != null) || (s.dischargeVia != null);
      if (!named) {
        return _Resolution(s, _Verdict.violation,
            'successor class with no successor_change / discharge_via named');
      }
      // SCO-001-S05: discharge via the P9 successor register.
      if (s.dischargeVia != null) {
        final StringBuffer d = StringBuffer('named-successor discharge via ${s.dischargeVia}');
        if (successorRegStatus != null) {
          d.write('; vendored successor register confirms discharges_deferred '
              '(status: $successorRegStatus)');
        } else {
          d.write('; register FACTORY-SIDE (not vendored — P9/realization; '
              'gate never reads openxFactory at CI)');
        }
        if (baseDefersSco001S05) {
          d.write('; base evidence-register.yaml corroborates the deferred entry '
              'owned by implement-avatar-client-lab');
        }
        return _Resolution(s, _Verdict.resolved, d.toString());
      }
      return _Resolution(s, _Verdict.resolved, 'named successor ${s.successorChange}');
    default:
      return _Resolution(s, _Verdict.violation, 'unreachable evidence class $cls');
  }
}

void main() {
  exitCode = runScenarioResolutionGate();
}

/// Runs gate ix(b) and RETURNS the process exit code (0 green-with-tracked-gaps,
/// 1 genuine violation, 2 infrastructure error), writing its report to
/// stdout/stderr. Standalone `main()` sets the global exit code from this;
/// the gate-ix union aggregator (T099) imports and calls it in-process as a
/// distinct check. Never touches the global `exitCode` itself.
int runScenarioResolutionGate() {
  stdout.writeln('scenario_resolution_gate (gate ix-b) — UNION of the 42 inherited '
      'ACR/SCO/RBG/AFU scenarios (vendored P2 client acceptance map) + the 9/22 '
      'avatar-client-lab capability requirements/scenarios (vendored P10 register). '
      'Each inherited scenario resolves to a fixture / golden / named successor; '
      'each capability scenario carries a stable ACL-* id + a recognized anchoring '
      'gate (register title fidelity is machine-checked upstream; the pinned digest '
      'is verify_pin / gate ii). Offline; reads ONLY vendored assets; never reads '
      'openxFactory at CI.');

  final Directory? assetsRoot = _resolveAssetsRoot();
  if (assetsRoot == null) {
    stderr.writeln('scenario_resolution_gate: FAILED — vendored assets root not '
        'found (run from the app root or packages/avc_contracts, or set '
        'AVC_IXB_ASSETS_ROOT).');
    return 2;
  }

  final File? mapFile =
      _resolveInput('AVC_IXB_ACCEPTANCE_MAP', assetsRoot, 'evidence-inputs/client-acceptance-map.yaml');
  final File? registerFile =
      _resolveInput('AVC_IXB_REGISTER', assetsRoot, 'evidence-inputs/capability-scenario-register.yaml');
  if (mapFile == null || registerFile == null) {
    stderr.writeln('scenario_resolution_gate: FAILED — vendored enumeration '
        'source(s) not found: '
        '${mapFile == null ? "client-acceptance-map.yaml " : ""}'
        '${registerFile == null ? "capability-scenario-register.yaml" : ""}');
    return 2;
  }

  final Object? mapDoc = loadYaml(mapFile.readAsStringSync());
  if (mapDoc is! YamlMap) {
    stderr.writeln('scenario_resolution_gate: FAILED — acceptance map is not a '
        'YAML mapping: ${mapFile.path}');
    return 2;
  }

  // ---- (1) Inherited 42 --------------------------------------------------
  final List<_Scenario> inherited = _parseInherited(mapDoc);
  final bool baseDefers = _baseRegisterDefersSco001S05(assetsRoot);
  final String? successorRegStatus =
      _successorRegisterDischargeStatus(assetsRoot,
          'contracts/avatar-client/evidence-register.implement-avatar-client-lab.yaml');

  final List<_Resolution> resolved = <_Resolution>[];
  final List<_Resolution> gaps = <_Resolution>[];
  final List<_Resolution> violations = <_Resolution>[];
  for (final _Scenario s in inherited) {
    final _Resolution r = _classify(s, assetsRoot,
        baseDefersSco001S05: baseDefers, successorRegStatus: successorRegStatus);
    switch (r.verdict) {
      case _Verdict.resolved:
        resolved.add(r);
      case _Verdict.trackedGap:
        gaps.add(r);
      case _Verdict.violation:
        violations.add(r);
    }
  }

  // Count checks over the inherited set (fixed denominators + self-declared).
  final int declaredScen = (mapDoc['expected_scenario_count'] as int?) ?? -1;
  final int declaredReq = (mapDoc['expected_requirement_count'] as int?) ?? -1;
  final List<String> countViolations = <String>[];
  if (inherited.length != _expectedInheritedScenarios) {
    countViolations.add('inherited scenario count is ${inherited.length}, '
        'expected exactly $_expectedInheritedScenarios');
  }
  if (declaredScen != _expectedInheritedScenarios) {
    countViolations.add('map expected_scenario_count is $declaredScen, '
        'expected $_expectedInheritedScenarios');
  }
  if (declaredReq != _expectedInheritedRequirements) {
    countViolations.add('map expected_requirement_count is $declaredReq, '
        'expected $_expectedInheritedRequirements');
  }

  // ---- (2) Capability register (9 requirements / 22 scenarios) ------------
  // Per-scenario resolution over the machine-readable register (retiring the
  // interim checklist's digest+count-only posture): each of the 22 carries a
  // stable, unique ACL-* id + resolves to a recognized anchoring gate; the 9/22
  // counts must hit their fixed denominators AND match the register's own
  // self-declared expected_* (its title fidelity is machine-checked upstream; the
  // pinned digest is verify_pin / gate ii, not re-decided here).
  final Object? registerDoc = loadYaml(registerFile.readAsStringSync());
  final List<String> registerViolations = <String>[];
  List<String> capRequirementIds = const <String>[];
  List<_CapabilityScenario> capScenarios = const <_CapabilityScenario>[];
  int registerDeclaredReq = -1;
  int registerDeclaredScen = -1;
  if (registerDoc is! YamlMap) {
    registerViolations.add('capability-scenario register is not a YAML mapping');
  } else {
    final ({List<String> requirementIds, List<_CapabilityScenario> scenarios}) parsed =
        _parseRegister(registerDoc);
    capRequirementIds = parsed.requirementIds;
    capScenarios = parsed.scenarios;
    registerDeclaredReq = (registerDoc['expected_requirement_count'] as int?) ?? -1;
    registerDeclaredScen = (registerDoc['expected_scenario_count'] as int?) ?? -1;

    if (capRequirementIds.length != _expectedCapabilityRequirements) {
      registerViolations.add('register requirement count is '
          '${capRequirementIds.length}, expected exactly '
          '$_expectedCapabilityRequirements');
    }
    if (registerDeclaredReq != _expectedCapabilityRequirements) {
      registerViolations.add('register expected_requirement_count is '
          '$registerDeclaredReq, expected $_expectedCapabilityRequirements');
    }
    if (capScenarios.length != _expectedCapabilityScenarios) {
      registerViolations.add('register scenario count is ${capScenarios.length}, '
          'expected exactly $_expectedCapabilityScenarios');
    }
    if (registerDeclaredScen != _expectedCapabilityScenarios) {
      registerViolations.add('register expected_scenario_count is '
          '$registerDeclaredScen, expected $_expectedCapabilityScenarios');
    }

    // Per-requirement id pattern + uniqueness.
    final Set<String> seenReq = <String>{};
    for (final String rid in capRequirementIds) {
      if (!_aclRequirementId.hasMatch(rid)) {
        registerViolations.add('requirement id "$rid" does not match '
            '${_aclRequirementId.pattern}');
      }
      if (!seenReq.add(rid)) {
        registerViolations.add('duplicate requirement id "$rid"');
      }
    }
    // Per-scenario resolution: a stable, unique ACL-* id + a recognized
    // anchoring gate (the interim per-scenario tracked-gap is closed).
    final Set<String> seenScen = <String>{};
    for (final _CapabilityScenario s in capScenarios) {
      if (!_aclScenarioId.hasMatch(s.id)) {
        registerViolations.add('scenario id "${s.id}" does not match '
            '${_aclScenarioId.pattern}');
      }
      if (!seenScen.add(s.id)) {
        registerViolations.add('duplicate scenario id "${s.id}"');
      }
      final String? g = s.anchoringGate;
      if (g == null || !_recognizedAnchoringGates.contains(g)) {
        registerViolations.add('scenario ${s.id} (${s.title}) names an '
            'unrecognized anchoring gate "${g ?? "none"}"');
      }
    }
  }

  // ---- Report ------------------------------------------------------------
  stdout.writeln('\n  INHERITED SCENARIOS (P2 client acceptance map): '
      '${inherited.length} enumerated (expected $_expectedInheritedScenarios; '
      'requirements $declaredReq/$_expectedInheritedRequirements).');
  stdout.writeln('\n  RESOLVED (${resolved.length}/${inherited.length}):');
  for (final _Resolution r in resolved) {
    stdout.writeln('    ✓ ${r.scenario.id}  ${r.scenario.title}');
    stdout.writeln('        ⇐ ${r.detail}');
  }
  stdout.writeln('\n  TRACKED GAPS (${gaps.length}) — fixture seed not yet landed; '
      'never silently green (upstream P-rows: P7 intake remainder / P8 '
      'takeover-recovery / P11 interrupted-handoff / P12-P13 media-states — '
      'plan.md blocked-task ledger; factory-delivered, never self-served):');
  for (final _Resolution r in gaps) {
    stdout.writeln('    · ${r.scenario.id}  ${r.scenario.title}  '
        '[${r.scenario.requirement}] — ${r.detail}');
  }

  stdout.writeln('\n  CAPABILITY SCENARIOS (P10 register): '
      '${capRequirementIds.length} requirements / ${capScenarios.length} scenarios '
      '(expected $_expectedCapabilityRequirements / $_expectedCapabilityScenarios).');
  stdout.writeln('    · counts + ACL-* id pattern/uniqueness + per-scenario '
      'anchoring-gate resolution ${registerViolations.isEmpty ? "VERIFIED" : "FAILED"}; '
      'title fidelity is machine-checked upstream; the pinned digest is verify_pin '
      '/ gate ii.');
  if (registerViolations.isEmpty) {
    for (final _CapabilityScenario s in capScenarios) {
      stdout.writeln('    ✓ ${s.id}  ${s.title}  ⇐ gate ${s.anchoringGate}');
    }
  }

  // ---- Verdict -----------------------------------------------------------
  final bool hasViolation = violations.isNotEmpty ||
      countViolations.isNotEmpty ||
      registerViolations.isNotEmpty;
  if (hasViolation) {
    stderr.writeln('\nscenario_resolution_gate: FAILED — genuine violation(s):');
    for (final _Resolution v in violations) {
      stderr.writeln('    ✗ ${v.scenario.id}  ${v.scenario.title} — ${v.detail}');
    }
    for (final String v in countViolations) {
      stderr.writeln('    ✗ count: $v');
    }
    for (final String v in registerViolations) {
      stderr.writeln('    ✗ register: $v');
    }
    return 1;
  }

  stdout.writeln('\nscenario_resolution_gate: GREEN-WITH-TRACKED-GAPS — all '
      '${inherited.length} inherited scenarios resolve (${resolved.length} '
      'resolved to fixture/golden/named-successor) or are explicit tracked gaps '
      '(${gaps.length} fixture-seed-pending); inherited count = '
      '$_expectedInheritedScenarios; all $_expectedCapabilityScenarios capability '
      'scenarios per-scenario-resolve (stable ACL-* id + anchoring gate) across '
      '$_expectedCapabilityRequirements requirements. No fabricated resolution; '
      'gaps auto-close when the upstream seed lands.');
  return 0;
}
