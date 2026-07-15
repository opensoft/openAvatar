// Fail-closed-seam gate (viii) — T097 (US6 / Phase 8; FR-034, ci-gates.md gate
// viii).
//
// Gate viii obligation: the deferred live ports ship fixture adapters whose
// defaults HOLD the vendored interface-lock closed set —
//   * offline_drafts             ⇒ disabled
//   * attachments                ⇒ reference_only
//   * second_instance            ⇒ denied
//   * push_to_talk               ⇒ preflight_fails_to_text_or_handoff
//   * pre_speech_review          ⇒ reserved_fails_preflight
//   * reserved_retention_classes ⇒ forbidden
//
// This gate reads the closed set FROM the vendored `interface-lock.yaml`
// (`frozen.closed_defaults`) — the SOURCE OF TRUTH — and asserts the fixture-
// adapter layer's DECLARED held set
// (`avc_adapters_fixture/lib/fixture_closed_defaults.dart`,
// `fixtureAdapterClosedDefaults`) matches it key-for-key. The gate NEVER
// hard-codes the closed set; it audits the adapter declaration against the lock.
// A drift — a mutated adapter default, a missing key, an extra key, or a value
// that no longer matches the lock — FAILS the gate (fail-closed).
//
// Standalone: run from the app root —
//   `dart run packages/avc_adapters_fixture/tool/fail_closed_seam_gate.dart`
// Exit 0 = the fixture-adapter defaults hold the interface-lock closed set;
// exit 1 = a drift; exit 2 = a source (lock / adapter declaration) is missing or
// unparseable.
//
// Purity/guards: pure Dart, file I/O only (no `package:yaml` dep in this pure
// package — the flat `closed_defaults` block is hand-parsed). No wall-clock read,
// no entropy, no network — green under the determinism + import-split guards.

import 'dart:io';

// ---------------------------------------------------------------------------
// Source resolution across run CWDs (app root, or the package dir).
// ---------------------------------------------------------------------------

const List<String> _lockCandidates = <String>[
  'packages/avc_contracts/assets/contract-v1.7/contracts/avatar-client/interface-lock.yaml',
  '../avc_contracts/assets/contract-v1.7/contracts/avatar-client/interface-lock.yaml',
  '../../packages/avc_contracts/assets/contract-v1.7/contracts/avatar-client/interface-lock.yaml',
];

const List<String> _adapterDeclCandidates = <String>[
  'packages/avc_adapters_fixture/lib/fixture_closed_defaults.dart',
  'lib/fixture_closed_defaults.dart',
  '../../packages/avc_adapters_fixture/lib/fixture_closed_defaults.dart',
];

File? _firstExisting(List<String> candidates) {
  for (final String c in candidates) {
    final File f = File(c);
    if (f.existsSync()) {
      return f;
    }
  }
  return null;
}

// ---------------------------------------------------------------------------
// Parse the vendored interface-lock `frozen.closed_defaults` block (hand-parsed
// flat scalar map — no yaml dependency in this pure package).
// ---------------------------------------------------------------------------

int _indentOf(String line) => line.length - line.trimLeft().length;

final RegExp _keyValue = RegExp(r'^\s*([A-Za-z0-9_]+):\s*(.*)$');

/// Read the `closed_defaults:` child map from [lockFile]. Returns null if the
/// block is absent (a malformed / wrong lock).
Map<String, String>? _parseLockClosedDefaults(File lockFile) {
  final List<String> lines = lockFile.readAsLinesSync();
  int? blockIndent;
  final Map<String, String> out = <String, String>{};
  for (int i = 0; i < lines.length; i++) {
    final String line = lines[i];
    final String trimmed = line.trimLeft();
    if (blockIndent == null) {
      // Seeking the `closed_defaults:` parent key (a key with no inline value).
      final RegExpMatch? m = _keyValue.firstMatch(line);
      if (m != null && m.group(1) == 'closed_defaults' && m.group(2)!.trim().isEmpty) {
        blockIndent = _indentOf(line);
      }
      continue;
    }
    // Inside the block: skip blanks + comment-only lines.
    if (trimmed.isEmpty || trimmed.startsWith('#')) {
      continue;
    }
    // A line at or below the block indent ends the block.
    if (_indentOf(line) <= blockIndent) {
      break;
    }
    final RegExpMatch? m = _keyValue.firstMatch(line);
    if (m == null) {
      continue;
    }
    final String value = m.group(2)!.trim();
    if (value.isEmpty) {
      continue; // a nested parent — not a scalar closed-default
    }
    out[m.group(1)!] = value;
  }
  return blockIndent == null ? null : out;
}

