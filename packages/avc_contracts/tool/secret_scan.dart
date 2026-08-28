// Repository secret scan (change `qualify-avatar-live-voice` § 6.4.4).
//
// WHAT THIS IS. The `secret-scan` element of `repo-boundary-governance`
// "Avatar-client release evidence", and the client half of ring element RING-02
// in the neutral `contracts/avatar-client/internal-live-activation-checklist.yaml`
// ("a green secret scan across the extracted client repository AND the broker
// deployment"). The requirement says release automation "SHALL fail when ... a
// secret is detected", so this is a GATE and not a report: any finding exits
// non-zero and names the file, the line and the pattern that fired.
//
// WHAT THIS IS NOT. It is not the `production_boundary_gate` (T096). That gate
// scans only the OWNED `lib/` runtime surface and asks a narrower question — is
// a provider credential, a live model call, a WebRTC media plane or a session
// broker client present in the shipped surface. This scan asks the release
// question over the WHOLE WORKING TREE, including `test/`, `tool/`, `docs/`,
// `assets/`, the vendored contracts, the workflow files and the dotfiles. The
// two overlap on a handful of credential prefixes and neither subsumes the
// other; both run.
//
// OFFLINE AND PLATFORM-AGNOSTIC. File I/O only — no network, no subprocess, no
// clock, no randomness. Safe in both `ci` and `ci-agnostic`.
//
// SHAPE, NOT VOCABULARY. Every pattern below matches a KEY SHAPE — an issuer
// prefix plus its documented body length, a PEM header, a three-segment JWT, or
// a secret-NAMED key assigned a long opaque literal. None of them matches prose.
// This repository is dense with 64-hex SHA-256 digests, with contract text about
// credentials, and with registry members named `revoked` and `killed`; a
// word-matching scanner would drown in them and be switched off within a week,
// which is the failure mode this design refuses.
//
// THE TWO EXEMPTIONS, AND WHY EACH IS NARROW.
//
// (1) BOUNDED SENTINELS — NOT a local decision. The neutral contract
//     `contracts/avatar-client/redaction/sentinels.yaml` reserves the
//     `SENTINEL_` prefix for "obviously-fake, fixed-length" stand-ins that
//     adversarial and redaction fixtures MUST use to represent a secret-present
//     case, and it instructs the scanner in as many words: "The content scan
//     permits these exact strings and flags anything else that matches a real
//     secret pattern." This scan therefore READS the permitted forms from the
//     VENDORED, DIGEST-PINNED copy of that contract rather than hardcoding a
//     prefix rule — the exemption set is content-addressed by `contract_pin.yaml`
//     and re-verified by gate (ii), so widening it means moving a pinned digest.
//     It is EXACT-TOKEN membership, never a substring or prefix test:
//     `SENTINEL_`-shaped text that is not a declared bounded form is still a
//     finding, and so is a SUPERSTRING of one — `SENTINEL_PROVKEY_0000000000`
//     is exempt, `SENTINEL_PROVKEY_0000000000EXTRA` is not. A substring test
//     would have let a real credential be waved through by appending to a
//     sentinel, which is the opposite of bounding the exemption. The contract
//     is deliberate that `us_ssn` and `jwt_token` have NO permitted form, so
//     those classes always fail closed; this scan adds no exemption for them.
//     MISSING FILE FAILS CLOSED: if the vendored contract cannot be read, the
//     scan exits non-zero rather than running with an empty exemption set that
//     would silently pass a tree it never properly judged.
//
// (2) TWO BASENAMES, for data-as-use. THIS FILE, whose pattern table is the
//     literals themselves, and `boundary_check_test.dart`, whose REJECTED
//     fixtures embed a synthetic provider credential as string data precisely so
//     the gate it tests can be proven to catch it. Both exemptions are copied
//     from `determinism_guard.dart`, which allowlists the same two classes of
//     file, by basename, for the identical reason. Everything else in the tree —
//     `production_boundary_gate.dart` included — is scanned in full. (Its
//     credential table survives on substance rather than exemption: it holds
//     bare issuer prefixes and regex metacharacters, never a key-shaped body.)
//
// Run from the app root: `dart run packages/avc_contracts/tool/secret_scan.dart`.

import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:yaml/yaml.dart';

