part of 'envelopes.dart';

/// AVC-07 — a retention profile distinguishing ephemeral presentation,
/// operational telemetry, and structured workflow record classes. Full
/// transcript / audio / video / independent transcription are RESERVED and
/// forbidden in this kernel (FR-017), so the closed generated [RetentionClass]
/// carries exactly the three active classes. `local_persistence`, when present,
/// is `false` (no local persistence of sensitive session data).
final class RetentionProfile {
  const RetentionProfile({
    required this.retentionClass,
    this.appliesTo,
    this.localPersistence,
  });

  factory RetentionProfile.fromJson(Map<String, Object?> json) =>
      RetentionProfile(
        retentionClass: RetentionClass.fromWire(
          _reqStr(json, 'retention_class'),
        ),
        appliesTo: _optStr(json, 'applies_to'),
        localPersistence: _optBool(json, 'local_persistence'),
      );

  final RetentionClass retentionClass;
  final String? appliesTo;
  final bool? localPersistence;

  Map<String, Object?> toJson() => <String, Object?>{
    'retention_class': retentionClass.wire,
    if (appliesTo != null) 'applies_to': appliesTo,
    if (localPersistence != null) 'local_persistence': localPersistence,
  };

  @override
  bool operator ==(Object other) =>
      other is RetentionProfile && _deepEquals(toJson(), other.toJson());

  @override
  int get hashCode => _deepHash(toJson());
}
