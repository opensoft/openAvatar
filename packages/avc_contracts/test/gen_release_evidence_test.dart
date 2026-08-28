// Client-integrity probe tests (change `qualify-avatar-live-voice` § 6.4.4).
//
// RE-08 is the ONE element of the release evidence that must stay BLOCKED until
// a trusted computing base actually exists — scenario RBG-002-S02 makes its
// absence fail release validation rather than annotate it. So the probe that
// decides it is the last place a false positive is acceptable: unblocking on
// prose would let a release proceed with an unestablished TCB, while a false
// negative merely keeps the element blocked until someone records real
// evidence. Only the first is dangerous.
//
// An earlier version grepped the CI workflow's RAW TEXT for `codesign`,
// `signtool` and friends, which a COMMENT or an `echo` would have satisfied.
// These tests plant exactly those two negatives, plus the positives that must
// still register, so the probe cannot regress into text matching.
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

final String _generatorAbs = _resolveToolAbs('gen_release_evidence.dart');

Directory _newScratchTree() {
  final Directory d = Directory.systemTemp.createTempSync('probe_test_');
  addTearDown(() {
    if (d.existsSync()) d.deleteSync(recursive: true);
  });
  return d;
}

void _writeWorkflow(Directory root, String body) {
  final File f = File('${root.path}/.github/workflows/ci.yaml');
  f.parent.createSync(recursive: true);
  f.writeAsStringSync(body);
}

ProcessResult _probe(Directory root) => Process.runSync(
      'dart',
      <String>['run', _generatorAbs, '--probe-client-integrity'],
      workingDirectory: root.path,
      stdoutEncoding: utf8,
      stderrEncoding: utf8,
    );

String _out(ProcessResult r) => '${r.stdout}${r.stderr}';

bool _blocked(ProcessResult r) =>
    _out(r).contains('client_integrity_blocked: true');

