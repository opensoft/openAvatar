// Secret-scan gate tests (change `qualify-avatar-live-voice` § 6.4.4).
//
// A secret scanner that has never been shown to catch anything is decoration.
// Every case below plants a SYNTHETIC credential in an isolated scratch tree
// and asserts the tool FAILS on it, then asserts the complements: that the
// contract-declared bounded sentinels pass, that a `SENTINEL_`-shaped string
// which is NOT a declared bounded form still fails (the exemption is
// exact-string, not prefix), that a missing or empty sentinel contract fails
// the scan CLOSED rather than opening it, and that the real repository tree is
// clean.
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
    final Map<String, String> cases = <String, String>{
      'openai-api-key': 'sk-${_body(32)}',
      'anthropic-api-key': 'sk-' 'ant-${_body(24)}',
      'stripe-secret-key': 'sk_' 'live_${_body(24)}',
      'aws-access-key-id': 'AKI' 'A${_body(16)}',
      'github-token': 'ghp' '_${_body(36)}',
      'google-api-key': 'AIz' 'a${_body(35)}',
      'slack-token': 'xox' 'b-${_body(16)}',
      'private-key-pem': '-----BEGIN RSA PRIVATE ' 'KEY-----',
    };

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

    test('a secret-named key assigned a long opaque literal is REJECTED', () {
      final Directory root = _newScratchTree();
      _write(root, 'config/app.yaml',
          'client_secret: "${_body(32, 'B')}"\n');

      final ProcessResult r = _scan(root);

      expect(r.exitCode, isNot(0), reason: _out(r));
      expect(_out(r), contains('assigned-opaque-secret'));
    });

    test('a committed private-key FILE is REJECTED on its name alone', () {
      final Directory root = _newScratchTree();
      _write(root, 'deploy/server.key', 'not even parsed\n');

      final ProcessResult r = _scan(root);

      expect(r.exitCode, isNot(0), reason: _out(r));
      expect(_out(r), contains('credential-material-file'));
      expect(_out(r), contains('deploy/server.key'));
    });

    test('the finding REDACTS the secret body rather than reprinting it', () {
      final Directory root = _newScratchTree();
      final String planted = 'sk-${_body(32, 'Z')}';
      _write(root, 'lib/planted.dart', "const v = '$planted';\n");

      final ProcessResult r = _scan(root);

      expect(r.exitCode, isNot(0), reason: _out(r));
      expect(_out(r), contains('redacted'),
          reason: 'the body is replaced by its length');
      expect(_out(r), isNot(contains(planted)),
          reason: 'a scanner that pastes the key into CI output has leaked it '
              'again');
    });
  });

  group('the exemption is exact-string and contract-driven', () {
    test('a contract-declared bounded sentinel PASSES', () {
      final Directory root = _newScratchTree();
      _write(root, 'fixtures/case.yaml',
          'provider_api_key: "SENTINEL_PROVKEY_${_body(10, '0')}"\n');

      final ProcessResult r = _scan(root);

      expect(r.exitCode, 0, reason: _out(r));
      expect(_out(r), contains('secret_scan: OK'));
      expect(_out(r), contains('1 match(es) exempted'));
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