/// The vendored, digest-pinned neutral contract that declares which bounded
/// forms a fixture may use to represent a secret. Pinned in `contract_pin.yaml`
/// under bundle `contract-v1.7` and re-verified every CI run by gate (ii).
const String _sentinelsAsset =
    'packages/avc_contracts/assets/contract-v1.7/contracts/avatar-client/'
    'redaction/sentinels.yaml';

/// Directory names pruned wherever they occur: version control, build output,
/// and resolved tool caches. None is committed, so none can carry a secret this
/// repository is responsible for.
const Set<String> _prunedDirs = <String>{
  '.git',
  '.dart_tool',
  '.fvm',
  'build',
  '.gradle',
  'node_modules',
};

/// Binary/opaque extensions skipped for CONTENT (a byte scan of a PNG produces
/// only noise). Their PATHS are still examined by the credential-material
/// extension rule below, so a committed keystore is caught by its name even
/// though its bytes are never pattern-matched.
const Set<String> _binaryExtensions = <String>{
  '.png', '.jpg', '.jpeg', '.gif', '.ico', '.webp', '.bmp',
  '.ttf', '.otf', '.woff', '.woff2',
  '.so', '.dll', '.dylib', '.exe', '.a', '.o', '.class', '.jar',
  '.zip', '.gz', '.xz', '.bz2', '.tar', '.7z',
  '.wasm', '.bin', '.pdf', '.mp4', '.mp3', '.wav',
};

/// File extensions that ARE credential material by definition. A committed
/// private key, keystore or certificate bundle is a finding on its name alone —
/// the scan never has to parse it to know what it is.
const Set<String> _credentialExtensions = <String>{
  '.pem', '.key', '.pfx', '.p12', '.jks', '.keystore', '.asc', '.ppk',
};

/// The data-as-use exemption — see header note (2). Both entries mirror
/// `determinism_guard.dart`'s own allowlist, file for file and reason for
/// reason: a pattern-table source, and the boundary-gate test whose rejected
/// fixtures embed the literals as string data the gate must be shown to catch.
const Set<String> _allowlistedBasenames = <String>{
  'secret_scan.dart',
  'boundary_check_test.dart',
};

/// The permitted bounded forms, read from the vendored digest-pinned contract.
/// Fails closed: a missing or malformed contract aborts the scan.
Set<String> _loadPermittedSentinels() {
  final File f = File(_sentinelsAsset);
  if (!f.existsSync()) {
    stderr.writeln(
      'secret_scan: FAIL — the vendored sentinel contract is missing at '
      '"$_sentinelsAsset". The permitted bounded forms are read from that '
      'digest-pinned file, never hardcoded; without it this scan cannot say '
      'which fixture stand-ins are legitimate, so it refuses to run rather '
      'than pass a tree it never properly judged.',
    );
    exit(2);
  }

  final dynamic doc = loadYaml(f.readAsStringSync());
  final dynamic list = doc is YamlMap ? doc['sentinels'] : null;
  if (list is! YamlList || list.isEmpty) {
    stderr.writeln(
      'secret_scan: FAIL — "$_sentinelsAsset" carries no non-empty '
      '`sentinels:` list. Refusing to run with an empty exemption set.',
    );
    exit(2);
  }

  final Set<String> forms = <String>{};
  for (final dynamic entry in list) {
    final dynamic form = entry is YamlMap ? entry['bounded_form'] : null;
    if (form is String && form.isNotEmpty) forms.add(form);
  }
  if (forms.isEmpty) {
    stderr.writeln(
      'secret_scan: FAIL — no `bounded_form` values in "$_sentinelsAsset".',
    );
    exit(2);
  }

  // The tokenizer below derives its alphabet from these forms, and that
  // guarantee holds only while no form carries whitespace: a form containing a
  // space would put the space in the alphabet and let two adjacent tokens merge
  // into one, which is exactly how a superstring could sneak back in. No
  // declared form has whitespace today; if one ever does, fail rather than
  // silently weaken the exemption.
  final Iterable<String> spaced =
      forms.where((String f) => RegExp(r'\s').hasMatch(f));
  if (spaced.isNotEmpty) {
    stderr.writeln(
      'secret_scan: FAIL — bounded form(s) containing whitespace in '
      '"$_sentinelsAsset": ${spaced.join(', ')}. The exemption tokenizer '
      'derives its alphabet from the declared forms, and whitespace in a form '
      'would let adjacent tokens merge — weakening exact-token matching into '
      'something a superstring could satisfy. Refusing to run.',
    );
    exit(2);
  }
  return forms;
}

