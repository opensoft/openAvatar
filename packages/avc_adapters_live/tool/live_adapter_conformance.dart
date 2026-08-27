// Additive offline gate — the live adapter's AVC-09 descriptor and its emitted
// AVC-10 samples validate against the VENDORED draft-2020-12 schemas (§6.4.3).
//
// WHY THIS GATE EXISTS. The adapter's output is EVIDENCE: an AVC-10 sample is
// what §5's measurement runs will compare, and an AVC-09 descriptor is what
// declares the adapter's custody and status to the ring. Evidence that does not
// validate against the pinned schema is not weak evidence, it is not evidence.
// Hand-rolled shape assertions in a unit test would drift from the vendored
// bytes; this gate runs the REAL validator over the REAL pinned schemas, so a
// contract resync that changes either shape fails here rather than at the ring.
//
// It follows the repo's established additive-gate pattern (the same one
// `gate-intake-conformance` and `gate-demo-release-surface` use): a pure-Dart
// `tool/` script, appended AFTER the existing gates so no pre-existing guard,
// gate or test changes semantics or order.
//
// Standalone:
//   dart run packages/avc_adapters_live/tool/live_adapter_conformance.dart
// Exit 0 = every checked document conforms; 1 = a non-conformance; 2 = the
// vendored schemas could not be located.
//
// Purity: pure Dart, file I/O only. Reads the vendored YAML, never rewrites it.
// No wall-clock read, no entropy, no network — `JsonSchema.create` is
// synchronous and every cross-file `$ref` resolves from an in-memory map.

import 'dart:io';

import 'package:avc_adapters_live/avc_adapters_live.dart';
import 'package:json_schema/json_schema.dart';
import 'package:yaml/yaml.dart';

/// Vendored location of the pinned avatar-client contracts directory.
const String _avatarClientRelPath =
    'packages/avc_contracts/assets/contract-v1.7/contracts/avatar-client';

const List<String> _rootCandidates = <String>[
  _avatarClientRelPath,
  '../$_avatarClientRelPath',
  '../../$_avatarClientRelPath',
  // From inside the package directory.
  '../avc_contracts/assets/contract-v1.7/contracts/avatar-client',
];

Directory? _resolveContractsDir() {
  for (final String candidate in _rootCandidates) {
    final Directory dir = Directory(candidate);
    if (dir.existsSync()) {
      return dir;
    }
  }
  return null;
}

// ---------------------------------------------------------------------------
// YAML → plain JSON structures (in memory; the on-disk YAML is never rewritten).
// ---------------------------------------------------------------------------

Object? _plain(Object? node) {
  if (node is YamlMap) {
    return <String, dynamic>{
      for (final MapEntry<Object?, Object?> e in node.entries)
        e.key.toString(): _plain(e.value),
    };
  }
  if (node is YamlList) {
    return <dynamic>[for (final Object? e in node) _plain(e)];
  }
  if (node is Map) {
    return <String, dynamic>{
      for (final MapEntry<Object?, Object?> e in node.entries)
        e.key.toString(): _plain(e.value),
    };
  }
  if (node is List) {
    return <dynamic>[for (final Object? e in node) _plain(e)];
  }
  return node;
}

/// Map a `$ref` to its vendored schema file name, or null for a pure fragment.
String? _fileKeyForRef(String ref) {
  String base = ref;
  final int hash = base.indexOf('#');
  if (hash >= 0) {
    base = base.substring(0, hash);
  }
  if (base.isEmpty) {
    return null;
  }
  final int slash = base.lastIndexOf('/');
  return slash >= 0 ? base.substring(slash + 1) : base;
}

/// A draft-2020-12 validator over the vendored schema set.
final class VendoredSchemaValidator {
  VendoredSchemaValidator._(this._schemasByFile);

  final Map<String, Map<String, dynamic>> _schemasByFile;

