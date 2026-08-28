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
//     THE COMPARISON IS PLAIN EQUALITY ON THE CREDENTIAL PAYLOAD, and it took
//     three attempts to get right, so the reasoning is recorded rather than
//     rediscovered. A SUBSTRING test (`forms.any(matched.contains)`) exempts
//     anything merely CONTAINING a sentinel — append to one and the credential
//     is waved through.
//     Replacing it with a TOKEN search was no better, and the counter-example
//     is worth keeping: `api_key: "SENTINEL_BEARER_000000000000=========="`
//     carries a THIRTY-EIGHT character credential payload, but `=` appears in
//     no declared form, so the tokenizer split on it, found a run equal to
//     `SENTINEL_BEARER_000000000000`, and exempted the whole line. Whether that
//     construction was safe depended entirely on which characters the
//     contract's forms happen to contain — the same padding trick fails against
//     `azure-storage-key` only because `_` is absent from ITS character class.
//     A security gate must not rest on that kind of accident.
//     So: a match is exempt only when its PAYLOAD EQUALS a declared form
//     exactly. `SENTINEL_PROVKEY_0000000000` is exempt;
//     `SENTINEL_PROVKEY_0000000000EXTRA`, `LEADING_SENTINEL_PROVKEY_0000000000`,
//     `sk-SENTINEL_PROVKEY_0000000000` and the padded payload above are all
//     findings. See `_payloadOf` for which patterns capture the credential
//     separately from the span they match. The contract
//     is deliberate that `us_ssn` and `jwt_token` have NO permitted form, so
//     those classes always fail closed; this scan adds no exemption for them.
//     MISSING FILE FAILS CLOSED: if the vendored contract cannot be read, the
//     scan exits non-zero rather than running with an empty exemption set that
//     would silently pass a tree it never properly judged.
//
// (2) TWO EXACT PATHS, for data-as-use. THIS FILE, whose pattern table is the
//     literals themselves, and `packages/avc_contracts/test/boundary_check_test.dart`,
//     whose REJECTED fixtures embed a synthetic provider credential as string
//     data precisely so the gate it tests can be proven to catch it. Both
//     exemptions are copied from `determinism_guard.dart`, which allowlists the
//     same two classes of file for the identical reason — but matched by EXACT
//     REPO-RELATIVE PATH rather than by basename. That guard scans three known
//     packages where the basenames are unique; this one walks the WHOLE TREE,
//     where a basename rule would skip a secret in any file someone chose to
//     name `boundary_check_test.dart`. Naming a file must not be a way to get
//     it skipped. Everything else in the tree —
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
///
/// EXACT REPO-RELATIVE PATHS, NOT BASENAMES. `determinism_guard.dart` matches
/// its allowlist by basename and notes that each is unique across the packages
/// it scans. This scan walks the WHOLE TREE, where that assumption does not
/// hold: a basename rule would skip a secret hidden in any file that happened
/// to be called `boundary_check_test.dart`, anywhere at all. Naming a file to
/// get it skipped must not be possible, so the exemption is the path or
/// nothing.
const Set<String> _allowlistedPaths = <String>{
  'packages/avc_contracts/tool/secret_scan.dart',
  'packages/avc_contracts/test/boundary_check_test.dart',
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

  return forms;
}

/// The credential PAYLOAD of a match — the span the exemption is judged on.
///
/// THE CONVENTION, and it is load-bearing: a pattern that matches a span WIDER
/// than the credential captures the credential itself in GROUP 1; a pattern that
/// anchors on the credential shape captures nothing, and the whole match IS the
/// payload. Exactly three patterns are wide — `azure-storage-key` (it carries
/// the `AccountKey=` prefix), `basic-auth-url` (scheme, user and the trailing
/// `@`) and `assigned-opaque-secret` (the key name and the quotes) — and each
/// declares group 1. Every other pattern matches the credential and nothing
/// else, so for those the whole match is compared.
String _payloadOf(Match m) {
  if (m.groupCount >= 1) {
    final String? group = m.group(1);
    if (group != null) return group;
  }
  return m.group(0)!;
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
    // WIDE: carries the `AccountKey=` prefix, so the credential is group 1.
    r'AccountKey=([A-Za-z0-9+/=]{40,})',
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
    // WIDE: carries scheme, user and the trailing `@`; credential is group 1.
    r'\b[a-z][a-z0-9+.-]*://[^\s/:@"]+:([^\s/:@"]{8,})@',
  ),
  _Pattern(
    'assigned-opaque-secret',
    'A secret-named key assigned a quoted 24+ character opaque literal '
        '(api_key, secret, password, token, client_secret, private_key)',
        // WIDE: carries the key name and the quotes; credential is group 1.
    '(?:api[_-]?key|client[_-]?secret|private[_-]?key|password|passwd|secret|token)'
        r'''\s*[:=]\s*["']([A-Za-z0-9+/_=-]{24,})["']''',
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

    if (_allowlistedPaths.contains(path)) {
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
        // EVERY match on the line, never just the first. With `firstMatch`, a
        // line whose FIRST match was an exempt sentinel hid every later match
        // of the same pattern — so appending a real credential after a
        // legitimate fixture sentinel was enough to be skipped entirely. Each
        // match is now judged on its own payload.
        for (final Match m in compiled[p].allMatches(line)) {
          // Header note (1): the PAYLOAD must EQUAL a declared bounded form.
          // Plain equality on the credential span — not a substring test and
          // not a token search, because both can be widened into by wrapping
          // or padding a sentinel.
          if (permittedSentinels.contains(_payloadOf(m))) {
            sentinelExemptions++;
            continue;
          }

          findings.add(
              _Finding(path, i + 1, _patterns[p].id, _redact(m.group(0)!)));
        }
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

/// The excerpt reproduces NOTHING of the match — only its length.
///
/// An earlier version kept the first eight characters "because the issuer
/// prefix identifies the shape". That was wrong twice over. Those eight
/// characters are not always prefix: for `assigned-opaque-secret` the match
/// starts at the key NAME, so the window slid straight into the credential
/// body; and even a true issuer prefix is eight characters of a live secret
/// pasted into CI logs, build artifacts and this repository's own release
/// evidence, all of which outlive the scan. A scanner that prints part of the
/// key has leaked part of the key.
///
/// Nothing diagnostic is lost. The finding already carries the PATTERN ID,
/// which says what shape fired, and `path:line`, which says exactly where to
/// look. The length is kept because it is useful for telling a truncated
/// paste from a whole credential, and it reveals nothing.
String _redact(String match) => '<${match.length} chars redacted>';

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