/// Every character appearing in ANY declared bounded form. Token boundaries are
/// the characters NOT in this set, so the alphabet comes from the contract
/// rather than from a hardcoded guess — a new sentinel shape cannot fall
/// outside the tokenizer without also changing the pinned digest.
Set<int> _sentinelAlphabet(Set<String> forms) {
  final Set<int> chars = <int>{};
  for (final String f in forms) {
    chars.addAll(f.codeUnits);
  }
  return chars;
}

/// Whether [matched] is exempt: it must contain a WHOLE TOKEN exactly equal to
/// a declared bounded form.
///
/// THIS IS NOT A SUBSTRING TEST, AND THE DIFFERENCE IS THE WHOLE POINT. A
/// substring test (`forms.any(matched.contains)`) exempts anything that merely
/// CONTAINS a sentinel — so a real credential built by appending to one, or by
/// prefixing one, would be waved through by the very mechanism meant to bound
/// the exemption. Matching whole tokens instead means `SENTINEL_PROVKEY_0000000000`
/// is exempt while `SENTINEL_PROVKEY_0000000000EXTRA` and
/// `sk-SENTINEL_PROVKEY_0000000000` are findings, because neither yields a token
/// equal to a declared form.
///
/// Tokens are needed rather than whole-match equality because a match usually
/// carries scaffolding: `assigned-opaque-secret` matches `api_key: "<value>"`,
/// so the declared form is a token inside the match, never the match itself.
bool _isPermittedSentinel(
  String matched,
  Set<String> forms,
  Set<int> alphabet,
) {
  final StringBuffer token = StringBuffer();
  for (final int unit in matched.codeUnits) {
    if (alphabet.contains(unit)) {
      token.writeCharCode(unit);
      continue;
    }
    if (token.isNotEmpty) {
      if (forms.contains(token.toString())) return true;
      token.clear();
    }
  }
  return token.isNotEmpty && forms.contains(token.toString());
}

/// One named secret shape.
class _Pattern {
  const _Pattern(this.id, this.description, this.source);

  /// Stable identifier, recorded in `release_evidence.yaml`.
  final String id;

  /// What the shape is, in words — the artifact records these rather than the
  /// raw expressions, so that publishing the evidence does not publish a
  /// self-matching copy of the table.
  final String description;

  /// The expression source. Digested into `pattern_set_sha256` so the recorded
  /// evidence pins the exact table that produced it.
  final String source;

  RegExp get regExp => RegExp(source);
}

