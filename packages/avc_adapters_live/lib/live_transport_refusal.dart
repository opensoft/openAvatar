// The live transport's fail-closed refusal vocabulary (§6.4.3).
//
// THE PORT CONTRACT IS FAIL-CLOSED, so every ambiguity the live wire can
// present has to end in a NAMED refusal rather than a shrug. A transport that
// guesses is worse than one that stops: a mis-decoded authoritative event moves
// the reducer's state on evidence that was never actually authorized.
//
// Each subclass below is one thing the wire can do that the adapter refuses to
// interpret. They are typed (not bare strings) so tests assert the EXACT
// refusal rather than "it threw something", and so a caller can distinguish a
// retryable transport fault from a governed refusal that must not be retried.
//
// Purity: pure Dart value types. No wall-clock read, no entropy, no network.
library;

/// Base of every fail-closed refusal the live transport raises.
sealed class LiveTransportRefusal implements Exception {
  const LiveTransportRefusal(this.detail);

  /// Human-readable detail. Never carries wire content, a credential, or SDP —
  /// a refusal is a diagnosis, not a transcript.
  final String detail;

  /// A stable, greppable code for the refusal class.
  String get code;

  /// Whether the caller may retry the SAME session. A governed refusal (an
  /// expired grant, a revocation, a non-conforming custody mode) is never
  /// retryable; a transport fault may be.
  bool get retryable;

  @override
  String toString() => '$runtimeType($code): $detail';
}

/// The AVC-02 grant is not usable: it is not a grant at all (a denial or
/// terminal result), or its lease has already expired.
///
/// A denial/terminal is STRUCTURALLY incapable of carrying a control channel,
/// so there is nothing to connect to — the correct outcome is the denial's own
/// governed fallback (text / human handoff), never an ungoverned live attempt.
final class GrantUnusable extends LiveTransportRefusal {
  const GrantUnusable(super.detail);

  @override
  String get code => 'grant_unusable';

  @override
  bool get retryable => false;
}

/// The sideband could not be opened or verified.
///
/// AVC-09 pins `sideband_readiness.verified_before_grant_answer: const true` —
/// the sideband is verified BEFORE the grant answer is released. A client that
/// cannot verify its sideband has no governed channel to hear a revocation on,
/// so it must not proceed to media.
final class SidebandUnavailable extends LiveTransportRefusal {
  const SidebandUnavailable(super.detail);

  @override
  String get code => 'sideband_unavailable';

  @override
  bool get retryable => true;
}

/// A message arrived that is not decodable as anything the port accepts.
///
/// Covers malformed JSON, a missing envelope discriminator, and a message that
/// is neither an AVC envelope nor a recognized provider event.
final class UndecodableMessage extends LiveTransportRefusal {
  const UndecodableMessage(super.detail);

  @override
  String get code => 'undecodable_message';

  @override
  bool get retryable => false;
}

/// A provider event arrived whose `type` is OUTSIDE the vocabulary this adapter
/// maps.
///
/// This is deliberately a refusal and not a silent skip. The provider's event
/// set evolves; an unmapped event may be one that CHANGES TURN STATE, and
/// silently dropping it would let the client's view of the turn drift from the
/// provider's without anything being observably wrong. The adapter stops and
/// says which type it did not know.
final class UnmappedProviderEvent extends LiveTransportRefusal {
  const UnmappedProviderEvent(super.detail, this.providerEventType);

  /// The provider `type` string that was not in the mapped set.
  final String providerEventType;

  @override
  String get code => 'unmapped_provider_event';

  @override
  bool get retryable => false;
}

/// The kernel's ordering invariant was violated on the wire: a `sequence` that
/// regressed or repeated, or a message that carried none at all.
///
/// The reducer folds a SINGLE ordered log keyed by monotonic sequence. A
/// transport that passes an out-of-order frame through corrupts that fold, so
/// the ordering is re-checked here rather than trusted from arrival order.
final class SequenceViolation extends LiveTransportRefusal {
  const SequenceViolation(super.detail);

  @override
  String get code => 'sequence_violation';

  @override
  bool get retryable => false;
}

/// The frozen media-authorization ordering was violated.
///
/// Interface lock, `frozen.ordering`: "authoritative `media_authorized` before
/// answer application / provider-bound audio". Anything that would apply the
/// SDP answer or admit provider-bound audio before that authoritative event is
/// refused here.
final class MediaAuthorizationOrderViolation extends LiveTransportRefusal {
  const MediaAuthorizationOrderViolation(super.detail);

  @override
  String get code => 'media_authorization_order_violation';

  @override
  bool get retryable => false;
}

/// Authorization was revoked, or the revocation bound was exceeded.
///
/// The interface lock's `revocation_ceiling` is 5000 ms: once a revocation is
/// observed, the media leg must be closed within that bound. Exceeding it is a
/// governed failure, not a timeout to retry.
final class AuthorizationRevoked extends LiveTransportRefusal {
  const AuthorizationRevoked(super.detail, {required this.withinBound});

  /// Whether the leg was actually closed inside the 5000 ms ceiling.
  final bool withinBound;

  @override
  String get code => 'authorization_revoked';

  @override
  bool get retryable => false;
}

/// The adapter was asked to run under a custody mode the internal-live ring
/// forbids.
///
/// The ring REQUIRES `broker_held_server_key`. An adapter configured for
/// `provider_ephemeral_client_secret` or `client_provider_api_key` would put
/// provider credential material in the client, which the constitution refuses —
/// so the adapter will not start at all.
final class NonConformingCustody extends LiveTransportRefusal {
  const NonConformingCustody(super.detail);

  @override
  String get code => 'non_conforming_custody';

  @override
  bool get retryable => false;
}
