// AVC-09 avatar voice adapter descriptor — the Dart binding (§6.4.3).
//
// The vendored `avc-09-voice-adapter-descriptor.schema.yaml` had no Dart
// binding before this change. This file is that binding, written to the pinned
// schema.
//
// TWO THINGS THIS TYPE STRUCTURALLY CANNOT SAY, because the schema refuses them
// however they are spelled:
//   * A NUMERIC LATENCY BUDGET. There is no budget/ceiling/percentile field.
//     Latency gating is the neutral relative-regression SLO held in
//     `acceptance-map.yaml`; the measured numbers live in AVC-10 samples, which
//     this descriptor REFERENCES through `latency_evidence_refs`. A per-profile
//     absolute ceiling frozen into a neutral contract is Fork 2's Option B,
//     which was NOT ruled.
//   * ANY SECRET. No provider key, no ephemeral client secret, no SDP, no raw
//     session content.
//
// Purity: pure Dart value types. No wall-clock read, no entropy, no network.
library;

/// The adapter's release status. The enum is exactly four values, and the
/// ordering below is the schema's.
///
/// `approved` is NOT reachable by declaration: the schema's `allOf` requires an
/// `approved` descriptor to carry at least one `latency_evidence_refs` entry,
/// and that evidence is the internal-live ring's measured AVC-10 samples from
/// the real client on the gated platforms. `experimental` and `candidate`
/// descriptors legitimately carry an EMPTY reference list — which is exactly
/// the state this slice ships in, because §6.4.3 builds the adapter and §5's
/// measurement runs have not happened.
enum AdapterStatus {
  experimental('experimental'),
  candidate('candidate'),
  approved('approved'),
  retired('retired');

  const AdapterStatus(this.wire);

  final String wire;

  static AdapterStatus fromWire(String wire) => values.firstWhere(
        (AdapterStatus v) => v.wire == wire,
        orElse: () => throw ArgumentError.value(
          wire,
          'wire',
          'not an AVC-09 adapter status',
        ),
      );
}

/// How the adapter authorizes the provider leg.
///
/// The internal-live ring REQUIRES [brokerHeldServerKey]: the session broker
/// holds the provider server key end-to-end and issues only the short-lived
/// AVC-02 grant, so NO standard provider API key and NO ephemeral client secret
/// reaches the client. The other two members exist so a non-conforming adapter
/// can be DESCRIBED and refused rather than left undescribable; the ring rule is
/// enforced by the acceptance map, not by omission from this vocabulary.
enum AuthorizationMode {
  brokerHeldServerKey('broker_held_server_key'),
  providerEphemeralClientSecret('provider_ephemeral_client_secret'),
  clientProviderApiKey('client_provider_api_key');

  const AuthorizationMode(this.wire);

  final String wire;

  static AuthorizationMode fromWire(String wire) => values.firstWhere(
        (AuthorizationMode v) => v.wire == wire,
        orElse: () => throw ArgumentError.value(
          wire,
          'wire',
          'not an AVC-09 authorization mode',
        ),
      );
}

/// The privileged half of the adapter. Prompt, policy, voice and turn
/// configuration are SERVER-OWNED; model and provider identifiers never cross
/// into client branching.
final class ServerComponent {
  const ServerComponent({
    required this.componentId,
    required this.componentVersion,
    required this.promptConfigurationVersion,
    required this.policyConfigurationVersion,
    required this.voiceConfigurationVersion,
    required this.turnConfigurationVersion,
    required this.capabilityMapperVersion,
    required this.eventMapperVersion,
  });

  final String componentId;
  final String componentVersion;
  final String promptConfigurationVersion;
  final String policyConfigurationVersion;
  final String voiceConfigurationVersion;
  final String turnConfigurationVersion;
  final String capabilityMapperVersion;
  final String eventMapperVersion;

  Map<String, Object?> toJson() => <String, Object?>{
        'component_id': componentId,
        'component_version': componentVersion,
        'prompt_configuration_version': promptConfigurationVersion,
        'policy_configuration_version': policyConfigurationVersion,
        'voice_configuration_version': voiceConfigurationVersion,
        'turn_configuration_version': turnConfigurationVersion,
        'capability_mapper_version': capabilityMapperVersion,
        'event_mapper_version': eventMapperVersion,
      };
}

/// The unprivileged half: component identity and version plus the capability
/// and event mapper versions it was built against.
///
/// Never a provider configuration and never a key. The reserved shape gives the
/// client component NO TRANSPORT FIELD — the media transport is a per-session
/// fact carried by AVC-01/AVC-02, not a property of the adapter release — and
/// the block is `additionalProperties: false`, so adding one is refused
/// (fixture `avc09-client-component-carries-provider-config`).
final class ClientComponent {
  const ClientComponent({
    required this.componentId,
    required this.componentVersion,
    required this.capabilityMapperVersion,
    required this.eventMapperVersion,
  });

  final String componentId;
  final String componentVersion;
  final String capabilityMapperVersion;
  final String eventMapperVersion;

  Map<String, Object?> toJson() => <String, Object?>{
        'component_id': componentId,
        'component_version': componentVersion,
        'capability_mapper_version': capabilityMapperVersion,
        'event_mapper_version': eventMapperVersion,
      };
}

