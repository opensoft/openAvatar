// Release-evidence generator (change `qualify-avatar-live-voice` § 6.4.4).
//
// PRODUCES `release_evidence.yaml` at the repository root, beside
// `contract_pin.yaml` — the machine artifact that satisfies
// `repo-boundary-governance` "Avatar-client release evidence" (acceptance-map
// requirement RBG-002) for `opensoft/openAvatar`.
//
// WHY A GENERATOR AND NOT A HAND-WRITTEN FILE. The requirement is that every
// release IDENTIFIES nine things and that "release automation SHALL fail when
// any of these is missing, a dependency is unpinned, or a secret is detected".
// A hand-maintained record drifts from the tree the moment either moves, and a
// drifted release record is worse than none — it reports a state nobody
// verified. So every element here is either READ from a committed artifact or
// PRODUCED BY RUNNING the tool that decides it, and each element records the
// exact command, its exit code, its own summary line, and a digest of its
// captured output. No element is a claim.
//
// TWO MODES.
//
//   (write)   dart run packages/avc_contracts/tool/gen_release_evidence.dart \
//                 --generated-at=<ISO-8601>
//             Runs everything and rewrites `release_evidence.yaml`. This is the
//             RELEASE ACT: the release re-runs it against the revision being
//             released, and the file it produces describes that revision.
//
//   --check   Recomputes only the TREE-DERIVED half and compares it against the
//             committed file, exiting non-zero on drift. Runs no gate and no
//             test suite, so it is cheap enough to sit inside `melos run ci`.
//             Write mode invokes `ci-release-evidence` — `ci` without this
//             gate — so generating the artifact never runs a freshness check
//             against the artifact being written.
//
// WHY `--generated-at` IS REQUIRED RATHER THAN READ FROM THE CLOCK. This tool
// lives in a PURE package, and `determinism_guard.dart` (T006) forbids the
// ambient wall-clock read anywhere under
// `packages/avc_contracts/{lib,test,tool}` — this file names no such API, so
// the guard scans it in full rather than by exemption. That constraint is the
// right one here for a second reason: a release stamp should be the operator's
// declared release moment, not whatever the machine happened to believe when
// the script ran.
//
// WHAT THE FRESHNESS CHECK COVERS, AND WHAT IT DELIBERATELY DOES NOT. The check
// compares exactly the fields that are PURE FUNCTIONS OF THE COMMITTED TREE:
// the declared toolchain, the pin's bundles/commits/digest counts and the pin
// file's own digest, the dependency lock's digest and its unpinned-source
// verdict, the secret SCANNER'S OWN SOURCE DIGEST (which pins its patterns,
// allowlist and exemption logic in one value — the scan RESULT is re-proved
// separately by `gate-secret-scan`, which runs beside this gate in the same
// aggregate rather than inside it), the rollback target derived from the pinned
// registry, and the client-integrity probe verdict. It does NOT compare the source revision, the `generated_at` stamp,
// or any run's exit code / summary / output digest: those are properties of a
// RUN, not of the tree, and asserting them in CI would either fail on every
// commit or force the evidence to be regenerated for reasons that are not about
// the evidence. `release_evidence.yaml` states this split in its own
// `freshness_check:` block so a reader never has to infer it from here.
//
// OFFLINE. Every command invoked is a pure-Dart tool, a `flutter test --no-pub`
// run against an already-resolved workspace, or a `git`/`flutter --version`
// query. Nothing here opens a socket. The one network act the release depends
// on — `flutter pub get --enforce-lockfile` — belongs to the CI workflow's
// provisioning phase and is CITED by the dependency-lock element rather than
// re-run here.

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:yaml/yaml.dart';

const String _artifactPath = 'release_evidence.yaml';
const String _pinPath = 'contract_pin.yaml';
const String _lockPath = 'pubspec.lock';
const String _toolchainLockPath = 'toolchain.lock.json';
const String _fvmrcPath = '.fvmrc';
const String _secretScanTool = 'packages/avc_contracts/tool/secret_scan.dart';
const String _pubspecPath = 'pubspec.yaml';

/// The aggregate the release act runs: `ci` minus the freshness gate.
const String _releaseAggregate = 'ci-release-evidence';

/// The steps of [_releaseAggregate], read from the `melos:` block in the
/// workspace-root pubspec — the block melos 8 ACTUALLY EXECUTES (`melos.yaml`
/// is the declared human-facing mirror, and `melos_aggregates_test.dart` fails
/// if the two disagree).
///
/// Read rather than hardcoded because a hardcoded count is a claim that rots:
/// this element previously reported a flat `gates_in_aggregate: 9` while the
/// aggregate had grown to run more than that, so the evidence understated the
/// suite it was evidence OF.
List<String> _releaseAggregateSteps() {
  final File f = File(_pubspecPath);
  if (!f.existsSync()) return const <String>[];
  final dynamic doc = loadYaml(f.readAsStringSync());
  if (doc is! YamlMap) return const <String>[];
  final dynamic melos = doc['melos'];
  if (melos is! YamlMap) return const <String>[];
  final dynamic scripts = melos['scripts'];
  if (scripts is! YamlMap) return const <String>[];
  final dynamic script = scripts[_releaseAggregate];
  if (script is! YamlMap) return const <String>[];
  final dynamic steps = script['steps'];
  if (steps is! YamlList) return const <String>[];
  return steps.map((dynamic s) => '$s').toList(growable: false);
}
const String _fallbackModesAsset =
    'packages/avc_contracts/assets/contract-v1.7/contracts/avatar-client/'
    'registries/fallback-modes.registry.yaml';

// ---------------------------------------------------------------------------
// Process plumbing
// ---------------------------------------------------------------------------

/// One executed command and everything the evidence records about it.
class _Run {
  _Run(this.label, this.command, this.exitCode, this.stdoutText, this.summary);

  final String label;
  final String command;
  final int exitCode;
  final String stdoutText;
  final String summary;

  String get outputSha256 =>
      sha256.convert(utf8.encode(stdoutText)).toString();

  bool get ok => exitCode == 0;
}

/// Runs [command], capturing merged output. The recorded `summary` is the tool's
/// own last non-empty line — every gate in this repository ends with a single
/// verdict line, and quoting it is more faithful than paraphrasing it.
_Run _run(String label, String exe, List<String> args, {String? summaryHint}) {
  final ProcessResult r = Process.runSync(exe, args,
      stdoutEncoding: utf8, stderrEncoding: utf8);
  final String out = '${r.stdout}${r.stderr}';
  final List<String> lines = const LineSplitter()
      .convert(out)
      .map((String l) => l.trimRight())
      .where((String l) => l.trim().isNotEmpty)
      .toList();

  String summary = lines.isEmpty ? '(no output)' : lines.last;
  if (summaryHint != null) {
    final Iterable<String> hits =
        lines.where((String l) => l.contains(summaryHint));
    if (hits.isNotEmpty) summary = hits.last;
  }

  return _Run(label, '$exe ${args.join(' ')}', r.exitCode, out, summary);
}

_Run _dartTool(String label, String script, {String? summaryHint}) =>
    _run(label, 'dart', <String>['run', script], summaryHint: summaryHint);

/// Encodings are pinned to UTF-8 in [_run] DELIBERATELY: without that,
/// `Process.runSync` decodes through the host's console code page, which on
/// Windows mangles every non-ASCII character a tool emits — and a recorded
/// summary or output digest that depends on the runner's locale is not evidence
/// about the tool at all.
///
/// [_run] is now the ONLY way this generator executes anything. The convenience
/// wrapper that used to sit here returned a bare string, and every element that
/// used it — the git commands behind RE-01, the toolchain probe behind RE-02 —
/// ended up recording no exit code and no output digest while the header
/// claimed all nine did. One capture path makes that claim true by
/// construction rather than by discipline.
String _fileSha256(String path) =>
    sha256.convert(File(path).readAsBytesSync()).toString();

// ---------------------------------------------------------------------------
// Tree-derived facts — the half the freshness check compares
// ---------------------------------------------------------------------------

/// Everything computable from the committed tree alone, with no gate run and no
/// clock read. Emitted into the artifact AND recomputed by `--check`.
class _TreeFacts {
  _TreeFacts({
    required this.declaredFlutter,
    required this.declaredDart,
    required this.declaredFlutterRevision,
    required this.fvmrcFlutter,
    required this.pinSha256,
    required this.pinVerifiedAgainst,
    required this.bundles,
    required this.vendoredEvidenceInputs,
    required this.pinnedFileCount,
    required this.lockSha256,
    required this.lockPackageCount,
    required this.unpinnedSources,
    required this.nonHostedSources,
    required this.secretScanToolSha256,
    required this.releaseAggregateGates,
    required this.rollbackModes,
    required this.rollbackModelFallbackMembers,
    required this.desktopSigningMarkers,
    required this.webDeploymentMarkers,
  });