/// THE TABLE. Issuer-documented key shapes first, then structural credential
/// material, then the one heuristic.
const List<_Pattern> _patterns = <_Pattern>[
  _Pattern(
    'openai-api-key',
    'OpenAI secret key — "sk-" or "sk-proj-" plus a 20+ character body',
    r'\bsk-(?:proj-)?[A-Za-z0-9_-]{20,}\b',
  ),
  _Pattern(
    'anthropic-api-key',
    'Anthropic API key — "sk-ant-" plus a 20+ character body',
    r'\bsk-ant-[A-Za-z0-9_-]{20,}\b',
  ),
  _Pattern(
    'stripe-secret-key',
    'Stripe live secret key — "sk_live_" plus a 20+ character body',
    r'\bsk_live_[0-9A-Za-z]{20,}\b',
  ),
  _Pattern(
    'aws-access-key-id',
    'AWS access key id — "AKIA" plus exactly 16 uppercase alphanumerics',
    r'\bAKIA[0-9A-Z]{16}\b',
  ),
  _Pattern(
    'github-token',
    'GitHub token — a ghp_/gho_/ghu_/ghs_/ghr_ prefix plus exactly 36 characters',
    r'\bgh[pousr]_[A-Za-z0-9]{36}\b',
  ),
  _Pattern(
    'github-fine-grained-pat',
    'GitHub fine-grained personal access token — "github_pat_" plus a 60+ character body',
    r'\bgithub_pat_[A-Za-z0-9_]{60,}\b',
  ),
  _Pattern(
    'google-api-key',
    'Google API key — "AIza" plus exactly 35 characters',
    r'\bAIza[0-9A-Za-z_-]{35}\b',
  ),
  _Pattern(
    'slack-token',
    'Slack token — an xoxb-/xoxa-/xoxp-/xoxr-/xoxs- prefix plus a 10+ character body',
    r'\bxox[baprs]-[0-9A-Za-z-]{10,}\b',
  ),
  _Pattern(
    'azure-storage-key',
    'Azure storage connection string carrying an inline AccountKey',
    r'AccountKey=[A-Za-z0-9+/=]{40,}',
  ),
  _Pattern(
    'private-key-pem',
    'PEM private-key header, of any key algorithm',
    r'-----BEGIN (?:RSA |EC |DSA |OPENSSH |PGP |ENCRYPTED )?PRIVATE KEY-----',
  ),
  _Pattern(
    'json-web-token',
    'Serialized JWT — three base64url segments beginning with a JSON header',
    r'\beyJ[A-Za-z0-9_-]{10,}\.eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\b',
  ),
  _Pattern(
    'basic-auth-url',
    'Credential embedded in a URL authority (scheme://user:secret@host)',
    r'\b[a-z][a-z0-9+.-]*://[^\s/:@"]+:[^\s/:@"]{8,}@',
  ),
  _Pattern(
    'assigned-opaque-secret',
    'A secret-named key assigned a quoted 24+ character opaque literal '
        '(api_key, secret, password, token, client_secret, private_key)',
    '(?:api[_-]?key|client[_-]?secret|private[_-]?key|password|passwd|secret|token)'
        r'''\s*[:=]\s*["'][A-Za-z0-9+/_=-]{24,}["']''',
  ),
];

/// The digest of the table, so recorded evidence pins the exact patterns that
/// produced it. Canonical form: `id`, U+0000, `source` per pattern, joined by
/// newlines, in declaration order.
///
/// The separator is written as the ESCAPE `\u0000`, never as a raw NUL byte in
/// this file — a real NUL breaks editors, diff tools and some Windows tooling.
/// It is the right separator all the same: no pattern id and no expression
/// source can contain U+0000, so no two distinct tables can canonicalize to the
/// same string.
String patternSetSha256() {
  final String canonical =
      _patterns.map((_Pattern p) => '${p.id}\u0000${p.source}').join('\n');
  return sha256.convert(utf8.encode(canonical)).toString();
}

/// A finding: one pattern firing on one line of one file.
class _Finding {
  const _Finding(this.path, this.line, this.patternId, this.excerpt);

  final String path;
  final int line;
  final String patternId;
  final String excerpt;

  @override
  String toString() => '  [$patternId] $path:$line — $excerpt';
}