/// Whether the adapter requires a verified sideband control channel, and the
/// frozen ordering it must honour.
///
/// [verifiedBeforeGrantAnswer] is `const: true` in the schema — it is not a
/// choice. It restates the interface lock's first frozen ordering rule:
/// "sideband verified before AVC-02 grant answer is released". No numeric
/// readiness ceiling lives here; the per-session ceiling is the AVC-02 grant's
/// `media_readiness_timeout_ms`, bounded by the interface lock at 1000–5000 ms.
final class SidebandReadiness {
  const SidebandReadiness({required this.required});

  final bool required;

  /// Always `true` — the schema pins it with `const: true`.
  bool get verifiedBeforeGrantAnswer => true;

  Map<String, Object?> toJson() => <String, Object?>{
        'required': required,
        'verified_before_grant_answer': verifiedBeforeGrantAnswer,
      };
}

/// What the profile ASKED for — an alias, a pinned snapshot, or both. At least
/// one of the two must be present.
final class RequestedModel {
  const RequestedModel({this.alias, this.snapshot})
      : assert(
          alias != null || snapshot != null,
          'AVC-09 requested_model requires an alias or a snapshot',
        );

  final String? alias;
  final String? snapshot;

  Map<String, Object?> toJson() => <String, Object?>{
        if (alias != null) 'alias': alias,
        if (snapshot != null) 'snapshot': snapshot,
      };
}

/// The contract major/minor this adapter release was built against.
final class ContractCompatibility {
  const ContractCompatibility({
    required this.contractMajor,
    this.contractSchemaVersion,
    this.bundleTag,
  });

  final int contractMajor;
  final int? contractSchemaVersion;
  final String? bundleTag;

  Map<String, Object?> toJson() => <String, Object?>{
        'contract_major': contractMajor,
        if (contractSchemaVersion != null)
          'contract_schema_version': contractSchemaVersion,
        if (bundleTag != null) 'bundle_tag': bundleTag,
      };
}

/// The SINGLE home for the ring's declared region and data-control values.
final class RegionAndDataControls {
  const RegionAndDataControls({
    required this.declaredRegion,
    this.dataResidency,
    this.providerRetention,
    this.providerTrainingOptOut,
  });

  final String declaredRegion;
  final String? dataResidency;
  final String? providerRetention;
  final bool? providerTrainingOptOut;

  Map<String, Object?> toJson() => <String, Object?>{
        'declared_region': declaredRegion,
        if (dataResidency != null) 'data_residency': dataResidency,
        if (providerRetention != null) 'provider_retention': providerRetention,
        if (providerTrainingOptOut != null)
          'provider_training_opt_out': providerTrainingOptOut,
      };
}

/// One AVC-09 voice adapter descriptor.
final class VoiceAdapterDescriptor {
  const VoiceAdapterDescriptor({
    required this.adapterId,
    required this.adapterVersion,
    required this.provider,
    required this.supportedProfiles,
    required this.requestedModel,
    required this.providerResolvedModel,
    required this.serverComponent,
    required this.clientComponent,
    required this.authorizationMode,
    required this.sidebandReadiness,
    required this.directMediaRequired,
    required this.contractCompatibility,
    required this.regionAndDataControls,
    required this.status,
    required this.latencyEvidenceRefs,
  });

  final String adapterId;
  final String adapterVersion;
  final String provider;
  final List<String> supportedProfiles;
  final RequestedModel requestedModel;
  final String providerResolvedModel;
  final ServerComponent serverComponent;
  final ClientComponent clientComponent;
  final AuthorizationMode authorizationMode;
  final SidebandReadiness sidebandReadiness;

  /// Whether the adapter requires brokered DIRECT client-to-provider media.
  /// Media never relays through the broker when this is true.
  final bool directMediaRequired;

  final ContractCompatibility contractCompatibility;
  final RegionAndDataControls regionAndDataControls;
  final AdapterStatus status;

  /// References to the AVC-10 sample evidence recorded for this adapter. The
  /// descriptor REFERENCES measured evidence; it never restates a budget. An
  /// `approved` descriptor MUST carry at least one.
  final List<String> latencyEvidenceRefs;

  /// Whether this descriptor satisfies the schema's approval precondition. An
  /// `approved` status with no measured evidence behind it is refused
  /// (`avc09-approved-without-latency-evidence`).
  bool get approvalEvidenceSatisfied =>
      status != AdapterStatus.approved || latencyEvidenceRefs.isNotEmpty;

  /// Whether this adapter conforms to the internal-live ring's custody rule:
  /// the broker holds the provider server key end-to-end and the client holds
  /// none.
  bool get ringCustodyConforming =>
      authorizationMode == AuthorizationMode.brokerHeldServerKey;

  Map<String, Object?> toJson() => <String, Object?>{
        'adapter_id': adapterId,
        'adapter_version': adapterVersion,
        'provider': provider,
        'supported_profiles': supportedProfiles,
        'requested_model': requestedModel.toJson(),
        'provider_resolved_model': providerResolvedModel,
        'server_component': serverComponent.toJson(),
        'client_component': clientComponent.toJson(),
        'authorization_mode': authorizationMode.wire,
        'sideband_readiness': sidebandReadiness.toJson(),
        'direct_media_required': directMediaRequired,
        'contract_compatibility': contractCompatibility.toJson(),
        'region_and_data_controls': regionAndDataControls.toJson(),
        'status': status.wire,
        'latency_evidence_refs': latencyEvidenceRefs,
      };
}