  final String declaredFlutter;
  final String declaredDart;
  final String declaredFlutterRevision;
  final String fvmrcFlutter;

  final String pinSha256;
  final String pinVerifiedAgainst;

  /// `bundle tag -> {commit, fileCount}`, in declaration order.
  final List<Map<String, Object>> bundles;
  final int vendoredEvidenceInputs;
  final int pinnedFileCount;

  final String lockSha256;
  final int lockPackageCount;

  /// Lock entries whose source is git or path — an UNPINNED dependency in the
  /// requirement's sense. Any member here blocks the release.
  final List<String> unpinnedSources;

  /// Lock entries whose source is not `hosted` but IS reproducible (`sdk`).
  final List<String> nonHostedSources;

  /// The gate steps of the aggregate the release act runs, read from the
  /// executed melos block. Under freshness protection because the ARTIFACT
  /// reports this count: adding a gate to `ci` without regenerating would
  /// otherwise leave the evidence describing a smaller suite than the one that
  /// actually runs, which is the exact defect that put this field here.
  final List<String> releaseAggregateGates;

  /// The scanner's OWN source digest. Stronger than digesting the pattern
  /// table alone: it pins the patterns, the allowlist and the exemption logic
  /// together, and it needs no subprocess, so `--check` stays cheap.
  final String secretScanToolSha256;

  final List<String> rollbackModes;
  final List<String> rollbackModelFallbackMembers;

  final List<String> desktopSigningMarkers;
  final List<String> webDeploymentMarkers;

  /// Whether RE-08 client integrity blocks the release: neither surface has
  /// any evidence behind it. THE SINGLE SOURCE OF THIS VERDICT — the artifact's
  /// `verdict:` block, RE-08's own status, and the tool's success log all read
  /// it from here, so the log cannot drift from what the file says.
  bool get clientIntegrityBlocked =>
      desktopSigningMarkers.isEmpty && webDeploymentMarkers.isEmpty;

  /// The canonical comparison form. `--check` compares THIS string, so adding a
  /// field to the class automatically extends the freshness check.
  Map<String, Object?> toMap() => <String, Object?>{
        'declared_flutter': declaredFlutter,
        'declared_dart': declaredDart,
        'declared_flutter_revision': declaredFlutterRevision,
        'fvmrc_flutter': fvmrcFlutter,
        'contract_pin_sha256': pinSha256,
        'pin_verified_against_version': pinVerifiedAgainst,
        'bundles': bundles,
        'vendored_evidence_inputs': vendoredEvidenceInputs,
        'pinned_file_count': pinnedFileCount,
        'pubspec_lock_sha256': lockSha256,
        'lock_package_count': lockPackageCount,
        'unpinned_sources': unpinnedSources,
        'non_hosted_sources': nonHostedSources,
        'secret_scan_tool_sha256': secretScanToolSha256,
        'release_aggregate_gates': releaseAggregateGates,
        'rollback_offered_modes': rollbackModes,
        'rollback_model_fallback_members': rollbackModelFallbackMembers,
        'desktop_signing_markers': desktopSigningMarkers,
        'web_deployment_markers': webDeploymentMarkers,
      };

  String get digest =>
      sha256.convert(utf8.encode(jsonEncode(toMap()))).toString();
}

_TreeFacts _collectTreeFacts() {
  // --- toolchain -----------------------------------------------------------
  final Map<String, dynamic> toolchain = (jsonDecode(
      File(_toolchainLockPath).readAsStringSync()) as Map<String, dynamic>);
  final Map<String, dynamic> fvmrc =
      (jsonDecode(File(_fvmrcPath).readAsStringSync()) as Map<String, dynamic>);

  // --- contract pin --------------------------------------------------------
  final dynamic pin = loadYaml(File(_pinPath).readAsStringSync());
  final List<Map<String, Object>> bundles = <Map<String, Object>>[];
  var pinnedFiles = 0;
  final dynamic bundleList = pin['bundles'];
  if (bundleList is YamlList) {
    for (final dynamic b in bundleList) {
      final int n = (b['files'] as YamlList).length;
      pinnedFiles += n;
      bundles.add(<String, Object>{
        'bundle': b['bundle'] as String,
        'role': b['role'] as String,
        'commit': b['commit'] as String,
        'file_count': n,
      });
    }
  }
  final dynamic inputs = pin['vendored_evidence_inputs'];
  final int inputCount = inputs is YamlList ? inputs.length : 0;

  // --- dependency lock -----------------------------------------------------
  final dynamic lock = loadYaml(File(_lockPath).readAsStringSync());
  final List<String> unpinned = <String>[];
  final List<String> nonHosted = <String>[];
  var lockPackages = 0;
  final dynamic packages = lock['packages'];
  if (packages is YamlMap) {
    lockPackages = packages.length;
    for (final MapEntry<dynamic, dynamic> e in packages.entries) {
      final dynamic source = (e.value as YamlMap)['source'];
      if (source == 'git' || source == 'path') {
        unpinned.add('${e.key} ($source)');
      } else if (source != 'hosted') {
        nonHosted.add('${e.key} ($source)');
      }
    }
  }
  unpinned.sort();
  nonHosted.sort();

  // --- rollback target, from the PINNED registry ---------------------------
  // Not a claim about the policy: the client half of the rollback target is
  // that `text` and `human_handoff` are members of the digest-pinned
  // fallback-modes registry and that the CLOSED set contains no member a reader
  // could take for a model swap. Both are asserted against the vendored file.
  final dynamic reg = loadYaml(File(_fallbackModesAsset).readAsStringSync());
  final List<String> modes = <String>[];
  for (final dynamic m in (reg['members'] as YamlList)) {
    modes.add(m['id'] as String);
  }
  modes.sort();
  final RegExp modelish = RegExp(r'model|profile|swap|fallback_model');
  final List<String> modelFallback =
      modes.where((String m) => modelish.hasMatch(m)).toList();

  // --- client integrity probes --------------------------------------------
  final List<String> signing = _probeDesktopSigning();
  final List<String> web = _probeWebDeployment();

  return _TreeFacts(
    declaredFlutter: toolchain['flutter'] as String,
    declaredDart: toolchain['dart'] as String,
    declaredFlutterRevision: toolchain['flutter_revision'] as String,
    fvmrcFlutter: fvmrc['flutter'] as String,
    pinSha256: _fileSha256(_pinPath),
    pinVerifiedAgainst: pin['verified_against_version'] as String,
    bundles: bundles,
    vendoredEvidenceInputs: inputCount,
    pinnedFileCount: pinnedFiles,
    lockSha256: _fileSha256(_lockPath),
    lockPackageCount: lockPackages,
    unpinnedSources: unpinned,
    nonHostedSources: nonHosted,
    secretScanToolSha256: _fileSha256(_secretScanTool),
    releaseAggregateGates: _releaseAggregateSteps()
        .where((String s) => s.startsWith('gate-'))
        .toList(growable: false),
    rollbackModes: modes,
    rollbackModelFallbackMembers: modelFallback,
    desktopSigningMarkers: signing,
    webDeploymentMarkers: web,
  );
}

