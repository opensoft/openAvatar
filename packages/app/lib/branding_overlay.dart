// Branding overlay value objects + reader (add-branding-overlay).
//
// A distribution MAY ship `assets/branding/branding.yaml` to customize
// visual identity at the MaterialApp level: application title and optional
// Material 3 ColorScheme seed. Everything else stays exactly today.
//
// ABSENT file ⇒ null overlay (naked mode, byte-identical). PRESENT-but-
// invalid ⇒ typed ProfileLoadError-family failure, fail-closed.
//
// Purity: pure Dart function of the branding bytes. No clock, no entropy,
// no network. Asset IO lives in the caller (main.dart boot sequence).

import 'package:yaml/yaml.dart';

/// The typed result of reading a branding overlay document.
class BrandingOverlay {
  const BrandingOverlay({required this.appTitle, required this.seedColor});

  /// From the branding document's `app_title`.
  final String appTitle;

  /// Optional Material 3 ColorScheme seed color (ARGB integer). Null means
  /// use the client's default palette.
  final int? seedColor;

  @override
  bool operator ==(Object other) =>
      other is BrandingOverlay &&
      other.appTitle == appTitle &&
      other.seedColor == seedColor;

  @override
  int get hashCode => Object.hash(appTitle, seedColor);

  @override
  String toString() =>
      'BrandingOverlay(appTitle: $appTitle, seedColor: $seedColor)';
}

/// Parse and validate a branding overlay document into its typed config.
///
/// Throws ONLY [FormatException] on invalid input (parse or type mismatch).
/// Pure: identical arguments yield an equal result.
BrandingOverlay loadBrandingOverlay(String brandingYaml) {
  final dynamic doc;
  try {
    doc = loadYaml(brandingYaml);
  } on FormatException catch (e) {
    throw FormatException('branding.yaml is malformed YAML: ${e.message}');
  }
  if (doc is! YamlMap) {
    throw const FormatException('branding.yaml must be a YAML mapping');
  }

  final Object? appTitle = doc['app_title'];
  if (appTitle is! String || appTitle.isEmpty) {
    throw const FormatException(
        'branding.yaml: app_title must be a non-empty string');
  }

  final Object? seedRaw = doc['seed_color'];
  int? seedColor;
  if (seedRaw != null) {
    if (seedRaw is! int) {
      throw const FormatException(
          'branding.yaml: seed_color must be an ARGB integer');
    }
    seedColor = seedRaw;
  }

  return BrandingOverlay(appTitle: appTitle, seedColor: seedColor);
}
