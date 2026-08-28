// Secret-scan gate tests (change `qualify-avatar-live-voice` § 6.4.4).
//
// A secret scanner that has never been shown to catch anything is decoration.
// Every case below plants a SYNTHETIC credential in an isolated scratch tree
// and asserts the tool FAILS on it, then asserts the complements: that the
// contract-declared bounded sentinels pass, that a `SENTINEL_`-shaped string
// which is NOT a declared bounded form still fails, that a SUPERSTRING, a
// PREFIXED form, or a PADDED payload built around a declared sentinel still
// fails, that a missing or empty sentinel contract fails the scan CLOSED
// rather than opening it, and that the real repository tree is clean.
//
// THE EXEMPTION IS PLAIN EQUALITY ON THE CREDENTIAL PAYLOAD. Two weaker shapes
// were tried and both were bypassable, so both have regression tests here: a
// SUBSTRING test waves through anything containing a sentinel, and a TOKEN
// search waves through a payload padded with characters no declared form
// contains. The padded case is built at runtime by the test named for it —
// a secret-named key assigned the bearer sentinel followed by ten equals
// signs, thirty-eight characters of payload, which the token version exempted.
//
// It is NOT written out here as a literal, and that is not squeamishness: the
// first draft of this comment quoted it verbatim, and `gate-secret-scan`
// promptly failed on this file. The scanner was right — a key-shaped string in
// a comment is still a key-shaped string in the tree — and the fix is to
// describe the shape rather than to allowlist the file. That is the same rule
// the runtime-composed planted credentials below follow.
//
// One case per pattern, and a completeness test that asks the SCANNER which
// patterns exist rather than restating the list — so an expression can never
// again ship without a case proving it still fires.
//
// NOTE ON THIS FILE'S OWN TEXT — why there is no allowlist entry for it.
// `determinism_guard.dart` exempts `boundary_check_test.dart` by basename
// because its rejected fixtures embed the forbidden literals as string data,
// and this suite could have claimed the same exemption. It does not. Every
// planted credential is COMPOSED AT RUNTIME from an issuer prefix and a filler
// body, so no key-shaped literal appears in this source and the file is scanned
// in full like any other. An exemption that can be engineered away is one the
// allowlist should not be carrying: the smaller the blind spot, the better the
// gate. None of these values is, or has ever been, a live credential.
//
// Purity: pure Dart driver — file + subprocess I/O only, into the system temp
// dir. The real worktree is never mutated.

import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';

String _resolveToolAbs(String toolFile) {
  final List<String> candidates = <String>[
    'tool/$toolFile', // cwd = packages/avc_contracts
    'packages/avc_contracts/tool/$toolFile', // cwd = repository root
  ];
  for (final String c in candidates) {
    final File f = File(c);
    if (f.existsSync()) return f.absolute.path;
  }
  return File(candidates.first).absolute.path;
}

final String _secretScanAbs = _resolveToolAbs('secret_scan.dart');

/// A filler body of [n] characters. Keeping the body out of the source literal
/// is what lets this file be scanned rather than exempted.
String _body(int n, [String c = 'A']) => c * n;

/// Populated by the planted-credential group, consumed by the completeness
/// test. Kept as state rather than a constant so the two can never disagree
/// about what was actually exercised.
Set<String> plantedPatternIds = <String>{};

/// The vendored contract path the tool reads its permitted forms from, relative
/// to the scan root — mirrored into each scratch tree.
const String _sentinelsRel =
    'packages/avc_contracts/assets/contract-v1.7/contracts/avatar-client/'
    'redaction/sentinels.yaml';

/// A minimal stand-in for the vendored contract, carrying the two bounded forms
/// these tests exercise. The real scan reads the real digest-pinned file; this
/// keeps the scratch trees small and each case readable.
final String _sentinelsYaml = '''
schema_version: 1
kind: avatar-client-redaction-sentinels
sentinels:
  - id: fake_bearer_token
    bounded_form: "SENTINEL_BEARER_${_body(12, '0')}"
    max_len: 32
    represents: credential
  - id: fake_provider_key
    bounded_form: "SENTINEL_PROVKEY_${_body(10, '0')}"
    max_len: 32
    represents: credential
''';