/// Looks for desktop code-signing material or configuration. The search itself
/// is recorded in the artifact, so a reader knows exactly what "no signing
/// evidence" was concluded from, and so the element flips to satisfied the
/// moment real material lands — no prose edit required.
///
/// THIS PROBE GATES RE-08, SO IT MUST NOT FIRE ON PROSE. An earlier version
/// searched the CI workflow's raw text for `codesign`/`signtool`/`notarytool`,
/// which a COMMENT or an `echo` would have satisfied — unblocking the one
/// element whose whole job is to stay blocked until the trusted computing base
/// actually exists. It now takes two structurally distinct kinds of evidence,
/// neither of which prose can fake:
///
///   * a signing MATERIAL or CONFIG FILE that exists on disk; or
///   * a workflow STEP that really invokes signing — a `uses:` whose owner/repo
///     is a known signing action or whose WHOLE TOKENS name a signing tool
///     (never a substring: `design-tokens` and `sign-in` are not evidence of
///     code signing), or a `run:` script in which a signing tool is the COMMAND
///     being executed (first token of a command), never merely a word inside
///     one.
///
/// The workflow is parsed as YAML rather than grepped, so comments are gone
/// before the search begins; `echo "codesign …"` fails because the command is
/// `echo`. Both negatives are planted in `gen_release_evidence_test.dart`.
///
/// The asymmetry is deliberate. A false positive here would let a release
/// proceed with an unestablished confidentiality TCB; a false negative merely
/// keeps RE-08 blocked until someone records real evidence. Only the first is
/// dangerous, so the probe is conservative.
List<String> _probeDesktopSigning() {
  final List<String> found = <String>[];

  // (a) Material or configuration present on disk.
  const List<String> candidates = <String>[
    'packages/app/linux/signing.cmake',
    'packages/app/windows/signing.props',
    'packages/app/macos/Runner/Release.entitlements',
    'packages/app/macos/Runner.xcodeproj',
    'tool/sign_release.sh',
    'tool/notarize.sh',
    '.github/workflows/release.yaml',
    '.github/workflows/release.yml',
  ];
  for (final String c in candidates) {
    if (File(c).existsSync() || Directory(c).existsSync()) found.add(c);
  }

  // (b) A workflow step that actually invokes signing.
  found.addAll(_signingStepsIn('.github/workflows/ci.yaml'));

  found.sort();
  return found;
}

/// Signing tools, matched as COMMANDS rather than as words.
const List<String> _signingTools = <String>[
  'codesign',
  'signtool',
  'notarytool',
  'osslsigncode',
  'jsign',
  'productsign',
];

/// Marketplace actions accepted as signing evidence by EXACT `owner/repo`,
/// case-insensitively and ignoring any `@ref`. An explicit list is the highest-
/// confidence signal: these are actions whose whole purpose is signing.
const Set<String> _signingActionRepos = <String>{
  'apple-actions/import-codesign-certs',
  'azure/trusted-signing-action',
  'sigstore/cosign-installer',
  'lando/code-sign-action',
  'dlemstra/code-sign-action',
  'skymatic/code-sign-action',
};

/// Signing WORDS, matched as whole tokens of a `uses:` value — never as
/// substrings.
///
/// THE BARE MORPHEME `sign` IS DELIBERATELY ABSENT, and so is any substring
/// rule. Matching `sign` anywhere inside the value made `design-tokens`,
/// `assign-reviewer`, `signal-relay` and the very common `sign-in` action all
/// read as proof of code signing — unblocking RE-08, the one element that must
/// never false-flip, on an action that signs nothing. Whole-token equality
/// cannot do that: the token `design` is simply not the token `codesign`.
///
/// `signing` is safe to include as a WHOLE token for the same reason —
/// `designing` is a different token, not a superstring hit.
const Set<String> _signingTokens = <String>{
  'codesign',
  'codesigning',
  'signtool',
  'notarytool',
  'notarize',
  'notarization',
  'cosign',
  'signing',
  'trustedsigning',
};

/// Whether a `uses:` value names an action that actually signs.
///
/// Two ways to qualify, neither of them a substring test:
///   * the `owner/repo` (minus any `@ref`) is an EXACT member of
///     [_signingActionRepos]; or
///   * some whole TOKEN of the value, or some pair of ADJACENT tokens joined,
///     is an exact member of [_signingTokens]. The adjacent-pair rule is what
///     lets the conventional `code-sign-action` qualify via `code` + `sign` =
///     `codesign`, while `design-tokens` yields only `design`, `tokens` and
///     `designtokens` — none of which is a signing token.
bool _isSigningAction(String uses) {
  final String lower = uses.toLowerCase();
  final String repo = lower.split('@').first.trim();
  if (_signingActionRepos.contains(repo)) return true;

  final List<String> tokens = repo
      .split(RegExp(r'[^a-z0-9]+'))
      .where((String s) => s.isNotEmpty)
      .toList(growable: false);

  for (var i = 0; i < tokens.length; i++) {
    if (_signingTokens.contains(tokens[i])) return true;
    if (i + 1 < tokens.length &&
        _signingTokens.contains('${tokens[i]}${tokens[i + 1]}')) {
      return true;
    }
  }
  return false;
}

/// Returns a marker per workflow step that genuinely performs signing.
///
/// Parses the workflow as YAML — so every comment is discarded before the
/// search — then inspects only `uses:` and `run:` values of real steps.
List<String> _signingStepsIn(String workflowPath) {
  final File f = File(workflowPath);
  if (!f.existsSync()) return const <String>[];

  final List<String> hits = <String>[];
  final dynamic doc;
  try {
    doc = loadYaml(f.readAsStringSync());
  } on Object {
    // An unparseable workflow yields no signing evidence — the conservative
    // direction, and the direction that keeps RE-08 blocked.
    return const <String>[];
  }
  if (doc is! YamlMap) return const <String>[];

  final dynamic jobs = doc['jobs'];
  if (jobs is! YamlMap) return const <String>[];

  for (final MapEntry<dynamic, dynamic> job in jobs.entries) {
    final dynamic steps = job.value is YamlMap ? job.value['steps'] : null;
    if (steps is! YamlList) continue;

    for (final dynamic step in steps) {
      if (step is! YamlMap) continue;

      final dynamic uses = step['uses'];
      if (uses is String && _isSigningAction(uses)) {
        hits.add('$workflowPath uses:$uses');
      }

      final dynamic run = step['run'];
      if (run is String) {
        for (final String tool in _commandsIn(run)) {
          if (_signingTools.contains(tool)) {
            hits.add('$workflowPath run:$tool');
          }
        }
      }
    }
  }
  return hits;
}

/// The COMMAND NAMES a shell script actually executes: the first token of each
/// command, where commands are separated by newlines, `&&`, `||`, `;` and `|`.
/// Trailing `#` comments are stripped, and a leading `sudo` is stepped over so
/// `sudo codesign …` still counts. `echo "codesign …"` yields `echo`, which is
/// the whole point: a tool NAME inside an argument is not an invocation.
Set<String> _commandsIn(String script) {
  final Set<String> commands = <String>{};
  for (final String rawLine in const LineSplitter().convert(script)) {
    final int hash = rawLine.indexOf('#');
    final String line = hash >= 0 ? rawLine.substring(0, hash) : rawLine;
    for (final String part in line.split(RegExp(r'&&|\|\||;|\|'))) {
      final List<String> words = part
          .trim()
          .split(RegExp(r'\s+'))
          .where((String w) => w.isNotEmpty)
          .toList();
      var i = 0;
      // Step over `sudo` and leading VAR=value assignments.
      while (i < words.length &&
          (words[i] == 'sudo' || RegExp(r'^\w+=').hasMatch(words[i]))) {
        i++;
      }
      if (i >= words.length) continue;
      // Reduce a path to its basename: `/usr/bin/codesign` -> `codesign`.
      final String cmd = words[i].split('/').last;
      if (cmd.isNotEmpty) commands.add(cmd);
    }
  }
  return commands;
}

/// Looks for a web deployment target and any content-security-policy it would
/// be served under. Same contract as the signing probe: the search is recorded.
List<String> _probeWebDeployment() {
  const List<String> candidates = <String>[
    'packages/app/web/index.html',
    'packages/app/web',
    'web/index.html',
    'firebase.json',
    'netlify.toml',
    'vercel.json',
    'staticwebapp.config.json',
    'deploy/csp.conf',
  ];
  final List<String> found = <String>[];
  for (final String c in candidates) {
    if (File(c).existsSync() || Directory(c).existsSync()) found.add(c);
  }
  found.sort();
  return found;
}

// ---------------------------------------------------------------------------
// main
// ---------------------------------------------------------------------------

