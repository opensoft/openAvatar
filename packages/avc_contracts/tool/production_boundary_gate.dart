// Production-boundary gate (viii→vii) — owned-surface RBG-001 scan + harness
// absence assertion (T096 — US6 / Phase 8; gate vii, RBG-001 / FR-002).
//
// Gate vii, the half boundary_check.dart does NOT cover, has TWO obligations:
//
//   (1) OWNED-SURFACE SCAN (RBG-001 / FR-002). The owned, production-shippable
//       Dart surface — every `packages/*/lib/**/*.dart` — MUST contain NO
//       provider credential, NO live model call, NO WebRTC media plane, and NO
//       session-broker network client. Any such code belongs to
//       `qualify-avatar-live-voice`, never this offline change (FR-002). The scan
//       matches PRECISE code identifiers (`RTCPeerConnection`, `WebSocket.connect`,
//       `sk-live-…`, an OpenAI/Anthropic host, …), NOT bare prose words, so a doc
//       comment that merely NAMES a deferred capability (as media_preflight.dart's
//       header does) never false-positives.
//
//   (2) HARNESS COMPILED OUT + ASSERTED ABSENT (gate vii). The lab harness
//       (`main_lab.dart`, `packages/app/lib/harness/**`) is a DEV entrypoint gated
//       by the `XF_LAB` compile-out and self-asserting it cannot mount without it.
//       A harness file that MOUNTS an app (`void main(` / `runApp(`) MUST be
//       `XF_LAB`-gated + carry the mount assertion. The PRODUCTION entrypoint
//       (`packages/app/lib/main.dart`, T088) MUST NOT import or mount any harness
//       SURFACE (`main_lab.dart` or a harness widget module under
//       `packages/app/lib/harness/`), but MAY reference the compile-out GUARD's
//       flag (`harness/harness_guard.dart` → `kHarnessCompiledIn`) — that import
//       is how FR-031's "asserted absent" is proven (the guard pulls in no harness
//       surface), never a harness mount. The scan matches an actual
//       `import`/`export` STATEMENT of a harness surface, so a doc comment or the
//       assertion-message string that merely NAMES the harness never false-positives.
//
// SCOPE (owned surface = the SHIPPED code): `packages/*/lib/`. Build-time tooling
// (`tool/`, incl. this gate) and tests (`test/`) are NOT shipped and are excluded
// — so this gate never scans (and never flags) its own pattern table.
//
// Standalone: `dart run packages/avc_contracts/tool/production_boundary_gate.dart`
// from the app root. Exit 0 = clean; exit 1 = a violation (each offending file +
// reason on stderr); exit 2 = the owned surface could not be located.
//
// Purity/guards: pure Dart, file I/O only. No wall-clock read, no entropy, no
// network/socket class — green under the determinism + import-split guards.

import 'dart:io';

// ---------------------------------------------------------------------------
// Forbidden owned-surface constructs (RBG-001 / FR-002) — PRECISE identifiers.
// Bare prose words ("WebRTC", "session broker", "voice") are intentionally NOT
// listed, so a doc comment that names a deferred capability never trips the gate.
// ---------------------------------------------------------------------------

class _ForbiddenPattern {
  const _ForbiddenPattern(this.category, this.pattern);
  final String category;
  final RegExp pattern;
}

