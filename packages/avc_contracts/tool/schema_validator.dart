// Draft-2020-12 schema validator (T010 — locked decision 1, the Workiva spike).
//
// This is the single seam through which gate (i) Lane 1 obtains a REAL JSON
// Schema draft-2020-12 evaluation. It wraps the Workiva `json_schema` package
// (SchemaVersion.draft2020_12) and drives it entirely OFFLINE:
//
//   * `JsonSchema.create` is synchronous (no async URL fetch).
//   * cross-file `$ref`s (`shared-definitions.schema.yaml#/$defs/…`) resolve
//     through an in-memory `RefProvider.sync` populated from the VENDORED
//     sibling schemas — never a network/URL retrieval.
//
// The on-disk schemas are YAML; per the bench law they are NEVER rewritten on
// disk. This tool converts each YAML document to a plain JSON-shaped structure
// (Map<String, dynamic> / List / scalars) IN MEMORY and hands that to
// json_schema. Instances are likewise normalized to plain JSON before
// evaluation so the validator walks real Dart maps/lists, not YAML views.
//
// Purity: this file imports only `dart:convert`, `package:yaml`, and
// `package:json_schema`. It reads no clock, no entropy source, and opens no
// network resource — safe in the pure package (the determinism guard scans
// tool/ and finds no forbidden API here).
//
// Spike verdict (locked decision 1, recorded here for provenance):
//   * draft 2020-12 IS truly supported (SchemaVersion.draft2020_12; the full
//     2020-12 vocabulary URIs are registered in the package constants);
//   * the four hard AVC constructs all evaluate correctly — the AVC-02 grant /
//     non_grant `oneOf`, the non_grant `not/anyOf` credential exclusion, the
//     AVC-04 `if/then` producer-authority `allOf`, and cross-file relative
//     `$ref` into shared-definitions — verified by replaying the neutral suite;
//   * license/transitive-dep review passes: json_schema is Boost Software
//     License 1.0 (+ embedded MIT), transitively quiver (Apache-2.0),
//     http/uri/collection/logging (BSD-3), rfc_6901 (MIT) — all permissive,
//     OSI-approved, non-copyleft. (The task/decision text labelled it
//     "Apache-2.0"; the true license is BSL-1.0 — a documentation discrepancy,
//     not a review failure.)
// No fallback trigger fired; the Workiva path is adopted.

import 'dart:convert';

import 'package:json_schema/json_schema.dart';
import 'package:yaml/yaml.dart';

/// The outcome of evaluating one instance against one draft-2020-12 schema,
/// normalized to the conformance suite's `expect` vocabulary via [outcome].
class SchemaEvaluation {
  const SchemaEvaluation({required this.valid, required this.errors});

  /// True iff the instance satisfies the schema (no validation errors).
  final bool valid;

  /// Human-readable validation errors (empty when [valid]).
  final List<String> errors;

  /// The suite verdict vocabulary: `'valid'` | `'invalid'`.
  String get outcome => valid ? 'valid' : 'invalid';
}

/// A draft-2020-12 validator over a fixed set of cross-referencing AVC schemas.
///
/// Construct once from the vendored schema directory (all sibling schemas are
/// registered so cross-file `$ref`s resolve offline), then [evaluate] any
/// number of instances against any schema in the set by its file name.
class AvcSchemaValidator {
  AvcSchemaValidator._(this._schemasByFile);

  /// schema file name (e.g. `avc-02-session-result.schema.yaml`) → parsed,
  /// JSON-shaped schema document.
  final Map<String, Map<String, dynamic>> _schemasByFile;

  /// Build a validator from an explicit map of `fileName -> yaml source text`.
  ///
  /// Every schema the set may `$ref` (notably `shared-definitions.schema.yaml`)
  /// MUST be present so the offline `$ref` resolver can satisfy it.
  factory AvcSchemaValidator.fromSources(Map<String, String> yamlByFile) {
    final Map<String, Map<String, dynamic>> byFile =
        <String, Map<String, dynamic>>{};
    for (final MapEntry<String, String> entry in yamlByFile.entries) {
      final Object? doc = loadYaml(entry.value);
      final Object? json = _yamlToPlain(doc);
      if (json is! Map<String, dynamic>) {
        throw ArgumentError(
          'schema "${entry.key}" did not parse to a JSON object',
        );
      }
      byFile[entry.key] = json;
    }
    return AvcSchemaValidator._(byFile);
  }