  /// Load every `*.schema.yaml` in [dir] so cross-file `$ref`s resolve offline.
  factory VendoredSchemaValidator.fromDirectory(Directory dir) {
    final Map<String, Map<String, dynamic>> byFile =
        <String, Map<String, dynamic>>{};
    for (final FileSystemEntity entity in dir.listSync()) {
      if (entity is! File || !entity.path.endsWith('.schema.yaml')) {
        continue;
      }
      final Object? parsed = _plain(loadYaml(entity.readAsStringSync()));
      if (parsed is Map<String, dynamic>) {
        byFile[entity.uri.pathSegments.last] = parsed;
      }
    }
    return VendoredSchemaValidator._(byFile);
  }

  /// Validate [instance] against [targetFile]; returns the validation errors
  /// (empty when the instance conforms).
  List<String> validate(String targetFile, Object? instance) {
    final Map<String, dynamic>? root = _schemasByFile[targetFile];
    if (root == null) {
      throw ArgumentError(
        'unknown target schema "$targetFile"; registered: '
        '${_schemasByFile.keys.toList()..sort()}',
      );
    }
    final refProvider = RefProvider.sync((String ref) {
      final String? key = _fileKeyForRef(ref);
      return key == null ? null : _schemasByFile[key];
    });
    final JsonSchema schema = JsonSchema.create(
      root,
      schemaVersion: SchemaVersion.draft2020_12,
      refProvider: refProvider,
    );
    final ValidationResults results = schema.validate(_plain(instance));
    return results.errors
        .map((ValidationError e) => e.toString())
        .toList(growable: false);
  }
}

const String avc09Schema = 'avc-09-voice-adapter-descriptor.schema.yaml';
const String avc10Schema = 'avc-10-voice-latency-sample.schema.yaml';

/// Build the representative AVC-10 samples the gate checks — one per gated
/// platform, plus the direct-provider reference partner the SLO needs.
///
/// These are built by the REAL recorder through the REAL capture points, so the
/// gate validates what the adapter actually emits rather than a hand-written
/// lookalike.
List<(String, VoiceLatencySample)> buildGateSamples() {
  final List<(String, VoiceLatencySample)> out =
      <(String, VoiceLatencySample)>[];

  for (final LatencyPlatform platform in <LatencyPlatform>[
    LatencyPlatform.windowsDesktop,
    LatencyPlatform.webCanvas,
  ]) {
    final _FixedClock clock = _FixedClock();
    final LatencyRecorder recorder =
        LatencyRecorder(clock: clock, monotonicOrigin: 'media-leg-open');
    recorder.anchor();
    clock.now = 42;
    recorder.stamp(LatencyMarker.providerCall);
    clock.now = 210;
    recorder.stamp(LatencyMarker.sidebandReady);
    clock.now = 340;
    recorder.stamp(LatencyMarker.mediaConnected);
    clock.now = 585;
    recorder.markMediaAuthorized();
    clock.now = 900;
    recorder.stamp(LatencyMarker.speech);
    clock.now = 1180;
    recorder.stamp(LatencyMarker.firstAudio);
    clock.now = 1195;
    recorder.stamp(LatencyMarker.playback);

    out.add((
      'governed_adapter@${platform.wire}',
      recorder.buildSample(
        sampleId: 'lat-${platform.wire}-1',
        logicalSessionId: 'sess-1',
        sessionEpoch: 0,
        mediaLegId: 'leg-1',
        adapterId: liveAdapterId,
        adapterVersion: liveAdapterVersion,
        profileId: 'gpt-realtime-2.1',
        platform: platform,
        networkClass: NetworkClass.nominal,
        region: 'us',
        referenceClassification: ReferenceClassification.governedAdapter,
        fixtureRef: 'latency/${platform.wire}/governed-run-01',
        turnId: 't1',
      ),
    ));
  }

  // A teardown-only sample: legally carries few markers, because
  // `broker_request_ms` is the only required one.
  final _FixedClock clock = _FixedClock();
  final LatencyRecorder recorder =
      LatencyRecorder(clock: clock, monotonicOrigin: 'media-leg-open');
  recorder.anchor();
  clock.now = 4200;
  recorder.stamp(LatencyMarker.teardown);
  recorder.recordInterval(DerivedInterval.teardownToTerminal, 140);
  out.add((
    'direct_provider_reference@teardown-only',
    recorder.buildSample(
      sampleId: 'lat-ref-1',
      logicalSessionId: 'sess-2',
      sessionEpoch: 0,
      mediaLegId: 'leg-2',
      adapterId: 'direct-provider-harness',
      adapterVersion: liveAdapterVersion,
      profileId: 'gpt-realtime-2.1',
      platform: LatencyPlatform.webCanvas,
      networkClass: NetworkClass.nominal,
      region: 'us',
      referenceClassification:
          ReferenceClassification.directProviderReference,
      fixtureRef: 'latency/web-canvas/direct-reference-run-01',
    ),
  ));

  return out;
}