final List<_ForbiddenPattern> _forbidden = <_ForbiddenPattern>[
  // WebRTC media plane.
  _ForbiddenPattern('webrtc-media-plane', RegExp(r'\bRTCPeerConnection\b')),
  _ForbiddenPattern('webrtc-media-plane', RegExp(r'\bcreatePeerConnection\b')),
  _ForbiddenPattern('webrtc-media-plane', RegExp(r'\bRTCSessionDescription\b')),
  _ForbiddenPattern('webrtc-media-plane', RegExp(r'\bRTCIceCandidate\b')),
  _ForbiddenPattern('webrtc-media-plane', RegExp(r'\bgetUserMedia\b')),
  _ForbiddenPattern('webrtc-media-plane', RegExp(r'\bcreateOffer\b')),
  _ForbiddenPattern('webrtc-media-plane', RegExp(r'\bcreateAnswer\b')),
  _ForbiddenPattern('webrtc-media-plane', RegExp(r'\bMediaStream\s*\(')),
  // Session-broker / live network client (an offline app opens NO socket).
  _ForbiddenPattern('session-broker-client', RegExp(r'\bWebSocket\.connect\b')),
  _ForbiddenPattern('session-broker-client', RegExp(r'\bSocket\.connect\b')),
  _ForbiddenPattern('session-broker-client', RegExp(r'\bRawSocket\.connect\b')),
  _ForbiddenPattern('session-broker-client', RegExp(r'\bSecureSocket\.connect\b')),
  _ForbiddenPattern('session-broker-client', RegExp(r'\bHttpClient\s*\(')),
  // Provider credential (precise secret prefixes / a PEM private key).
  _ForbiddenPattern('provider-credential', RegExp(r'sk-live-')),
  _ForbiddenPattern('provider-credential', RegExp(r'sk-ant-')),
  _ForbiddenPattern('provider-credential', RegExp(r'sk-proj-')),
  _ForbiddenPattern('provider-credential', RegExp(r'sk_live_')),
  _ForbiddenPattern('provider-credential', RegExp(r'\bAKIA[0-9A-Z]{16}\b')),
  _ForbiddenPattern('provider-credential', RegExp(r'\bghp_[A-Za-z0-9]{20,}')),
  _ForbiddenPattern('provider-credential', RegExp(r'xox[baprs]-')),
  _ForbiddenPattern(
      'provider-credential', RegExp(r'-----BEGIN [A-Z ]*PRIVATE KEY-----')),
  // Live model call (a provider host or SDK call).
  _ForbiddenPattern('live-model-call', RegExp(r'api\.openai\.com')),
  _ForbiddenPattern('live-model-call', RegExp(r'api\.anthropic\.com')),
  _ForbiddenPattern('live-model-call', RegExp(r'generativelanguage\.googleapis\.com')),
  _ForbiddenPattern('live-model-call', RegExp(r'\.chat\.completions\b')),
];

class _Violation {
  const _Violation(this.file, this.line, this.category, this.detail);
  final String file;
  final int line;
  final String category;
  final String detail;
}

// ---------------------------------------------------------------------------
// Owned-surface discovery: every `packages/*/lib/**/*.dart` under [root].
// ---------------------------------------------------------------------------

Directory? _packagesDir() {
  // Resolve `packages/` across run CWDs (app root, or one level in).
  for (final String candidate in <String>['packages', '../packages', '../../packages']) {
    final Directory d = Directory(candidate);
    if (d.existsSync()) {
      return d;
    }
  }
  return null;
}

/// Every owned, production-shippable Dart file (`packages/*/lib/**/*.dart`).
/// Excludes `tool/` (build tooling, incl. this gate) and `test/` (not shipped).
List<File> _ownedSurfaceFiles(Directory packages) {
  final List<File> files = <File>[];
  for (final FileSystemEntity pkg in packages.listSync()) {
    if (pkg is! Directory) {
      continue;
    }
    final Directory lib = Directory('${pkg.path}/lib');
    if (!lib.existsSync()) {
      continue;
    }
    for (final FileSystemEntity e in lib.listSync(recursive: true)) {
      if (e is File && e.path.endsWith('.dart')) {
        files.add(e);
      }
    }
  }
  files.sort((File a, File b) => a.path.compareTo(b.path));
  return files;
}

