// Locating the vendored contracts directory from a test's working directory
// (§6.4.3 test support).
//
// `dart test` runs with the PACKAGE as the working directory, while the
// `tool/` gate runs from the app root. One resolver, used by both, so a test
// and its gate can never disagree about which bytes they validated against.
library;

import 'dart:io';

const List<String> _candidates = <String>[
  // From the package directory (dart test).
  '../avc_contracts/assets/contract-v1.7/contracts/avatar-client',
  // From the app root (melos / dart run).
  'packages/avc_contracts/assets/contract-v1.7/contracts/avatar-client',
  '../packages/avc_contracts/assets/contract-v1.7/contracts/avatar-client',
];

/// The vendored, digest-pinned avatar-client contracts directory.
///
/// Throws rather than returning a fallback: a suite that cannot find the
/// pinned bytes must fail, not quietly validate against nothing.
Directory vendoredContractsDir() {
  for (final String candidate in _candidates) {
    final Directory dir = Directory(candidate);
    if (dir.existsSync()) {
      return dir;
    }
  }
  throw StateError(
    'could not locate the vendored avatar-client contracts from '
    '${Directory.current.path}; tried: ${_candidates.join(', ')}',
  );
}