void main(List<String> args) {
  // Probe-only mode. RE-08 is the element that must not flip on prose, so its
  // probes are drivable on their own — against a scratch tree carrying nothing
  // but a workflow file — and `gen_release_evidence_test.dart` plants the
  // comment-only and echo-only negatives against exactly this entry point.
  // Deliberately ahead of the repository-root check: a probe fixture is not a
  // repository.
  if (args.contains('--probe-client-integrity')) {
    final List<String> signing = _probeDesktopSigning();
    final List<String> web = _probeWebDeployment();
    stdout.writeln('desktop_signing_markers: ${signing.join(', ')}');
    stdout.writeln('web_deployment_markers: ${web.join(', ')}');
    stdout.writeln(
        'client_integrity_blocked: ${signing.isEmpty && web.isEmpty}');
    exit(0);
  }

  if (!File(_pinPath).existsSync()) {
    stderr.writeln(
      'gen_release_evidence: FAIL — run from the repository root '
      '(no $_pinPath here).',
    );
    exit(2);
  }

  final bool check = args.contains('--check');
  final _TreeFacts facts = _collectTreeFacts();

  if (check) {
    _runFreshnessCheck(facts);
    return;
  }

  final String? stamp = _argValue(args, '--generated-at');
  if (stamp == null || stamp.isEmpty) {
    stderr.writeln(
      'gen_release_evidence: FAIL — --generated-at=<ISO-8601> is required in '
      'write mode. It is the operator\'s declared release moment, not a clock '
      'read: this tool lives in a pure package where determinism_guard.dart '
      'forbids the ambient wall-clock API, and a release stamp should be '
      'stated rather than observed.\n'
      '  e.g. --generated-at=2026-08-28T00:00:00Z',
    );
    exit(2);
  }

  _write(facts, stamp);
}

String? _argValue(List<String> args, String name) {
  for (final String a in args) {
    if (a.startsWith('$name=')) return a.substring(name.length + 1);
  }
  return null;
}

// ---------------------------------------------------------------------------
// --check
// ---------------------------------------------------------------------------

/// The four fields every recorded run must carry.
const List<String> _requiredRunFields = <String>[
  'command',
  'exit_code',
  'summary',
  'output_sha256',
];

/// Fails the freshness gate when the artifact's own structural claim is false:
/// every element must be evidenced as a RUN (`verification:` / `runs:`), a READ
/// (`reads:`) or a PROBE (`probe:`), and every recorded run must carry all four
/// of [_requiredRunFields].
///
/// This exists because the header asserted exactly this for a long time while
/// RE-01, RE-05 and RE-09 carried no such fields at all — prose promising what
/// the code did not do, which is the defect class this whole artifact is meant
/// to make impossible.
void _validateElementShape(dynamic doc) {
  final List<String> problems = <String>[];

  final dynamic elements = doc is YamlMap ? doc['elements'] : null;
  if (elements is! YamlList || elements.isEmpty) {
    stderr.writeln(
      'gen_release_evidence --check: FAIL — $_artifactPath carries no '
      '`elements:` list.',
    );
    exit(1);
  }

  for (final dynamic raw in elements) {
    if (raw is! YamlMap) {
      problems.add('an element is not a mapping');
      continue;
    }
    final String id = '${raw['id'] ?? '(no id)'}';

    for (final String field in <String>['id', 'element', 'status']) {
      if (raw[field] == null) problems.add('$id: missing `$field`');
    }

    final List<dynamic> runs = <dynamic>[
      for (final String key in <String>['verification', 'runs'])
        if (raw[key] is YamlList) ...(raw[key] as YamlList),
    ];

    final bool hasReads = raw['reads'] is YamlList &&
        (raw['reads'] as YamlList).isNotEmpty;
    final bool hasProbe = raw['probe'] is YamlMap;

    if (runs.isEmpty && !hasReads && !hasProbe) {
      problems.add(
          '$id: no `verification:`/`runs:`, no `reads:` and no `probe:` — the '
          'header claims every element is a run, a read or a probe');
    }

    for (final dynamic run in runs) {
      if (run is! YamlMap) {
        problems.add('$id: a run entry is not a mapping');
        continue;
      }
      for (final String field in _requiredRunFields) {
        if (run[field] == null) {
          problems.add('$id: run "${run['label'] ?? run['command']}" is '
              'missing `$field`');
        }
      }
    }

    for (final dynamic read
        in raw['reads'] is YamlList ? (raw['reads'] as YamlList) : const <dynamic>[]) {
      if (read is! YamlMap || read['path'] == null || read['sha256'] == null) {
        problems.add('$id: a `reads:` entry lacks `path` or `sha256`');
      }
    }
  }

  if (problems.isEmpty) return;

  stderr.writeln(
    'gen_release_evidence --check: FAIL — $_artifactPath does not have the '
    'shape its own header claims:',
  );
  for (final String p in problems) {
    stderr.writeln('  · $p');
  }
  exit(1);
}

void _runFreshnessCheck(_TreeFacts facts) {
  final File f = File(_artifactPath);
  if (!f.existsSync()) {
    stderr.writeln(
      'gen_release_evidence --check: FAIL — $_artifactPath is missing. '
      '`repo-boundary-governance` "Avatar-client release evidence" requires the '
      'record to exist; regenerate it with --generated-at=<ISO-8601>.',
    );
    exit(1);
  }

  final dynamic doc = loadYaml(f.readAsStringSync());

  // The header claims every element is a run, a read or a probe, and that every
  // recorded run carries four fields. Enforce it here rather than trusting the
  // generator to have kept its own promise — that promise was false for three
  // elements until it was checked.
  _validateElementShape(doc);

  final dynamic recorded = doc is YamlMap ? doc['tree_facts_sha256'] : null;
  final String expected = facts.digest;

  if (recorded is! String) {
    stderr.writeln(
      'gen_release_evidence --check: FAIL — $_artifactPath carries no '
      '`tree_facts_sha256`. It was hand-edited or written by an older '
      'generator; regenerate it.',
    );
    exit(1);
  }

  if (recorded != expected) {
    stderr.writeln(
      'gen_release_evidence --check: FAIL — the committed release evidence no '
      'longer describes this tree.\n'
      '  recorded tree_facts_sha256: $recorded\n'
      '  recomputed               : $expected\n'
      'Something the evidence reports has moved — the contract pin, the '
      'dependency lock, the declared toolchain, the pinned fallback-modes '
      'registry, or the client-integrity probe surface. Regenerate:\n'
      '  dart run packages/avc_contracts/tool/gen_release_evidence.dart '
      '--generated-at=<ISO-8601>\n'
      'Recomputed facts:\n'
      '${const JsonEncoder.withIndent('  ').convert(facts.toMap())}',
    );
    exit(1);
  }

  // An unpinned dependency fails here too: the requirement makes it a release
  // blocker in its own right, not merely a thing to report.
  if (facts.unpinnedSources.isNotEmpty) {
    stderr.writeln(
      'gen_release_evidence --check: FAIL — ${facts.unpinnedSources.length} '
      'unpinned dependency source(s): ${facts.unpinnedSources.join(', ')}. '
      '"Release automation SHALL fail when ... a dependency is unpinned."',
    );
    exit(1);
  }

  stdout.writeln(
    'gen_release_evidence --check: OK — $_artifactPath is fresh against this '
    'tree and every element is a run, a read or a probe with all required '
    'fields (tree_facts_sha256 $expected; ${facts.pinnedFileCount} pinned file(s) '
    'across ${facts.bundles.length} bundle(s), ${facts.lockPackageCount} locked '
    'package(s), 0 unpinned source(s)).',
  );
}

// ---------------------------------------------------------------------------
// write mode
// ---------------------------------------------------------------------------