Directory _newScratchTree({bool withSentinels = true}) {
  final Directory d = Directory.systemTemp.createTempSync('secret_scan_test_');
  addTearDown(() {
    if (d.existsSync()) d.deleteSync(recursive: true);
  });
  if (withSentinels) {
    _write(d, _sentinelsRel, _sentinelsYaml);
  }
  return d;
}

void _write(Directory root, String relPath, String contents) {
  final File f = File('${root.path}/$relPath');
  f.parent.createSync(recursive: true);
  f.writeAsStringSync(contents);
}

/// `stdoutEncoding`/`stderrEncoding` are pinned to UTF-8 DELIBERATELY. Without
/// them `Process.runSync` decodes through the host's console code page, and on
/// the Windows CI leg that turns the tool's em-dash into mojibake — so a green
/// scan reads as a failed assertion. Pinning the encoding makes the decode
/// identical on all three legs and keeps the assertions about the tool's
/// output rather than about the runner's locale.
ProcessResult _scan(Directory root) => Process.runSync(
      'dart',
      <String>['run', _secretScanAbs],
      workingDirectory: root.path,
      stdoutEncoding: utf8,
      stderrEncoding: utf8,
    );

String _out(ProcessResult r) => '${r.stdout}${r.stderr}';

void main() {
  group('the gate catches a planted credential', () {
    // pattern id -> the synthetic literal planted for it, composed at runtime.
    // EVERY id in the scanner's table must appear here; the completeness test
    // at the bottom of this file fails if one is ever added without a case.
    final Map<String, String> cases = <String, String>{
      'openai-api-key': 'sk-${_body(32)}',
      'anthropic-api-key': 'sk-' 'ant-${_body(24)}',
      'stripe-secret-key': 'sk_' 'live_${_body(24)}',
      'aws-access-key-id': 'AKI' 'A${_body(16)}',
      'github-token': 'ghp' '_${_body(36)}',
      'github-fine-grained-pat': 'github' '_pat_${_body(62)}',
      'google-api-key': 'AIz' 'a${_body(35)}',
      'slack-token': 'xox' 'b-${_body(16)}',
      'azure-storage-key': 'Account' 'Key=${_body(44)}',
      'private-key-pem': '-----BEGIN RSA PRIVATE ' 'KEY-----',
      'json-web-token': 'eyJ' '${_body(20)}.eyJ${_body(20)}.${_body(20)}',
      'basic-auth-url': 'https:' '//user:${_body(16)}@example.invalid',
      'assigned-opaque-secret': 'client_secret: ' '"${_body(32, 'B')}"',
    };

    /// Shared with the completeness test below.
    plantedPatternIds = cases.keys.toSet();

    cases.forEach((String patternId, String planted) {
      test('$patternId is REJECTED', () {
        final Directory root = _newScratchTree();
        _write(root, 'lib/planted.dart', "const v = '$planted';\n");

        final ProcessResult r = _scan(root);

        expect(r.exitCode, isNot(0),
            reason: 'a planted $patternId must fail the scan\n${_out(r)}');
        expect(_out(r), contains('secret_scan: FAIL'));
        expect(_out(r), contains(patternId),
            reason: 'the finding names the pattern that fired');
        expect(_out(r), contains('lib/planted.dart'),
            reason: 'the finding names the offending file');
      });
    });

    test('a committed private-key FILE is REJECTED on its name alone', () {
      final Directory root = _newScratchTree();
      _write(root, 'deploy/server.key', 'not even parsed\n');

      final ProcessResult r = _scan(root);

      expect(r.exitCode, isNot(0), reason: _out(r));
      expect(_out(r), contains('credential-material-file'));
      expect(_out(r), contains('deploy/server.key'));
    });

    test('the finding reproduces NOT ONE CHARACTER of the match', () {
      // The payload is built from a marker character that appears nowhere else
      // in the tool's output — not in the pattern ids, not in the planted path,
      // not in the failure message — so "zero characters leaked" is a single
      // exact assertion rather than a guess about which prefix survived.
      final Directory root = _newScratchTree();
      final String planted = 'sk-${_body(32, 'Q')}';
      _write(root, 'lib/planted.dart', "const v = '$planted';\n");

      final ProcessResult r = _scan(root);

      expect(r.exitCode, isNot(0), reason: _out(r));
      expect(_out(r), contains('redacted'),
          reason: 'the match is replaced by its length');
      expect(_out(r), isNot(contains(planted)));
      expect(_out(r), isNot(contains('Q')),
          reason: 'NOT ONE character of the match may reach the log. An '
              'earlier version kept the first eight — which for a key-name-'
              'anchored pattern slid straight into the credential body, and '
              'which even at best pasted eight characters of a live secret '
              'into CI logs and into this repository own release evidence\n'
              '${_out(r)}');
      expect(_out(r), contains('openai-api-key'),
          reason: 'the pattern id still says what fired');
      expect(_out(r), contains('lib/planted.dart'),
          reason: 'path:line still says where to look');
    });
  });

  group('the exemption is payload-equality and contract-driven', () {
    test('a contract-declared bounded sentinel PASSES', () {
      final Directory root = _newScratchTree();
      _write(root, 'fixtures/case.yaml',
          'provider_api_key: "SENTINEL_PROVKEY_${_body(10, '0')}"\n');

      final ProcessResult r = _scan(root);

      expect(r.exitCode, 0, reason: _out(r));
      expect(_out(r), contains('secret_scan: OK'));
      expect(_out(r), contains('1 match(es) exempted'));
    });

    test('a declared form as a URL credential PAYLOAD stays exempt', () {
      // `basic-auth-url` matches wider than the credential, so its group 1 is
      // compared: the payload here IS a declared form, and a fixture showing a
      // bounded sentinel in a URL is exactly what the contract permits.
      final Directory root = _newScratchTree();
      _write(root, 'fixtures/case.yaml',
          'url: "https://user:SENTINEL_BEARER_${_body(12, '0')}@example.invalid"\n');

      final ProcessResult r = _scan(root);

      expect(r.exitCode, 0, reason: _out(r));
      expect(_out(r), contains('secret_scan: OK'));
    });

    test('a SUPERSTRING of a declared bounded form is REJECTED', () {
      final Directory root = _newScratchTree();
      // The declared form with extra characters appended. A substring-based
      // exemption would wave this through — which is exactly how a real
      // credential could be smuggled past the mechanism meant to BOUND the
      // exemption, by building it out of a sentinel.
      _write(root, 'fixtures/case.yaml',
          'provider_api_key: "SENTINEL_PROVKEY_${_body(10, '0')}EXTRA"\n');

      final ProcessResult r = _scan(root);

      expect(r.exitCode, isNot(0),
          reason: 'exemption is EXACT-TOKEN: a superstring of a declared form '
              'is not a declared form\n${_out(r)}');
      expect(_out(r), contains('assigned-opaque-secret'));
    });

    test('a PREFIXED declared bounded form is REJECTED', () {
      final Directory root = _newScratchTree();
      _write(root, 'fixtures/case.yaml',
          'provider_api_key: "LEADING_SENTINEL_PROVKEY_${_body(10, '0')}"\n');

      final ProcessResult r = _scan(root);

      expect(r.exitCode, isNot(0),
          reason: 'prepending to a sentinel must not exempt it either\n'
              '${_out(r)}');
      expect(_out(r), contains('assigned-opaque-secret'));
    });

    test('a PADDED payload whose token contains a declared form is REJECTED',
        () {
      // THE REGRESSION THAT MATTERS. An earlier fix compared TOKENS of the
      // match rather than the credential payload, splitting on characters
      // absent from the declared forms. `=` is absent from every form, so this
      // 38-character payload split around its padding, yielded a run equal to
      // `SENTINEL_BEARER_000000000000`, and was EXEMPTED — a real credential
      // waved through by the mechanism meant to bound the exemption.
      final Directory root = _newScratchTree();
      _write(root, 'config/app.yaml',
          'api_key: "SENTINEL_BEARER_${_body(12, '0')}${_body(10, '=')}"\n');

      final ProcessResult r = _scan(root);

      expect(r.exitCode, isNot(0),
          reason: 'the PAYLOAD is the declared form plus ten "=" characters, '
              'so it is not a declared form\n${_out(r)}');
      expect(_out(r), contains('assigned-opaque-secret'));
    });

    test('a declared form padded with "/" and "+" is REJECTED', () {
      // The same shape through the other characters the payload class allows
      // but no sentinel contains.
      final Directory root = _newScratchTree();
      _write(root, 'config/app.yaml',
          'client_secret: "SENTINEL_BEARER_${_body(12, '0')}${_body(6, '/')}'
          '${_body(6, '+')}"\n');

      final ProcessResult r = _scan(root);

      expect(r.exitCode, isNot(0), reason: _out(r));
      expect(_out(r), contains('assigned-opaque-secret'));
    });

    test('a key-shaped match merely CONTAINING a declared form is REJECTED',
        () {
      // Whole-match comparison for a narrow pattern: `openai-api-key` matches
      // the credential itself, so the payload is `sk-SENTINEL_…`, not the
      // sentinel it contains.
      final Directory root = _newScratchTree();
      _write(root, 'lib/planted.dart',
          "const v = 'sk-SENTINEL_PROVKEY_${_body(10, '0')}';\n");

      final ProcessResult r = _scan(root);

      expect(r.exitCode, isNot(0), reason: _out(r));
      expect(_out(r), contains('openai-api-key'));
    });

    test('a SENTINEL_-shaped string that is NOT a declared form is REJECTED',
        () {
      final Directory root = _newScratchTree();
      // The same reserved prefix, but no such `bounded_form` in the contract.
      _write(root, 'fixtures/case.yaml',
          'api_key: "SENTINEL_UNDECLARED_${_body(14, '0')}"\n');

      final ProcessResult r = _scan(root);

      expect(r.exitCode, isNot(0),
          reason: 'the exemption is EXACT-STRING membership in the contract, '
              'never a prefix rule — widening it must mean moving a pinned '
              'digest, not inventing a sentinel name\n${_out(r)}');
      expect(_out(r), contains('assigned-opaque-secret'));
    });

    test('a MISSING sentinel contract fails the scan CLOSED', () {
      final Directory root = _newScratchTree(withSentinels: false);
      _write(root, 'lib/harmless.dart', 'const v = 1;\n');

      final ProcessResult r = _scan(root);

      expect(r.exitCode, isNot(0),
          reason: 'without the contract the scan cannot say which stand-ins '
              'are legitimate, so it must refuse to run rather than pass a '
              'tree it never properly judged\n${_out(r)}');
      expect(_out(r), contains('sentinel contract is missing'));
    });

    test('an EMPTY sentinel list fails the scan CLOSED', () {
      final Directory root = _newScratchTree(withSentinels: false);
      _write(
        root,
        _sentinelsRel,
        'schema_version: 1\nkind: avatar-client-redaction-sentinels\n'
        'sentinels: []\n',
      );

      final ProcessResult r = _scan(root);

      expect(r.exitCode, isNot(0), reason: _out(r));
      expect(_out(r), contains('Refusing to run with an empty exemption set'));
    });
  });

  group('the allowlist is a path, not a name', () {
    test('a same-basename file at ANOTHER path is still scanned', () {
      // The real exemption is `packages/avc_contracts/test/boundary_check_test.dart`.
      // A file with the same NAME somewhere else must not inherit it, or naming
      // a file becomes a way to hide a secret in it.
      final Directory root = _newScratchTree();
      _write(root, 'tools/vendor/boundary_check_test.dart',
          "const v = 'sk-${_body(32)}';\n");

      final ProcessResult r = _scan(root);

      expect(r.exitCode, isNot(0),
          reason: 'a basename allowlist would have skipped this file\n'
              '${_out(r)}');
      expect(_out(r), contains('tools/vendor/boundary_check_test.dart'));
      expect(_out(r), contains('openai-api-key'));
    });

    test('a same-basename copy of the SCANNER is still scanned', () {
      final Directory root = _newScratchTree();
      // NOTE: inside this double-quoted Dart string the adjacent-literal trick
      // used in the cases map does NOT apply — it would land a literal space in
      // the planted file. The interpolation immediately after `ghp_` is what
      // keeps this source from matching its own pattern.
      _write(root, 'vendor/secret_scan.dart',
          "const v = 'ghp_${_body(36)}';\n");

      final ProcessResult r = _scan(root);

      expect(r.exitCode, isNot(0), reason: _out(r));
      expect(_out(r), contains('vendor/secret_scan.dart'));
    });
  });

  group('every match on a line is judged', () {
    test('a real key AFTER an exempt sentinel on the same line is a FINDING',
        () {
      // With `firstMatch`, the exempt sentinel matched first and hid every
      // later match of the same pattern — so appending a real credential to a
      // legitimate fixture line was enough to be skipped entirely.
      final Directory root = _newScratchTree();
      _write(
        root,
        'fixtures/case.yaml',
        'api_key: "SENTINEL_PROVKEY_${_body(10, '0')}", '
        'password: "${_body(32, 'C')}"\n',
      );

      final ProcessResult r = _scan(root);

      expect(r.exitCode, isNot(0),
          reason: 'the second match on the line is a real payload and must be '
              'reported even though the first was exempt\n${_out(r)}');
      expect(_out(r), contains('assigned-opaque-secret'));
    });

    test('two distinct real keys on one line are BOTH reported', () {
      final Directory root = _newScratchTree();
      _write(root, 'lib/planted.dart',
          "const v = 'sk-${_body(32)} sk-${_body(30, 'D')}';\n");

      final ProcessResult r = _scan(root);

      expect(r.exitCode, isNot(0), reason: _out(r));
      expect(_out(r), contains('secret_scan: FAIL — 2 finding(s)'),
          reason: 'allMatches reports each match, not just the first\n'
              '${_out(r)}');
    });
  });

  group('the suite covers the whole table', () {
    test('every pattern in the scanner has a planted case', () {
      // The scanner is the authority on what patterns exist; this test asks it
      // rather than restating the list. Adding a pattern without a planted case
      // now fails here instead of quietly shipping an untested expression —
      // which is how `github-fine-grained-pat`, `azure-storage-key`,
      // `json-web-token` and `basic-auth-url` went unexercised in the first
      // version of this suite.
      final ProcessResult r = Process.runSync(
        'dart',
        <String>['run', _secretScanAbs, '--pattern-manifest'],
        stdoutEncoding: utf8,
        stderrEncoding: utf8,
      );
      expect(r.exitCode, 0, reason: _out(r));

      final List<String> lines = const LineSplitter()
          .convert(r.stdout as String)
          .where((String l) => l.trim().isNotEmpty)
          .toList();
      // First line is the pattern-set digest; the rest are `id<TAB>description`.
      final Set<String> declared = lines
          .skip(1)
          .where((String l) => l.contains('\t'))
          .map((String l) => l.split('\t').first)
          .toSet();

      expect(declared, isNotEmpty, reason: 'the manifest listed no patterns');
      expect(plantedPatternIds, isNotEmpty,
          reason: 'the planted-credential group must run before this test');
      expect(declared.difference(plantedPatternIds), isEmpty,
          reason: 'these scanner patterns have NO planted case, so nothing '
              'proves they still fire');
      expect(plantedPatternIds.difference(declared), isEmpty,
          reason: 'these planted cases name patterns the scanner no longer '
              'declares');
    });
  });

  group('the real repository', () {
    test('scans clean — 0 findings', () {
      // packages/avc_contracts/tool/secret_scan.dart -> repository root.
      final Directory root =
          File(_secretScanAbs).parent.parent.parent.parent;
      expect(File('${root.path}/contract_pin.yaml').existsSync(), isTrue,
          reason: 'resolved the repository root from the tool path');

      final ProcessResult r = _scan(root);

      expect(r.exitCode, 0, reason: _out(r));
      expect(_out(r), contains('secret_scan: OK — 0 finding(s)'));
    });
  });
}