void main() {
  group('the signing probe does not fire on prose', () {
    test('a COMMENT naming a signing tool is NOT signing evidence', () {
      final Directory root = _newScratchTree();
      _writeWorkflow(root, '''
name: ci
jobs:
  gates:
    runs-on: ubuntu-24.04
    steps:
      # We do not codesign or notarytool anything yet; signtool is Windows-only
      # and there is no certificate. See RE-08.
      - name: Build
        run: flutter build linux --no-pub
''');

      final ProcessResult r = _probe(root);

      expect(r.exitCode, 0, reason: _out(r));
      expect(_blocked(r), isTrue,
          reason: 'a comment is not a signing step — the workflow is parsed as '
              'YAML, so comments are gone before the search\n${_out(r)}');
      expect(_out(r), contains('desktop_signing_markers: \n'));
    });

    test('an ECHO mentioning a signing tool is NOT signing evidence', () {
      final Directory root = _newScratchTree();
      _writeWorkflow(root, '''
name: ci
jobs:
  gates:
    runs-on: ubuntu-24.04
    steps:
      - name: Explain
        run: |
          echo "codesign is not configured for this repository"
          echo signtool would run here once a certificate exists
''');

      final ProcessResult r = _probe(root);

      expect(r.exitCode, 0, reason: _out(r));
      expect(_blocked(r), isTrue,
          reason: 'the command is `echo`; a tool name inside an argument is '
              'not an invocation\n${_out(r)}');
    });

    test('a signing tool named in a step NAME is NOT signing evidence', () {
      final Directory root = _newScratchTree();
      _writeWorkflow(root, '''
name: ci
jobs:
  gates:
    runs-on: ubuntu-24.04
    steps:
      - name: codesign (not yet implemented)
        run: flutter build linux --no-pub
''');

      final ProcessResult r = _probe(root);

      expect(r.exitCode, 0, reason: _out(r));
      expect(_blocked(r), isTrue, reason: _out(r));
    });
  });

  group('the signing probe does not fire on the morpheme "sign"', () {
    // An earlier version matched the bare substring `sign` anywhere in a
    // `uses:` value, so every one of these read as proof of code signing —
    // unblocking RE-08 on an action that signs nothing.
    for (final MapEntry<String, String> c in <String, String>{
      'design-tokens': 'some-org/design-tokens@v1',
      'assign-reviewer': 'org/assign-reviewer@v2',
      'sign-in (a login action)': 'org/sign-in-action@v1',
      'signal-relay': 'org/signal-relay@v3',
      'designing-system': 'org/designing-system@v1',
    }.entries) {
      test('${c.key} is NOT signing evidence', () {
        final Directory root = _newScratchTree();
        _writeWorkflow(root, '''
name: ci
jobs:
  gates:
    runs-on: ubuntu-24.04
    steps:
      - name: Step
        uses: ${c.value}
''');

        final ProcessResult r = _probe(root);

        expect(r.exitCode, 0, reason: _out(r));
        expect(_blocked(r), isTrue,
            reason: '"${c.value}" contains the morpheme "sign" but signs '
                'nothing; whole-token matching must not treat it as '
                'evidence\n${_out(r)}');
      });
    }

    test('a run: step ECHOING the word "signing" is NOT signing evidence', () {
      final Directory root = _newScratchTree();
      _writeWorkflow(root, '''
name: ci
jobs:
  gates:
    runs-on: ubuntu-24.04
    steps:
      - name: Explain
        run: echo "signing is not configured; no certificate exists"
''');

      final ProcessResult r = _probe(root);

      expect(r.exitCode, 0, reason: _out(r));
      expect(_blocked(r), isTrue, reason: _out(r));
    });
  });

  group('the signing probe fires on real invocation', () {
    test('a `run:` step INVOKING a signing tool IS signing evidence', () {
      final Directory root = _newScratchTree();
      _writeWorkflow(root, '''
name: ci
jobs:
  gates:
    runs-on: macos-latest
    steps:
      - name: Sign
        run: codesign --force --sign "Developer ID" build/app
''');

      final ProcessResult r = _probe(root);

      expect(r.exitCode, 0, reason: _out(r));
      expect(_blocked(r), isFalse, reason: _out(r));
      expect(_out(r), contains('run:codesign'));
    });

    test('a signing tool invoked via sudo or an absolute path counts', () {
      final Directory root = _newScratchTree();
      _writeWorkflow(root, '''
name: ci
jobs:
  gates:
    runs-on: ubuntu-24.04
    steps:
      - name: Sign
        run: sudo /usr/local/bin/osslsigncode sign -in app.exe -out signed.exe
''');

      final ProcessResult r = _probe(root);

      expect(r.exitCode, 0, reason: _out(r));
      expect(_blocked(r), isFalse, reason: _out(r));
      expect(_out(r), contains('osslsigncode'));
    });

    test('a signing tool after && in a compound command counts', () {
      final Directory root = _newScratchTree();
      _writeWorkflow(root, '''
name: ci
jobs:
  gates:
    runs-on: macos-latest
    steps:
      - name: Build and sign
        run: flutter build macos --no-pub && notarytool submit build/app.zip
''');

      final ProcessResult r = _probe(root);

      expect(r.exitCode, 0, reason: _out(r));
      expect(_blocked(r), isFalse, reason: _out(r));
      expect(_out(r), contains('notarytool'));
    });

    test('a `uses:` signing action IS signing evidence', () {
      final Directory root = _newScratchTree();
      _writeWorkflow(root, '''
name: ci
jobs:
  gates:
    runs-on: windows-latest
    steps:
      - name: Sign the bundle
        uses: some-org/code-sign-action@v2
''');

      final ProcessResult r = _probe(root);

      expect(r.exitCode, 0, reason: _out(r));
      expect(_blocked(r), isFalse, reason: _out(r));
      expect(_out(r), contains('uses:'));
    });

    test('a known signing action repo IS signing evidence, by exact match', () {
      final Directory root = _newScratchTree();
      _writeWorkflow(root, '''
name: ci
jobs:
  gates:
    runs-on: macos-latest
    steps:
      - name: Import certs
        uses: apple-actions/import-codesign-certs@v3
''');

      final ProcessResult r = _probe(root);

      expect(r.exitCode, 0, reason: _out(r));
      expect(_blocked(r), isFalse, reason: _out(r));
    });

    test('signing MATERIAL on disk IS signing evidence, with no workflow', () {
      final Directory root = _newScratchTree();
      final File f = File('${root.path}/tool/sign_release.sh');
      f.parent.createSync(recursive: true);
      f.writeAsStringSync('#!/usr/bin/env bash\n');

      final ProcessResult r = _probe(root);

      expect(r.exitCode, 0, reason: _out(r));
      expect(_blocked(r), isFalse, reason: _out(r));
      expect(_out(r), contains('tool/sign_release.sh'));
    });
  });

  group('the web half', () {
    test('a web entrypoint IS deployment evidence', () {
      final Directory root = _newScratchTree();
      final File f = File('${root.path}/packages/app/web/index.html');
      f.parent.createSync(recursive: true);
      f.writeAsStringSync('<!doctype html>\n');

      final ProcessResult r = _probe(root);

      expect(r.exitCode, 0, reason: _out(r));
      expect(_blocked(r), isFalse, reason: _out(r));
      expect(_out(r), contains('packages/app/web'));
    });

    test('an empty tree leaves RE-08 BLOCKED', () {
      final Directory root = _newScratchTree();

      final ProcessResult r = _probe(root);

      expect(r.exitCode, 0, reason: _out(r));
      expect(_blocked(r), isTrue, reason: _out(r));
    });
  });

  group('the real repository', () {
    test('RE-08 is BLOCKED — neither surface has evidence', () {
      // packages/avc_contracts/tool/gen_release_evidence.dart -> repo root.
      final Directory root = File(_generatorAbs).parent.parent.parent.parent;
      expect(File('${root.path}/contract_pin.yaml').existsSync(), isTrue,
          reason: 'resolved the repository root from the tool path');

      final ProcessResult r = _probe(root);

      expect(r.exitCode, 0, reason: _out(r));
      expect(_blocked(r), isTrue,
          reason: 'openAvatar has no code-signing certificate and no web '
              'deployment; if this ever fails, RE-08 has legitimately been '
              'satisfied and the release evidence should say so\n${_out(r)}');
    });
  });
}