final class _FixedClock implements MonotonicClock {
  num now = 0;

  @override
  num elapsedMs() => now;

  @override
  ClockDescription describe() => const ClockDescription(
        source: 'monotonic',
        quality: 'trusted',
        resolutionMs: 1,
      );
}

void main() {
  final Directory? dir = _resolveContractsDir();
  if (dir == null) {
    stderr.writeln(
      'live_adapter_conformance: could not locate the vendored avatar-client '
      'contracts from ${Directory.current.path} — run from the app root.',
    );
    exitCode = 2;
    return;
  }

  final VendoredSchemaValidator validator =
      VendoredSchemaValidator.fromDirectory(dir);
  final List<String> problems = <String>[];
  int checked = 0;

  // (1) The adapter's own AVC-09 descriptor.
  final List<String> descriptorErrors =
      validator.validate(avc09Schema, liveAdapterDescriptor.toJson());
  checked++;
  if (descriptorErrors.isNotEmpty) {
    problems.add(
      'AVC-09 descriptor "$liveAdapterId" does not conform:\n'
      '${descriptorErrors.map((String e) => '      $e').join('\n')}',
    );
  }

  // (2) The descriptor must declare the ring's custody rule and must not claim
  //     an approval it has no measured evidence for. Both are schema-legal
  //     shapes the RING refuses, so they are checked here as well as there.
  if (!liveAdapterDescriptor.ringCustodyConforming) {
    problems.add(
      'AVC-09 descriptor declares authorization_mode '
      '"${liveAdapterDescriptor.authorizationMode.wire}"; the internal-live '
      'ring REQUIRES broker_held_server_key',
    );
  }
  if (!liveAdapterDescriptor.approvalEvidenceSatisfied) {
    problems.add(
      'AVC-09 descriptor claims status "approved" with no '
      'latency_evidence_refs — approval needs the ring\'s measured evidence',
    );
  }

  // (3) Every AVC-10 sample the recorder actually emits.
  for (final (String label, VoiceLatencySample sample) in buildGateSamples()) {
    final List<String> errors =
        validator.validate(avc10Schema, sample.toJson());
    checked++;
    if (errors.isNotEmpty) {
      problems.add(
        'AVC-10 sample [$label] does not conform:\n'
        '${errors.map((String e) => '      $e').join('\n')}',
      );
    }
  }

  if (problems.isEmpty) {
    stdout.writeln(
      'live_adapter_conformance: OK — $checked document(s) validate against '
      'the vendored draft-2020-12 schemas (AVC-09 descriptor at status '
      '"${liveAdapterDescriptor.status.wire}" with '
      '${liveAdapterDescriptor.latencyEvidenceRefs.length} latency evidence '
      'ref(s); AVC-10 samples across the gated platforms).',
    );
    return;
  }

  stderr.writeln(
    'live_adapter_conformance: FAILED — the live adapter emits documents the '
    'vendored contract does not accept:',
  );
  for (final String problem in problems) {
    stderr.writeln('  $problem');
  }
  exitCode = 1;
}
