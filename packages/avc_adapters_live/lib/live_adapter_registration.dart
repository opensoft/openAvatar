// The live adapter's AVC-09 descriptor — its registration (§6.4.3).
//
// STATUS IS `candidate`, AND THAT IS NOT A PLACEHOLDER.
//
// The AVC-09 status enum is `[experimental, candidate, approved, retired]`.
// `approved` is unreachable by declaration: the schema's trailing `allOf`
// requires an `approved` descriptor to carry at least one
// `latency_evidence_refs` entry, and that evidence is §5's measured AVC-10
// samples from the real Flutter client on the gated platforms — which have not
// been taken. A descriptor claiming `approved` with an empty reference list is
// the deliberate INVALID fixture `avc09-approved-without-latency-evidence`.
//
// `candidate` is also the value the acceptance map names for exactly this
// moment. Scenario ALV-001-S01: "THEN AVC-09 MUST record its provider,
// resolved model, authorization mode, sideband readiness, direct-media
// requirement, region and data controls, and CANDIDATE status." The vendored
// worked instance `avc09-valid` carries `status: candidate` with
// `latency_evidence_refs: []` — precisely this shape.
//
// So the adapter is `candidate` through §6.4.3 and the canary, and becomes
// `approved` only when the ring's measured evidence exists. Approval needs the
// ring; this file cannot grant it and does not try.
//
// Purity: pure Dart const data. No wall-clock read, no entropy, no network.
library;

import 'avc_09_adapter_descriptor.dart';

/// The adapter's stable identifier.
const String liveAdapterId = 'avc-adapters-live';

/// The adapter release version. Bumped when the mapping, the capture points, or
/// the ordering enforcement change — the things a reader of an AVC-10 sample
/// needs to know were constant across a comparison.
const String liveAdapterVersion = '0.1.0';

/// The event-mapper version.
///
/// This is the version of the provider→port mapping table in
/// `provider_event_mapping.dart`. It is recorded on BOTH components of the
/// descriptor because a latency comparison is only meaningful between samples
/// produced by the same mapping: if the mapper changes which provider event
/// stamps `first_audio_ms`, two runs stop being comparable even though every
/// other axis matches.
const String liveEventMapperVersion = 'evmap-2026-08-27-ga';

/// The capability-mapper version.
const String liveCapabilityMapperVersion = 'capmap-2026-08-27-ga';

/// The AVC-09 descriptor for the live adapter.
///
/// The `server_component` values describe the BROKER half of the adapter pair —
/// the half that holds the provider server key and owns prompt, policy, voice
/// and turn configuration. This client declares them because AVC-09 describes
/// the adapter as a whole; it does not possess any of them, and the
/// `client_component` deliberately carries no transport field, because the
/// media transport is a per-session fact carried by AVC-01/AVC-02, not a
/// property of the adapter release.
const VoiceAdapterDescriptor liveAdapterDescriptor = VoiceAdapterDescriptor(
  adapterId: liveAdapterId,
  adapterVersion: liveAdapterVersion,
  provider: 'openai',
  supportedProfiles: <String>['gpt-realtime-2.1'],
  requestedModel: RequestedModel(alias: 'gpt-realtime-2.1'),
  providerResolvedModel: 'gpt-realtime-2.1',
  serverComponent: ServerComponent(
    componentId: 'xfactory-avatar-session-broker',
    componentVersion: '0.1.0',
    promptConfigurationVersion: 'prompt-unset-pending-ring',
    policyConfigurationVersion: 'policy-unset-pending-ring',
    voiceConfigurationVersion: 'voice-unset-pending-ring',
    turnConfigurationVersion: 'turn-provider-vad-default',
    capabilityMapperVersion: liveCapabilityMapperVersion,
    eventMapperVersion: liveEventMapperVersion,
  ),
  clientComponent: ClientComponent(
    componentId: 'openavatar-avc-adapters-live',
    componentVersion: liveAdapterVersion,
    capabilityMapperVersion: liveCapabilityMapperVersion,
    eventMapperVersion: liveEventMapperVersion,
  ),
  // The ring's rule, and the only mode under which this adapter will start.
  authorizationMode: AuthorizationMode.brokerHeldServerKey,
  sidebandReadiness: SidebandReadiness(required: true),
  // Media flows directly between client and provider after authorization; the
  // broker stays on control only and never relays or transcodes media.
  directMediaRequired: true,
  contractCompatibility: ContractCompatibility(
    contractMajor: 1,
    contractSchemaVersion: 1,
    bundleTag: 'contract-v1.46',
  ),
  regionAndDataControls: RegionAndDataControls(
    declaredRegion: 'us',
    dataResidency: 'us',
    providerRetention: 'zero_retention_requested',
    providerTrainingOptOut: true,
  ),
  status: AdapterStatus.candidate,
  // EMPTY BY LAW, NOT BY OMISSION. §5's measurement runs have not happened, so
  // there is no measured evidence to reference. `candidate` is the status that
  // legitimately carries an empty list; `approved` is not.
  latencyEvidenceRefs: <String>[],
);
