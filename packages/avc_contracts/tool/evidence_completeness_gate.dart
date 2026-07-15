// Gate (ix) — evidence-completeness UNION aggregator (T099 — Polish/Phase 9;
// contracts/ci-gates.md gate ix; plan.md gate ix; FR-038).
//
// Gate (ix) is the UNION of TWO DISTINCT machine checks, NEITHER SUBSUMING THE
// OTHER (settled law):
//   (a) state-reachability   — state_reachability_gate.dart (T075): each of the
//       ten closed kernel media.states + the AVC-12 control_health/session_outcome
//       combinations named by the derivation table is reachable by a replayable
//       fixture with an expected view-state, evidenced from KERNEL fields only.
//   (b) scenario-resolution  — scenario_resolution_gate.dart (T098): the union of
//       the 42 inherited ACR/SCO/RBG/AFU scenarios + the 22 avatar-client-lab
//       capability scenarios each resolves to a fixture, a golden, or a named
//       successor; exactly-42 / exactly-22 counts enforced.
//
// This aggregator runs BOTH as distinct checks IN-PROCESS (each exposes a
// return-code function; imported with a prefix so their standalone `main`s do
// not collide), then combines their exit semantics and prints a MERGED gap
// report. The two checks cover DISJOINT denominators — (a) the ten media.states
// (reachability), (b) the 42+22 acceptance scenarios (resolution) — so neither
// can stand in for the other; both ALWAYS run (no short-circuit), and either one
// failing fails the union.
//
// EXIT SEMANTICS (union): 0 = both green-with-tracked-gaps; 2 = either check hit
// an infrastructure error (missing vendored input); 1 = either check found a
// genuine violation (a regressed reachability denominator, or a fabricated /
// mis-counted scenario resolution). Infrastructure (2) outranks violation (1)
// outranks green (0) — the highest child code wins, so a real regression is
// never masked by the other check's green.
//
// GREEN carries through: the union is GREEN when both children are green. At
// contract-v1.12 the state-reachability denominator is FULLY kernel-evidenced (the
// P1 derivation table + the P12/P13 fixtures landed — no reachability gap) and the
// P10 capability register per-scenario-resolves; every remaining open row (the
// inherited-42 fixture-seed gaps P7/P8/P11) is reported explicitly by its child and
// never silently satisfied.
//
// Standalone-runnable; wired into `melos run ci` as gate ix in T100. Fully
// offline — both children read ONLY vendored, content-addressed assets under
// avc_contracts/assets/ and NEVER read a sibling openxFactory checkout at CI
// (FR-004/offline). Pure Dart, file I/O only — green under the determinism +
// import-split guards.
//   Run: dart run packages/avc_contracts/tool/evidence_completeness_gate.dart

import 'dart:io';

import 'scenario_resolution_gate.dart' as ixb;
import 'state_reachability_gate.dart' as ixa;

void main() {
  stdout.writeln('=' * 78);
  stdout.writeln('evidence_completeness_gate (gate ix) — UNION of two DISTINCT '
      'machine checks, neither subsuming the other:');
  stdout.writeln('  (a) state-reachability  — the ten closed media.states + '
      'AVC-12 combinations (kernel-evidenced)');
  stdout.writeln('  (b) scenario-resolution — the 42 inherited + 22 capability '
      'scenarios (fixture/golden/named-successor)');
  stdout.writeln('Both run as distinct checks; the union fails if EITHER fails. '
      'Offline — vendored assets only, never openxFactory at CI.');
  stdout.writeln('=' * 78);

  // ---- Check (a): state-reachability (ix a) ------------------------------
  stdout.writeln('\n----- gate ix(a): state-reachability -----\n');
  final int codeA = ixa.runStateReachabilityGate();

  // ---- Check (b): scenario-resolution (ix b) -----------------------------
  // ALWAYS runs — (b) does not subsume (a) and (a) does not subsume (b), so a
  // failure in (a) must NOT skip (b) (both denominators are reported every run).
  stdout.writeln('\n----- gate ix(b): scenario-resolution -----\n');
  final int codeB = ixb.runScenarioResolutionGate();

  // ---- Merged verdict ----------------------------------------------------
  // Union exit code: the highest child code wins (2 infra > 1 violation > 0
  // green), so neither check can mask the other's failure.
  final int union = <int>[codeA, codeB].reduce((int a, int b) => a > b ? a : b);

  stdout.writeln('\n${'=' * 78}');
  stdout.writeln('gate ix — MERGED VERDICT');
  stdout.writeln('  (a) state-reachability : ${_label(codeA)}');
  stdout.writeln('  (b) scenario-resolution: ${_label(codeB)}');
  stdout.writeln('=' * 78);

  if (union == 0) {
    stdout.writeln('\nevidence_completeness_gate (gate ix): GREEN-WITH-TRACKED-GAPS '
        '— both distinct checks green; the state-reachability denominator is fully '
        'kernel-evidenced (the P1 table + P12/P13 fixtures landed — no reachability '
        'gap) and the 42+22 scenario-resolution denominator is each either evidenced '
        'or an explicit, tracked inherited-42 fixture-seed gap (P7/P8/P11). Neither '
        'check subsumed the other; no gap silently satisfied.');
  } else if (union == 2) {
    stderr.writeln('\nevidence_completeness_gate (gate ix): FAILED (infrastructure) '
        '— a child check could not resolve a vendored input '
        '(a=${_label(codeA)}, b=${_label(codeB)}). Fix the vendored assets / run '
        'locus; this is not a green-with-tracked-gaps state.');
  } else {
    stderr.writeln('\nevidence_completeness_gate (gate ix): FAILED — a genuine '
        'evidence-completeness violation in a distinct check '
        '(a=${_label(codeA)}, b=${_label(codeB)}). See the failing child section '
        'above; the union never masks a regression with the other check\'s green.');
  }
  exitCode = union;
}

String _label(int code) {
  switch (code) {
    case 0:
      return 'GREEN-WITH-TRACKED-GAPS (0)';
    case 1:
      return 'VIOLATION (1)';
    case 2:
      return 'INFRASTRUCTURE ERROR (2)';
    default:
      return 'UNKNOWN ($code)';
  }
}