// ---------------------------------------------------------------------------
// Parse the fixture-adapter declared held set (`fixtureAdapterClosedDefaults`
// const map) from its Dart source — the value the gate AUDITS against the lock.
// ---------------------------------------------------------------------------

final RegExp _mapEntry = RegExp(r"^\s*'([^']+)'\s*:\s*'([^']+)'\s*,?\s*$");

/// Read the `fixtureAdapterClosedDefaults` map entries from [declFile]. Returns
/// null if the map declaration is absent.
Map<String, String>? _parseAdapterDefaults(File declFile) {
  final List<String> lines = declFile.readAsLinesSync();
  bool inMap = false;
  final Map<String, String> out = <String, String>{};
  for (final String line in lines) {
    if (!inMap) {
      if (line.contains('fixtureAdapterClosedDefaults') && line.contains('{')) {
        inMap = true;
      }
      continue;
    }
    if (line.contains('};') || line.trimLeft().startsWith('}')) {
      inMap = false;
      break;
    }
    final RegExpMatch? m = _mapEntry.firstMatch(line);
    if (m != null) {
      out[m.group(1)!] = m.group(2)!;
    }
  }
  return inMap || out.isNotEmpty ? out : null;
}

// ---------------------------------------------------------------------------
// main.
// ---------------------------------------------------------------------------

void main() {
  final File? lockFile = _firstExisting(_lockCandidates);
  if (lockFile == null) {
    stderr.writeln(
      'fail_closed_seam_gate: could not locate the vendored interface-lock.yaml '
      'from ${Directory.current.path} — run from the app root.',
    );
    exitCode = 2;
    return;
  }
  final File? declFile = _firstExisting(_adapterDeclCandidates);
  if (declFile == null) {
    stderr.writeln(
      'fail_closed_seam_gate: could not locate '
      'fixture_closed_defaults.dart from ${Directory.current.path}.',
    );
    exitCode = 2;
    return;
  }

  final Map<String, String>? lock = _parseLockClosedDefaults(lockFile);
  if (lock == null || lock.isEmpty) {
    stderr.writeln(
      'fail_closed_seam_gate: no `frozen.closed_defaults` block found in '
      '${lockFile.path} — cannot audit the fixture-adapter defaults.',
    );
    exitCode = 2;
    return;
  }
  final Map<String, String>? adapter = _parseAdapterDefaults(declFile);
  if (adapter == null || adapter.isEmpty) {
    stderr.writeln(
      'fail_closed_seam_gate: no `fixtureAdapterClosedDefaults` map found in '
      '${declFile.path}.',
    );
    exitCode = 2;
    return;
  }

  // Audit: the fixture-adapter held set must match the lock key-for-key.
  final List<String> problems = <String>[];
  for (final MapEntry<String, String> e in lock.entries) {
    final String? held = adapter[e.key];
    if (held == null) {
      problems.add(
        'MISSING: the fixture adapters do not hold `${e.key}` '
        '(interface-lock requires `${e.key}: ${e.value}`)',
      );
    } else if (held != e.value) {
      problems.add(
        'DRIFT: `${e.key}` held as `$held` but the interface-lock closed '
        'default is `${e.value}`',
      );
    }
  }
  for (final String key in adapter.keys) {
    if (!lock.containsKey(key)) {
      problems.add(
        'EXTRA: the fixture adapters declare `$key` which is not an '
        'interface-lock closed default',
      );
    }
  }

  if (problems.isEmpty) {
    stdout.writeln(
      'fail_closed_seam_gate: OK — the fixture-adapter defaults hold the '
      'interface-lock closed set (${lock.length} keys: '
      '${(lock.keys.toList()..sort()).join(', ')}).',
    );
    return;
  }

  stderr.writeln(
    'fail_closed_seam_gate: FAILED — the fixture-adapter defaults do NOT hold '
    'the vendored interface-lock closed set (gate viii / FR-034):',
  );
  for (final String p in problems) {
    stderr.writeln('  $p');
  }
  exitCode = 1;
}