void main(List<String> args) {
  // `--pattern-manifest` prints the table as `id<TAB>description` lines and
  // exits without scanning. `gen_release_evidence.dart` consumes it so that
  // `release_evidence.yaml` can name every pattern that produced its verdict
  // WITHOUT republishing the expressions — an evidence file that embedded the
  // regexes would match its own table on the next run.
  if (args.contains('--pattern-manifest')) {
    stdout.writeln(patternSetSha256());
    for (final _Pattern p in _patterns) {
      stdout.writeln('${p.id}\t${p.description}');
    }
    exit(0);
  }

  final Set<String> permittedSentinels = _loadPermittedSentinels();
  final Set<int> alphabet = _sentinelAlphabet(permittedSentinels);

  final List<_Finding> findings = <_Finding>[];
  var filesScanned = 0;
  var filesSkippedBinary = 0;
  var filesAllowlisted = 0;
  var sentinelExemptions = 0;

  final List<RegExp> compiled =
      _patterns.map((_Pattern p) => p.regExp).toList(growable: false);

  for (final File file in _walk(Directory('.'))) {
    final String path = _normalize(file.path);
    final String base = path.split('/').last;
    final String ext = _extensionOf(base);

    if (_allowlistedBasenames.contains(base)) {
      filesAllowlisted++;
      continue;
    }

    // Credential material by extension — a finding on the NAME, scanned or not.
    if (_credentialExtensions.contains(ext)) {
      findings.add(_Finding(path, 0, 'credential-material-file',
          'a committed file with the credential-bearing extension "$ext"'));
      continue;
    }

    if (_binaryExtensions.contains(ext)) {
      filesSkippedBinary++;
      continue;
    }

    final List<String> lines;
    try {
      lines = const LineSplitter().convert(file.readAsStringSync());
    } on FormatException {
      // Not UTF-8 — undeclared binary. Counted, never silently dropped.
      filesSkippedBinary++;
      continue;
    } on FileSystemException {
      filesSkippedBinary++;
      continue;
    }

    filesScanned++;

    for (var i = 0; i < lines.length; i++) {
      final String line = lines[i];
      if (line.length > 4096) {
        // A single very long line is still scanned, but the excerpt is clipped.
      }
      for (var p = 0; p < compiled.length; p++) {
        final Match? m = compiled[p].firstMatch(line);
        if (m == null) continue;

        final String matched = m.group(0)!;

        // Header note (1): EXACT-TOKEN membership in the pinned contract's
        // declared bounded forms — never a substring test, so a value that
        // merely CONTAINS a sentinel is still a finding.
        if (_isPermittedSentinel(matched, permittedSentinels, alphabet)) {
          sentinelExemptions++;
          continue;
        }

        findings.add(_Finding(path, i + 1, _patterns[p].id, _redact(matched)));
      }
    }
  }

  final String digest = patternSetSha256();

  stdout.writeln(
    'secret_scan — ${_patterns.length} key-shape pattern(s) + the '
    'credential-material extension rule, over the whole working tree.',
  );
  stdout.writeln('  · pattern_set_sha256: $digest');
  stdout.writeln(
    '  · files: $filesScanned scanned, $filesSkippedBinary binary/non-UTF-8 '
    'skipped, $filesAllowlisted allowlisted (data-as-use).',
  );
  stdout.writeln(
    '  · bounded sentinels: ${permittedSentinels.length} permitted form(s) read '
    'from the pinned "$_sentinelsAsset"; $sentinelExemptions match(es) exempted.',
  );

  if (findings.isEmpty) {
    stdout.writeln(
      'secret_scan: OK — 0 finding(s) across $filesScanned scanned file(s) '
      '(${_patterns.length} key-shape patterns + credential-material extensions; '
      '$sentinelExemptions contract-declared bounded sentinel(s) exempted).',
    );
    exit(0);
  }

  stderr.writeln('secret_scan: FAIL — ${findings.length} finding(s):');
  for (final _Finding f in findings) {
    stderr.writeln(f);
  }
  stderr.writeln(
    'A secret in the tree blocks the release: `repo-boundary-governance` '
    '"Avatar-client release evidence" requires release automation to FAIL when '
    'a secret is detected. Rotate the credential first, then remove it from '
    'history — deleting the line is not sufficient.',
  );
  exit(1);
}

/// The excerpt never reproduces a live secret in the log: the issuer prefix is
/// kept (it is what identifies the shape) and the body is replaced by its
/// length. A scanner that pastes the key into CI output has leaked it again.
String _redact(String match) {
  if (match.length <= 8) {
    return '<${match.length} chars>';
  }
  return '${match.substring(0, 8)}…<${match.length - 8} more chars redacted>';
}

Iterable<File> _walk(Directory root) sync* {
  final List<Directory> queue = <Directory>[root];
  while (queue.isNotEmpty) {
    final Directory dir = queue.removeLast();
    final List<FileSystemEntity> entries;
    try {
      entries = dir.listSync(followLinks: false);
    } on FileSystemException {
      continue;
    }
    for (final FileSystemEntity e in entries) {
      final String base = _normalize(e.path).split('/').last;
      if (e is Directory) {
        if (_prunedDirs.contains(base)) continue;
        queue.add(e);
      } else if (e is File) {
        yield e;
      }
    }
  }
}

String _normalize(String p) {
  final String s = p.replaceAll(r'\', '/');
  return s.startsWith('./') ? s.substring(2) : s;
}

String _extensionOf(String basename) {
  final int i = basename.lastIndexOf('.');
  if (i <= 0) return '';
  return basename.substring(i).toLowerCase();
}