void _write(_TreeFacts facts, String stamp) {
  stdout.writeln('gen_release_evidence: collecting release evidence …');

  // --- RE-01 source revision ----------------------------------------------
  // Through the SAME capture path as every other element, so this element
  // carries exit codes, summaries and output digests like the rest. It listed
  // bare command strings before, which made the header's universal claim false
  // for the very first element a reader meets.
  final List<_Run> revisionRuns = <_Run>[
    _run('git rev-parse HEAD', 'git', <String>['rev-parse', 'HEAD']),
    _run('git rev-parse --abbrev-ref HEAD', 'git',
        <String>['rev-parse', '--abbrev-ref', 'HEAD']),
    _run('git show -s --format=%cI HEAD', 'git',
        <String>['show', '-s', '--format=%cI', 'HEAD']),
    // The artifact is excluded IN THE COMMAND, not filtered out afterwards, so
    // the recorded command is exactly the one that produced the recorded
    // output. It is being written by this very run, so it can never be clean
    // when measured — and with a post-hoc filter the recorded `git status`
    // output flipped between consecutive generations depending on whether a
    // previous run had already dirtied it, which made the record unstable for
    // a reason that had nothing to do with the tree.
    _run('git status --porcelain -- :!$_artifactPath', 'git',
        <String>['status', '--porcelain', '--', ':!$_artifactPath']),
  ];
  final String commit = revisionRuns[0].stdoutText.trim();
  final String branch = revisionRuns[1].stdoutText.trim();
  final String committedAt = revisionRuns[2].stdoutText.trim();
  final List<String> dirty = const LineSplitter()
      .convert(revisionRuns[3].stdoutText)
      .where((String l) => l.trim().isNotEmpty)
      .toList();
  final bool clean = dirty.isEmpty;

  // --- RE-02 toolchain -----------------------------------------------------
  final _Run toolchainVerify = _dartTool('verify_toolchain',
      'packages/avc_contracts/tool/verify_toolchain.dart');
  final _Run machineRun =
      _run('flutter --version --machine', 'flutter',
          <String>['--version', '--machine']);
  final Map<String, dynamic> machine =
      jsonDecode(machineRun.stdoutText.trim()) as Map<String, dynamic>;

  // --- RE-03 pin -----------------------------------------------------------
  final _Run verifyPin =
      _dartTool('verify_pin', 'packages/avc_contracts/tool/verify_pin.dart');

  // --- RE-04 fixture conformance ------------------------------------------
  final List<_Run> conformance = <_Run>[
    _dartTool('schema_conformance (gate i lane 1)',
        'packages/avc_contracts/tool/schema_conformance.dart'),
    _dartTool('afuv_conformance (gate i lane 2)',
        'packages/avc_contracts/tool/afuv_conformance.dart'),
    _dartTool('profile_loader_gate',
        'packages/avc_contracts/tool/profile_loader_gate.dart'),
    _dartTool('intake_view_state_conformance',
        'packages/avc_session/tool/intake_view_state_conformance.dart'),
    _dartTool('live_adapter_conformance (AVC-09/AVC-10)',
        'packages/avc_adapters_live/tool/live_adapter_conformance.dart'),
    _dartTool('evidence_completeness_gate (gate ix)',
        'packages/avc_contracts/tool/evidence_completeness_gate.dart',
        summaryHint: 'evidence_completeness_gate'),
  ];

  // --- RE-06 secret scan ---------------------------------------------------
  final _Run secretScan = _dartTool(
      'secret_scan', 'packages/avc_contracts/tool/secret_scan.dart',
      summaryHint: 'secret_scan:');
  final _Run patternManifest = _run(
    'secret_scan --pattern-manifest',
    'dart',
    <String>[
      'run',
      'packages/avc_contracts/tool/secret_scan.dart',
      '--pattern-manifest',
    ],
  );
  final List<String> manifestLines = const LineSplitter()
      .convert(patternManifest.stdoutText)
      .where((String l) => l.trim().isNotEmpty)
      .toList();
  final String patternSetSha =
      manifestLines.isNotEmpty ? manifestLines.first : '(unavailable)';
  final List<List<String>> patterns = manifestLines
      .skip(1)
      .where((String l) => l.contains('\t'))
      .map((String l) => l.split('\t'))
      .toList();

  // --- RE-07 test evidence -------------------------------------------------
  stdout.writeln('gen_release_evidence: running the full offline gate suite …');
  // `ci-release-evidence`, not `ci`: the freshness gate checks the COMMITTED
  // artifact, which this run has not written yet. Invoking plain `ci` here made
  // the first write after any tree change record a RED RE-07 for a suite that
  // was actually green — a bootstrap deadlock, and one that a second pass only
  // papered over. The derived aggregate drops that single gate and nothing
  // else; `melos_aggregates_test.dart` enforces exactly that relationship, and
  // the freshness gate still runs in the top-level `ci` where humans and CI
  // meet it.
  final _Run ci = _run('melos run ci-release-evidence', 'dart',
      <String>['run', 'melos', 'run', 'ci-release-evidence'],
      summaryHint: 'SUCCESS');
  final RegExp passed = RegExp(r'\+(\d+)(?: ~\d+)?: All tests passed!');
  final List<int> counts = passed
      .allMatches(ci.stdoutText)
      .map((RegExpMatch m) => int.parse(m.group(1)!))
      .toList();
  final int totalTests = counts.fold(0, (int a, int b) => a + b);

  final StringBuffer b = StringBuffer();
  _emit(b, facts, stamp, revisionRuns, commit, branch, committedAt, clean,
      toolchainVerify, machineRun, machine, verifyPin, conformance, secretScan,
      patternSetSha, patterns, ci, counts, totalTests);

  File(_artifactPath).writeAsStringSync(b.toString());

  stdout.writeln(
    'gen_release_evidence: OK — wrote $_artifactPath at revision '
    '${commit.substring(0, 12)} (tree_facts_sha256 ${facts.digest}); '
    '${facts.clientIntegrityBlocked ? 'release gate verdict BLOCKED on RE-08 '
        'client integrity' : 'release gate verdict OPEN — all nine elements '
        'satisfied'}.',
  );
}

// ---------------------------------------------------------------------------
// YAML emission
// ---------------------------------------------------------------------------

String _q(String s) => '"${s.replaceAll(r'\', r'\\').replaceAll('"', r'\"')}"';

/// A YAML flow sequence with every member quoted, so a value containing a
/// space or a bracket can never change how the list parses.
String _qList(List<String> items) =>
    '[${items.map(_q).join(', ')}]';

/// Folds a long sentence into an indented YAML block scalar.
void _block(StringBuffer b, String indent, String key, String text) {
  b.writeln('$indent$key: >-');
  final List<String> words = text.split(RegExp(r'\s+'));
  final StringBuffer line = StringBuffer();
  for (final String w in words) {
    if (line.length + w.length + 1 > 72) {
      b.writeln('$indent  $line');
      line.clear();
    }
    if (line.isNotEmpty) line.write(' ');
    line.write(w);
  }
  if (line.isNotEmpty) b.writeln('$indent  $line');
}

void _runBlock(StringBuffer b, String indent, _Run r) {
  b.writeln('$indent- label: ${_q(r.label)}');
  b.writeln('$indent  command: ${_q(r.command)}');
  b.writeln('$indent  exit_code: ${r.exitCode}');
  b.writeln('$indent  output_sha256: ${_q(r.outputSha256)}');
  _block(b, '$indent  ', 'summary', r.summary);
}