/// Normalize an absolute/relative scan path to a repo-root-relative path
/// (`packages/<pkg>/lib/<file>.dart`) for stable, matchable reporting.
///
/// "Stable" has to mean stable ACROSS PLATFORMS, not just across working
/// directories. `Directory.listSync` hands back NATIVE paths, so on Windows the
/// listed segments arrive separated by `\` — the scan itself is unaffected (it
/// reads whatever the OS handed it), but the reported path came out as
/// `packages\app/lib\live_media.dart`, and `packages/` was not even found by the
/// `lastIndexOf` below, so the trim silently fell through to the full absolute
/// path. A gate that fires correctly but names its violation in a
/// platform-dependent spelling is not matchable, which is exactly what the
/// gate-vii suite asserts. Separators are therefore folded to `/` FIRST, then
/// trimmed. On POSIX the `replaceAll` is a no-op.
String _relPath(String path) {
  final String posix = path.replaceAll(r'\', '/');
  final int i = posix.lastIndexOf('packages/');
  return i >= 0 ? posix.substring(i) : posix;
}

// ---------------------------------------------------------------------------
// (1) Owned-surface forbidden-construct scan.
// ---------------------------------------------------------------------------

List<_Violation> _scanOwnedSurface(List<File> files) {
  final List<_Violation> violations = <_Violation>[];
  for (final File file in files) {
    final String rel = _relPath(file.path);
    final List<String> lines = file.readAsLinesSync();
    for (int i = 0; i < lines.length; i++) {
      final String line = lines[i];
      for (final _ForbiddenPattern fp in _forbidden) {
        if (fp.pattern.hasMatch(line)) {
          violations.add(_Violation(rel, i + 1, fp.category, line.trim()));
        }
      }
    }
  }
  return violations;
}

// ---------------------------------------------------------------------------
// (2) Harness compiled-out + asserted-absent-from-production.
// ---------------------------------------------------------------------------

bool _isHarnessPath(String rel) =>
    rel.endsWith('/main_lab.dart') ||
    rel.endsWith('packages/app/lib/main_lab.dart') ||
    rel.contains('/lib/harness/');

bool _mountsAnApp(String source) =>
    RegExp(r'\bvoid\s+main\s*\(').hasMatch(source) ||
    RegExp(r'\brunApp\s*\(').hasMatch(source);

/// A harness entrypoint that mounts an app MUST be `XF_LAB`-gated + carry the
/// mount assertion (so it is compiled out of and asserted absent from production).
List<_Violation> _scanHarnessGating(List<File> files) {
  final List<_Violation> violations = <_Violation>[];
  for (final File file in files) {
    final String rel = _relPath(file.path);
    if (!_isHarnessPath(rel)) {
      continue;
    }
    final String source = file.readAsStringSync();
    if (!_mountsAnApp(source)) {
      continue; // not a mountable entrypoint (e.g. a harness helper widget)
    }
    if (!source.contains('XF_LAB')) {
      violations.add(_Violation(rel, 0, 'harness-not-compiled-out',
          'a harness entrypoint that mounts an app is not XF_LAB-gated'));
    }
    if (!source.contains('assert(')) {
      violations.add(_Violation(rel, 0, 'harness-not-asserted-absent',
          'a harness entrypoint carries no mount assertion (asserted absent)'));
    }
  }
  return violations;
}

/// The production entrypoint MUST NOT import or mount any harness SURFACE. A
/// violation is an actual `import`/`export` STATEMENT of `main_lab.dart` or of a
/// `harness/…` module OTHER than the compile-out guard `harness_guard.dart`.
/// main.dart legitimately imports ONLY the guard's `kHarnessCompiledIn` flag to
/// ASSERT the harness is absent (FR-031's "asserted absent"), so the guard import
/// is allowed; and because the pattern is anchored to an `import`/`export`
/// statement, a doc comment or the assertion-message string that merely NAMES the
/// harness is not an import and never trips the gate. Vacuous until T088 lands
/// main.dart.
List<_Violation> _scanProductionEntry(Directory packages) {
  final File mainDart = File('${packages.path}/app/lib/main.dart');
  if (!mainDart.existsSync()) {
    return const <_Violation>[]; // ready for T088 — nothing to mount the harness
  }
  final List<String> lines = mainDart.readAsLinesSync();
  final RegExp harnessSurfaceImport = RegExp(
    r'''^\s*(?:import|export)\s+['"][^'"]*'''
    r'''(?:main_lab\.dart|harness/(?!harness_guard\.dart\b)[^'"]*)['"]''',
  );
  final List<_Violation> violations = <_Violation>[];
  for (int i = 0; i < lines.length; i++) {
    if (harnessSurfaceImport.hasMatch(lines[i])) {
      violations.add(_Violation('packages/app/lib/main.dart', i + 1,
          'harness-mounted-in-production',
          'the production entrypoint imports a lab harness surface'));
    }
  }
  return violations;
}

// ---------------------------------------------------------------------------
// main.
// ---------------------------------------------------------------------------

void main() {
  final Directory? packages = _packagesDir();
  if (packages == null) {
    stderr.writeln(
      'production_boundary_gate: could not locate `packages/` from '
      '${Directory.current.path} — run from the app root.',
    );
    exitCode = 2;
    return;
  }

  final List<File> owned = _ownedSurfaceFiles(packages);
  final List<_Violation> violations = <_Violation>[
    ..._scanOwnedSurface(owned),
    ..._scanHarnessGating(owned),
    ..._scanProductionEntry(packages),
  ];

  if (violations.isEmpty) {
    final bool hasProdEntry =
        File('${packages.path}/app/lib/main.dart').existsSync();
    stdout.writeln(
      'production_boundary_gate: OK — owned surface clean across '
      '${owned.length} lib file(s) (no provider credential / live model call / '
      'WebRTC media plane / session-broker network client); '
      '${hasProdEntry ? 'production main.dart does not mount the harness' : 'no production main.dart yet (harness-absence vacuous; ready for T088)'}.',
    );
    return;
  }

  stderr.writeln(
    'production_boundary_gate: FAILED — the owned surface violates the gate-vii '
    'production boundary (RBG-001 / FR-002). Route any such code to '
    'qualify-avatar-live-voice, never this offline change:',
  );
  for (final _Violation v in violations) {
    final String at = v.line > 0 ? ':${v.line}' : '';
    stderr.writeln('  [${v.category}] ${v.file}$at  — ${v.detail}');
  }
  exitCode = 1;
}