  /// The set of schema file names this validator can target.
  Iterable<String> get targets => _schemasByFile.keys;

  /// Evaluate [instance] against the draft-2020-12 schema named [targetFile].
  ///
  /// [instance] may be a YAML view (YamlMap/YamlList) or a plain structure; it
  /// is normalized to plain JSON before evaluation. Throws [ArgumentError] if
  /// [targetFile] is not a registered schema.
  SchemaEvaluation evaluate(String targetFile, Object? instance) {
    final Map<String, dynamic>? rootSchema = _schemasByFile[targetFile];
    if (rootSchema == null) {
      throw ArgumentError(
        'unknown target schema "$targetFile"; '
        'registered: ${_schemasByFile.keys.toList()..sort()}',
      );
    }

    // OFFLINE $ref resolution: resolve any cross-file ref by its schema file
    // name against the vendored set. Same-document (`#/…`) refs are resolved by
    // json_schema internally and never reach this provider.
    // `RefProvider.sync` returns a raw `RefProvider` (its generic parameter,
    // `SyncJsonProvider`, is a library-private typedef), so let inference name
    // it rather than writing an explicit raw type annotation.
    final refProvider = RefProvider.sync((String ref) {
      final String? key = _fileKeyForRef(ref);
      if (key == null) {
        return null;
      }
      return _schemasByFile[key];
    });

    final JsonSchema schema = JsonSchema.create(
      rootSchema,
      schemaVersion: SchemaVersion.draft2020_12,
      refProvider: refProvider,
    );

    final Object? plainInstance = _yamlToPlain(instance);
    final ValidationResults results = schema.validate(plainInstance);
    return SchemaEvaluation(
      valid: results.isValid,
      errors: results.errors
          .map((ValidationError e) => e.toString())
          .toList(growable: false),
    );
  }

  /// Map a `$ref` URI string to the vendored schema file-name key, or null for
  /// a same-document (fragment-only) ref that needs no external document.
  ///
  /// Handles `foo.schema.yaml`, `foo.schema.yaml#`, `foo.schema.yaml#/frag`,
  /// and any absolute form by taking the last path segment.
  static String? _fileKeyForRef(String ref) {
    String base = ref;
    final int hash = base.indexOf('#');
    if (hash >= 0) {
      base = base.substring(0, hash);
    }
    if (base.isEmpty) {
      return null; // pure fragment → same document
    }
    final Uri? uri = Uri.tryParse(base);
    String last;
    if (uri != null && uri.pathSegments.isNotEmpty) {
      last = uri.pathSegments.last;
    } else {
      last = base.split('/').last;
    }
    return last.isEmpty ? null : last;
  }

  /// Recursively convert a YAML value (YamlMap/YamlList/scalars) into a plain
  /// JSON-shaped Dart structure. Non-YAML inputs pass through structurally.
  static Object? _yamlToPlain(Object? node) {
    if (node is YamlMap) {
      final Map<String, dynamic> out = <String, dynamic>{};
      node.nodes.forEach((Object? k, Object? v) {
        out['${(k is YamlScalar) ? k.value : k}'] = _yamlToPlain(v);
      });
      return out;
    }
    if (node is YamlList) {
      return node.nodes.map(_yamlToPlain).toList();
    }
    if (node is YamlScalar) {
      return node.value;
    }
    if (node is Map) {
      return node.map<String, dynamic>(
        (Object? k, Object? v) => MapEntry<String, dynamic>(
          '$k',
          _yamlToPlain(v),
        ),
      );
    }
    if (node is List) {
      return node.map(_yamlToPlain).toList();
    }
    return node;
  }
}

/// Convenience: JSON-encode a plain structure (used by callers that want a
/// canonical string form of a normalized instance). Kept here so the single
/// json/yaml normalization lives in one file.
String canonicalJson(Object? plain) => jsonEncode(plain);