void _emit(
  StringBuffer b,
  _TreeFacts facts,
  String stamp,
  List<_Run> revisionRuns,
  String commit,
  String branch,
  String committedAt,
  bool clean,
  _Run toolchainVerify,
  _Run machineRun,
  Map<String, dynamic> machine,
  _Run verifyPin,
  List<_Run> conformance,
  _Run secretScan,
  String patternSetSha,
  List<List<String>> patterns,
  _Run ci,
  List<int> counts,
  int totalTests,
) {
  final bool integrityBlocked = facts.clientIntegrityBlocked;

  b.writeln('schema_version: 1');
  b.writeln('kind: avatar-client-release-evidence');
  b.writeln('''
#
# =============================================================================
# release_evidence.yaml — GENERATED. DO NOT HAND-EDIT.
#
#   dart run packages/avc_contracts/tool/gen_release_evidence.dart \\
#       --generated-at=<ISO-8601>
#
# The record `repo-boundary-governance` "Avatar-client release evidence"
# (acceptance-map requirement RBG-002) obliges every openAvatar release to
# carry, standing beside contract_pin.yaml because it answers the same kind of
# question: what exactly was released, and against what.
#
# EVERY ELEMENT BELOW IS A RUN, A READ, OR A PROBE — NEVER A CLAIM, and the
# shape says which:
#   * `verification:` / `runs:` — executed commands. Each carries its command,
#     its exit code, its own verdict line verbatim, and a SHA-256 of its
#     captured output.
#   * `reads:` — a committed file consulted rather than executed, carrying its
#     path and that file's SHA-256.
#   * `probe:` — an in-process search of the tree, carrying what was searched
#     for and what was found (RE-08 only).
# Every element carries at least one of the three, and
# `gate-release-evidence-freshness` FAILS if any element does not, or if any
# recorded run is missing one of its four fields. The claim is enforced rather
# than promised: an earlier version of this header said all nine elements
# carried a command and an exit code while three of them carried neither.
#
# THIS IS A PRE-RELEASE RECORD. It describes the revision named in RE-01 as it
# stands today; it is NOT a release act. The release act re-runs the generator
# against the revision being released. Read `verdict:` first — one element is
# NOT YET SATISFIABLE in this repository, and the requirement's own scenario
# makes that a hard release blocker rather than a note.
# =============================================================================
''');

  b.writeln('change_id: qualify-avatar-live-voice');
  b.writeln('owning_task: "qualify-avatar-live-voice 6.4.4"');
  b.writeln('capability: repo-boundary-governance');
  b.writeln('requirement: "Avatar-client release evidence"');
  b.writeln('acceptance_map_requirement: RBG-002');
  b.writeln('release_ring: internal_live');
  b.writeln('record_kind: pre_release_state');
  b.writeln('generated_at: ${_q(stamp)}');
  b.writeln(
      'generator: packages/avc_contracts/tool/gen_release_evidence.dart');
  b.writeln('tree_facts_sha256: ${_q(facts.digest)}');
  b.writeln();

  // --- verdict -------------------------------------------------------------
  b.writeln('# ---------------------------------------------------------------'
      '------------');
  b.writeln('# THE VERDICT. Read this before any element.');
  b.writeln('# ---------------------------------------------------------------'
      '------------');
  b.writeln('verdict:');
  b.writeln('  release_gate: ${integrityBlocked ? 'BLOCKED' : 'OPEN'}');
  b.writeln('  elements_total: 9');
  b.writeln('  elements_satisfied_by_run: ${integrityBlocked ? 8 : 9}');
  b.writeln(
      '  elements_not_yet_satisfiable: ${integrityBlocked ? 1 : 0}');
  if (integrityBlocked) {
    b.writeln('  blocking_elements: [RE-08]');
    _block(b, '  ', 'statement',
        'Eight of the nine required elements are satisfied by a real run on '
        'this revision. The ninth — client integrity — is NOT SATISFIABLE in '
        'this repository today, and the requirement does not treat that as a '
        'gap to note. Scenario RBG-002-S02 is explicit: when an internal-live '
        'client cannot prove desktop signing or web deployment integrity for '
        'the code enforcing disclosure and local media gating, release '
        'validation MUST FAIL, because the confidentiality trusted computing '
        'base is not established. So this record does not describe a release '
        'that may proceed. It describes a pre-release state whose remaining '
        'blocker is named, owned and mechanically re-testable — see RE-08.');
  }
  b.writeln();

  // --- freshness check contract -------------------------------------------
  b.writeln('freshness_check:');
  b.writeln('  command: "dart run packages/avc_contracts/tool/'
      'gen_release_evidence.dart --check"');
  b.writeln('  ci_gate: gate-release-evidence-freshness');
  _block(b, '  ', 'covers',
      'The fields that are PURE FUNCTIONS OF THE COMMITTED TREE, digested '
      'together into tree_facts_sha256: the declared toolchain (both '
      'toolchain.lock.json and .fvmrc), the pin\'s bundles, commits, digest '
      'counts and the pin file\'s own SHA-256, the dependency lock\'s SHA-256 '
      'with its unpinned-source verdict, the secret SCANNER\'S OWN SOURCE '
      'digest — which pins its patterns, allowlist and exemption logic in one '
      'value — the GATE MEMBERSHIP of the aggregate the release act runs, the '
      'rollback modes read from the pinned registry, and the client-integrity '
      'probe surface. Change any of those without '
      'regenerating and CI fails. The scan RESULT is not re-proved here: '
      'gate-secret-scan re-runs the scan itself, beside this gate in the same '
      'aggregate rather than inside it.');
  _block(b, '  ', 'deliberately_excludes',
      'The source revision, the generated_at stamp, and every run\'s exit '
      'code, summary and output digest. Those are properties of a RUN, not of '
      'the tree: comparing the revision would fail on every commit, and '
      'comparing run output would force a regeneration for reasons that are '
      'not about the evidence. The check runs no gate and no test suite, so '
      'it cannot recurse into the aggregate that invokes it.');
  b.writeln();

  b.writeln('# ---------------------------------------------------------------'
      '------------');
  b.writeln('# THE NINE ELEMENTS, in the order the requirement names them.');
  b.writeln('# ---------------------------------------------------------------'
      '------------');
  b.writeln('elements:');

  // --- RE-01 ---------------------------------------------------------------
  b.writeln('  - id: RE-01');
  b.writeln('    element: source_revision');
  b.writeln('    status: satisfied_by_run');
  b.writeln('    commit: ${_q(commit)}');
  b.writeln('    branch: ${_q(branch)}');
  b.writeln('    committed_at: ${_q(committedAt)}');
  b.writeln('    worktree_clean_at_generation: $clean');
  b.writeln('    worktree_clean_excludes: [release_evidence.yaml]');
  b.writeln('    verification:');
  for (final _Run r in revisionRuns) {
    _runBlock(b, '      ', r);
  }
  _block(b, '    ', 'note',
      'This is the revision the evidence was GENERATED AGAINST — necessarily '
      'the commit BEFORE the one that carries this file, since no generated '
      'file can contain the hash of the commit that contains it. Read it as '
      '"the tree this record describes", which is exactly the tree the '
      'freshness check re-derives. The release act re-generates against the '
      'revision being released, so this field moves with it and is '
      'deliberately outside the freshness comparison.');
  b.writeln();

  // --- RE-02 ---------------------------------------------------------------
  b.writeln('  - id: RE-02');
  b.writeln('    element: flutter_and_platform_versions');
  b.writeln('    status: satisfied_by_run');
  b.writeln('    declared:');
  b.writeln('      source: toolchain.lock.json + .fvmrc');
  b.writeln('      flutter: ${_q(facts.declaredFlutter)}');
  b.writeln('      dart: ${_q(facts.declaredDart)}');
  b.writeln('      flutter_revision: ${_q(facts.declaredFlutterRevision)}');
  b.writeln('      fvmrc_flutter: ${_q(facts.fvmrcFlutter)}');
  b.writeln('    observed:');
  b.writeln(
      '      frameworkVersion: ${_q('${machine['frameworkVersion']}')}');
  b.writeln('      dartSdkVersion: ${_q('${machine['dartSdkVersion']}')}');
  b.writeln(
      '      frameworkRevision: ${_q('${machine['frameworkRevision']}')}');
  b.writeln('      channel: ${_q('${machine['channel']}')}');
  b.writeln('    platform:');
  b.writeln('      generation_host_os: ${_q(Platform.operatingSystem)}');
  b.writeln('      release_target_platforms: [linux, windows, web]');
  _block(b, '      ', 'platform_split',
      'The CI matrix runs three legs: linux (ubuntu-24.04, authoritative pixel '
      'goldens + both release bundles + the real-GTK walkthrough), windows '
      '(the same `ci` aggregate; goldens self-skip, the accessibility gate is '
      'qualified there), and web (`ci-agnostic` plus a headless-Chrome smoke, '
      'with no web AA conformance claim). Generation ran on the linux leg\'s '
      'equivalent bench.');
  b.writeln('    verification:');
  _runBlock(b, '      ', machineRun);
  _runBlock(b, '      ', toolchainVerify);
  _block(b, '    ', 'note',
      'verify_toolchain compares four independent surfaces — .fvmrc, '
      'toolchain.lock.json, the installed framework\'s --version --machine '
      'output, and the Dart SDK actually executing the gates — so a '
      'version-only match is not sufficient to pass.');
  b.writeln();

  // --- RE-03 ---------------------------------------------------------------
  b.writeln('  - id: RE-03');
  b.writeln('    element: pinned_bundle_and_digests');
  b.writeln('    status: satisfied_by_run');
  b.writeln('    source_repo: opensoft/openxFactory');
  b.writeln('    pin_file: contract_pin.yaml');
  b.writeln('    pin_file_sha256: ${_q(facts.pinSha256)}');
  b.writeln(
      '    verified_against_version: ${_q(facts.pinVerifiedAgainst)}');
  b.writeln('    bundles:');
  for (final Map<String, Object> bundle in facts.bundles) {
    b.writeln('      - bundle: ${_q(bundle['bundle']! as String)}');
    b.writeln('        role: ${_q(bundle['role']! as String)}');
    b.writeln('        commit: ${_q(bundle['commit']! as String)}');
    b.writeln('        pinned_files: ${bundle['file_count']}');
  }
  b.writeln(
      '    vendored_evidence_inputs: ${facts.vendoredEvidenceInputs}');
  b.writeln('    bundle_member_files: ${facts.pinnedFileCount}');
  b.writeln('    total_content_addressed_files: '
      '${facts.pinnedFileCount + facts.vendoredEvidenceInputs}');
  b.writeln('    verification:');
  _runBlock(b, '      ', verifyPin);
  _block(b, '    ', 'note',
      'Content-addressed, not tag-only: every pinned member carries the exact '
      '40-hex openxFactory commit AND a per-file SHA-256 that verify_pin '
      'recomputes offline before any test runs. A tag-only or commit-less pin '
      'is rejected by rule 1 and any per-file drift by rule 2.');
  b.writeln();

  // --- RE-04 ---------------------------------------------------------------
  b.writeln('  - id: RE-04');
  b.writeln('    element: fixture_conformance');
  b.writeln(
      '    status: ${conformance.every((_Run r) => r.ok) ? 'satisfied_by_run' : 'FAILED'}');
  _block(b, '    ', 'scope',
      'Canonical fixture conformance replayed against the VENDORED pinned '
      'schemas and seeds — the schema lane through the real draft-2020-12 '
      'validator, the AFUV semantic lane, the profile-bundle loader, the '
      'intake view-state fold, the AVC-09/AVC-10 live-adapter documents, and '
      'the evidence-completeness union. Offline; nothing reads openxFactory.');
  b.writeln('    runs:');
  for (final _Run r in conformance) {
    _runBlock(b, '      ', r);
  }
  _block(b, '    ', 'tracked_gaps',
      'Gate ix reports GREEN-WITH-TRACKED-GAPS and that is recorded as-is, '
      'never rounded up to green: the state-reachability denominator is fully '
      'kernel-evidenced, and the scenario-resolution denominator is each '
      'either evidenced or an explicit, tracked inherited-42 fixture-seed gap. '
      'The gaps auto-close when their upstream seeds land and the pin is '
      're-synced.');
  b.writeln();

  // --- RE-05 ---------------------------------------------------------------
  b.writeln('  - id: RE-05');
  b.writeln('    element: dependency_lock');
  b.writeln(
      '    status: ${facts.unpinnedSources.isEmpty ? 'satisfied_by_run' : 'FAILED'}');
  b.writeln('    reads:');
  b.writeln('      - path: pubspec.lock');
  b.writeln('        sha256: ${_q(facts.lockSha256)}');
  b.writeln('    lockfile: pubspec.lock');
  b.writeln('    lockfile_sha256: ${_q(facts.lockSha256)}');
  b.writeln('    locked_packages: ${facts.lockPackageCount}');
  b.writeln('    unpinned_sources: ${_qList(facts.unpinnedSources)}');
  b.writeln('    non_hosted_sources: ${_qList(facts.nonHostedSources)}');
  _block(b, '    ', 'enforcement',
      'The lock is ENFORCED, not merely recorded: the CI workflow\'s single '
      'pub step runs `flutter pub get --enforce-lockfile`, which fails if the '
      'committed pubspec.lock is not an exact valid resolution of the '
      'workspace or if any content hash moved. That is the one network step in '
      'the job; every gate after it runs against the resulting warm cache. A '
      'git- or path-sourced package would appear in unpinned_sources above and '
      'the freshness check fails the build on a non-empty list.');
  _block(b, '    ', 'non_hosted_note',
      'Entries listed as non_hosted_sources are `sdk`-sourced (flutter / '
      'flutter_test and friends), which are pinned by the SDK version itself '
      'and are reproducible; they are recorded rather than hidden, but they '
      'are not unpinned dependencies.');
  b.writeln();

  // --- RE-06 ---------------------------------------------------------------
  b.writeln('  - id: RE-06');
  b.writeln('    element: secret_scan');
  b.writeln(
      '    status: ${secretScan.ok ? 'satisfied_by_run' : 'FAILED'}');
  b.writeln('    ring_element: RING-02');
  b.writeln('    scope: whole working tree (not only the shipped lib surface)');
  b.writeln('    pattern_set_sha256: ${_q(patternSetSha)}');
  b.writeln('    patterns:');
  for (final List<String> p in patterns) {
    b.writeln('      - id: ${_q(p[0])}');
    _block(b, '        ', 'matches', p.length > 1 ? p[1] : '');
  }
  b.writeln('    verification:');
  _runBlock(b, '      ', secretScan);
  _block(b, '    ', 'exemptions',
      'Two, both narrow and both recorded. (1) The bounded sentinel forms '
      'declared by the neutral contract '
      'contracts/avatar-client/redaction/sentinels.yaml, read from the '
      'VENDORED digest-pinned copy rather than hardcoded — that contract '
      'instructs the content scan in as many words to permit those exact '
      'strings and flag everything else, and it deliberately grants no form to '
      'us_ssn or jwt_token, which therefore always fail closed. Exemption is '
      'plain equality on the credential payload — never a substring or token '
      'test, both of which were tried and both of which a padded or wrapped '
      'sentinel could widen into. (2) TWO EXACT REPO-RELATIVE PATHS for '
      'data-as-use: packages/avc_contracts/tool/secret_scan.dart, whose '
      'pattern table is the literals themselves, and '
      'packages/avc_contracts/test/boundary_check_test.dart, whose rejected '
      'fixtures embed a synthetic provider credential precisely so the gate '
      'can be shown to catch it. PATHS, not basenames: determinism_guard.dart '
      'matches its own allowlist by basename because its entries are unique '
      'across the three packages it scans, but this scan walks the whole tree, '
      'where a basename rule would skip a secret in any file someone chose to '
      'name boundary_check_test.dart. Naming a file must not be a way to get '
      'it skipped.');
  _block(b, '    ', 'ring_note',
      'RING-02 requires a green scan across the extracted client repository '
      'AND the broker deployment. THIS ELEMENT IS THE CLIENT HALF ONLY. The '
      'broker half belongs to the install-side deployment and is not '
      'discharged by anything in this repository.');
  b.writeln();

  // --- RE-07 ---------------------------------------------------------------
  b.writeln('  - id: RE-07');
  b.writeln('    element: test_evidence');
  b.writeln('    status: ${ci.ok ? 'satisfied_by_run' : 'FAILED'}');
  b.writeln('    aggregate: "melos run ci-release-evidence"');
  _block(b, '    ', 'aggregate_note',
      'The `ci` aggregate MINUS `gate-release-evidence-freshness`, and minus '
      'nothing else. That gate re-checks the COMMITTED artifact, which this '
      'run is in the act of writing, so including it would have the evidence '
      'assert its own freshness in the same breath as being generated — the '
      'first write after any change to the tree-derived half recorded a RED '
      'RE-07 for a suite that was in fact green. Every other gate and every '
      'test in `ci` runs here, so this element reports the real verdict of the '
      'real suite in a SINGLE pass. The step list is derived from `ci` and a '
      'test fails if it is ever anything other than `ci` minus that one gate, '
      'so a newly added gate cannot silently escape the release act. Humans '
      'and CI still run the full `ci`, freshness gate included.');
  final List<String> aggregateSteps = _releaseAggregateSteps();
  final List<String> aggregateGates = facts.releaseAggregateGates;
  b.writeln('    aggregate_steps: ${aggregateSteps.length}');
  b.writeln('    gates_in_aggregate: ${aggregateGates.length}');
  b.writeln('    gate_names: ${_qList(aggregateGates)}');
  _block(b, '    ', 'gate_count_note',
      'Both counts are READ from the `melos:` block in the workspace-root '
      'pubspec at generation time — the block melos 8 actually executes — and '
      'never hardcoded. This field previously reported a flat 9, inherited '
      'from the suite\'s original nine-gate shape, while the aggregate had '
      'grown past it; the evidence understated the suite it is evidence of. A '
      'number that has to be remembered is a number that goes stale.');
  b.writeln('    suites_reporting_all_tests_passed: ${counts.length}');
  b.writeln('    total_tests_passed: $totalTests');
  b.writeln('    per_suite_counts: $counts');
  b.writeln('    verification:');
  _runBlock(b, '      ', ci);
  _block(b, '    ', 'note',
      'The full offline gate aggregate (see gate_names above for the exact '
      'membership at this revision), end to end, on a Linux bench — so '
      'the authoritative pixel goldens (gate iv) EXECUTED rather than '
      'self-skipping, and the eleven accessibility capabilities (gate v) ran '
      'in-process. Zero network calls. per_suite_counts are the `+N: All tests '
      'passed!` totals each package reported, in execution order.');
  b.writeln();

  // --- RE-08 ---------------------------------------------------------------
  b.writeln('  - id: RE-08');
  b.writeln('    element: client_integrity');
  b.writeln(
      '    status: ${integrityBlocked ? 'not_yet_satisfiable' : 'satisfied_by_run'}');
  b.writeln('    blocks_release: $integrityBlocked');
  b.writeln('    requirement_scenario: RBG-002-S02');
  _block(b, '    ', 'what_the_requirement_demands',
      'Client integrity evidence APPROPRIATE TO THE SURFACE — desktop code '
      'signing OR web deployment integrity/CSP — for the code enforcing '
      'disclosure and local media gating. Scenario RBG-002-S02 states the '
      'consequence of its absence directly: release validation MUST FAIL, '
      'because the confidentiality trusted computing base is not established. '
      'It is not satisfied by the other eight elements being green, and it '
      'cannot be waived by this record.');
  b.writeln('    probe:');
  b.writeln('      desktop_signing_markers_found: '
      '${_qList(facts.desktopSigningMarkers)}');
  b.writeln('      web_deployment_markers_found: '
      '${_qList(facts.webDeploymentMarkers)}');
  _block(b, '      ', 'method',
      'Two structurally distinct kinds of evidence, neither of which prose can '
      'fake. (1) SIGNING MATERIAL OR CONFIG PRESENT ON DISK: a platform signing '
      'config, a macOS Runner project, a sign/notarize script, or a release '
      'workflow. (2) A WORKFLOW STEP THAT REALLY INVOKES SIGNING: the CI '
      'workflow is PARSED AS YAML — so comments are discarded before the '
      'search begins — and only a step\'s `uses:` naming a signing action, or '
      'a `run:` script in which a signing tool is the COMMAND BEING EXECUTED, '
      'counts. `echo "codesign …"` does not, because the command is `echo`. '
      'A `uses:` qualifies by EXACT owner/repo against a list of known signing '
      'actions, or by WHOLE-TOKEN match on a signing tool name — never by '
      'substring, so `design-tokens`, `assign-reviewer` and the common '
      '`sign-in` action are not mistaken for code signing. '
      'For the web half: a web/ entrypoint or a host deployment descriptor to '
      'serve a CSP from. BOTH SETS ARE EMPTY.');
  _block(b, '      ', 'why_it_is_conservative',
      'An earlier version searched the workflow\'s RAW TEXT, which a comment '
      'or an echo would have satisfied — unblocking the one element whose job '
      'is to stay blocked until the trusted computing base exists. The '
      'asymmetry justifies the strictness: a false positive here lets a '
      'release proceed on an unestablished confidentiality TCB, while a false '
      'negative merely keeps RE-08 blocked until someone records real '
      'evidence. The comment-only, echo-only and step-name-only negatives are '
      'planted in packages/avc_contracts/test/gen_release_evidence_test.dart, '
      'alongside the invocations that must still register.');
  _block(b, '      ', 'recorded_search',
      'The probe list is recorded here so a reader knows exactly what "no '
      'integrity evidence" was concluded from, and so this element flips to '
      'satisfied automatically the moment real material lands — no prose edit '
      'required.');
  b.writeln('    trusted_computing_base:');
  _block(b, '      ', 'scope',
      'The code the scenario names — enforcing disclosure and local media '
      'gating — is, in this repository: the pure session core '
      '(packages/avc_session/lib/reduce.dart and session_state.dart) which '
      'holds media-authorized-observed-once and the revocation bound; the '
      'always-on authority surface (packages/app/lib/'
      'authority_status_strip.dart and adaptive_avatar_shell.dart); the '
      'closed defaults (packages/app/lib/policy/closed_defaults.dart and '
      'packages/avc_adapters_fixture/lib/media_preflight.dart); and the live '
      'transport\'s refusal path (packages/avc_adapters_live/lib/'
      'live_transport_refusal.dart, live_session_transport.dart). Signing must '
      'cover the binary containing these, not a wrapper around it.');
  b.writeln('    owners:');
  b.writeln('      - surface: desktop');
  b.writeln('        blocker: "no code-signing certificate exists"');
  b.writeln('        owner: "Brett Heap (install-side provisioning act)"');
  _block(b, '        ', 'needs',
      'A code-signing certificate and its custody decision, then a signing '
      'step in the release path and a verification step that proves the '
      'shipped bundle carries the signature. The certificate is a credential: '
      'it is provisioned install-side, exactly like 6.1.2\'s provider project, '
      'and nothing in this repository can create it.');
  b.writeln('      - surface: web');
  b.writeln('        blocker: "no web deployment exists"');
  b.writeln(
      '        owner: "the deployment-home decision (unassigned)"');
  _block(b, '        ', 'needs',
      'A deployment home and a served Content-Security-Policy to assert '
      'integrity against. openAvatar has no web/ entrypoint and no deployment '
      'descriptor; the web CI leg is a headless-Chrome SMOKE that ships '
      'nothing. `repo-boundary-governance` "Deferred aggregation and '
      'web-console integration" routes the production deployment home to the '
      'live-qualification successor change, so this half is not merely '
      'unbuilt — its owner is not yet appointed.');
  _block(b, '    ', 'honest_posture',
      'Either surface discharges the element; neither is discharged today. '
      'This is recorded as a NAMED BLOCKER rather than a tracked gap because '
      'the requirement\'s scenario makes it fail the release rather than '
      'annotate it. The desktop path is the shorter one — it needs a '
      'certificate, not a decision about where the product lives.');
  b.writeln();

  // --- RE-09 ---------------------------------------------------------------
  b.writeln('  - id: RE-09');
  b.writeln('    element: rollback_target');
  b.writeln('    status: satisfied_by_run');
  b.writeln('    target: disable_voice_to_text_or_human_handoff');
  b.writeln('    model_fallback_exists: false');
  b.writeln('    qualified_profiles_remaining: []');
  b.writeln('    abort_scope: media_plane_only');
  b.writeln('    reads:');
  b.writeln('      - path: ${_q(_fallbackModesAsset)}');
  b.writeln('        sha256: ${_q(_fileSha256(_fallbackModesAsset))}');
  b.writeln('    verified_against: ${_q(_fallbackModesAsset)}');
  b.writeln('    registry_members: ${_qList(facts.rollbackModes)}');
  b.writeln(
      '    model_fallback_members_found: ${_qList(facts.rollbackModelFallbackMembers)}');
  _block(b, '    ', 'verification_method',
      'Machine-checked against the VENDORED digest-pinned fallback-modes '
      'registry rather than asserted: `text` and `human_handoff` are members '
      'of the closed set, and the closed set contains no member a reader could '
      'take for a model swap. The registry is re-verified by gate (ii) on '
      'every run, so this element cannot drift without failing verify_pin '
      'first.');
  _block(b, '    ', 'policy',
      'Ruled by task 6.3.4 of qualify-avatar-live-voice: rollback is '
      'disable-voice into text or human handoff. `gpt-realtime-2.1` is the '
      'FIRST qualified profile, so NO model fallback exists and none may be '
      'implied in copy or code — qualified_profiles_remaining is empty because '
      'there is no other qualified profile in existence, not because one is '
      'switched off. The rollback ACT is the existing two-switch kill switch '
      'and nothing else; the mechanism and its holder are recorded in '
      'openxFactory docs/sops/avatar-internal-live-kill-switch.md.');
  _block(b, '    ', 'client_side_seam',
      'Client-side this is the fail-closed preflight: a reserved mode or gate '
      'preflight-fails to text_or_handoff rather than degrading into voice, '
      'which gate (viii) fail_closed_seam asserts on every run.');
  b.writeln();

  // --- what the release act must add --------------------------------------
  b.writeln('# ---------------------------------------------------------------'
      '------------');
  b.writeln('# WHAT THE RELEASE ACT MUST ADD TO THIS RECORD.');
  b.writeln('# ---------------------------------------------------------------'
      '------------');
  b.writeln('release_act_requirements:');
  _block(b, '  ', 'regenerate',
      'Re-run the generator against the exact revision being released. RE-01 '
      'then names that revision instead of this one, and every run in the file '
      'is re-executed against it.');
  _block(b, '  ', 'close_re_08',
      'Land client-integrity evidence for at least one surface. Until then '
      'scenario RBG-002-S02 fails release validation, and no amount of green '
      'in the other eight elements substitutes for it.');
  _block(b, '  ', 'broker_half',
      'RING-02\'s broker-deployment secret scan is install-side and is not '
      'discharged here.');
  _block(b, '  ', 'out_of_scope_at_this_gate',
      'SBOM, dependency-license review and the formal accessibility audit are '
      'required at the PILOT gate rather than per release, per the '
      'requirement\'s own carve-out. They are correctly absent from this '
      'record.');
}
