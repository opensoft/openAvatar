// Fail-closed media preflight — the ONLY binding of the interface-only
// `MediaTransport` port (T094 — US6 / Phase 8; FR-033, gate viii).
//
// Settled law (FR-033): live voice, WebRTC media, brokered SDP, the real session
// broker, and the real Hermes control channel exist ONLY as port interfaces with
// fixture adapters. There is NO live media plane in v1. A request to use voice /
// microphone / push-to-talk / brokered SDP / a live media plane MUST **fail
// preflight** to a text OR handoff path — never admitted, never granting a live
// media leg. This adapter binds the interface-only `MediaTransport` port
// (contracts/ports.md § MediaTransport) and is fail-closed BY CONSTRUCTION:
// `preflight` never returns `admitted: true` for any input.
//
// The two closed fallback routes (FR-033):
//   * `text`    — the user can continue in the same session by typing; the
//                 deferred INPUT modality (voice / microphone / push-to-talk)
//                 degrades to the always-available offline text path.
//   * `handoff` — a live media SESSION (a brokered SDP negotiation / a live media
//                 plane) has no in-app substitute, so it escalates to a handoff
//                 path rather than being served locally.
// Both are the fail-closed law's permitted outcomes; neither admits a live leg.
//
// This adapter holds the interface-lock closed default for `push_to_talk`
// (`preflight_fails_to_text_or_handoff`) INDEPENDENTLY of the app closed-default
// policy (T095) — gate viii (T097) cross-checks that these fixture-adapter
// defaults match the vendored interface-lock closed set.
//
// Purity: pure Dart, pure total function. No wall-clock read, no entropy, no
// network/socket — the preflight is a deterministic fail-closed decision (the
// determinism guard scans this package's lib/).
library;

import 'package:avc_session/avc_session.dart' show MediaTransport;

/// The closed set of deferred live-media request kinds FR-033 names. Every one
/// fails preflight in v1 — there is no live media plane behind the port.
enum MediaRequestKind {
  /// Live voice input.
  voice,

  /// Raw microphone capture.
  microphone,

  /// Push-to-talk voice capture.
  pushToTalk,

  /// A brokered SDP negotiation for a live media leg.
  brokeredSdp,

  /// A live (WebRTC) media plane.
  liveMediaPlane,
}

/// The two — and only two — closed fallback routes a failed preflight resolves
/// to (FR-033). Neither admits a live media leg.
enum PreflightRoute {
  /// Continue in the same session via text (the always-available offline path).
  text,

  /// Escalate to a handoff path (no in-app substitute for a live media session).
  handoff,
}

/// The outcome of a fail-closed media preflight. In v1 [admitted] is ALWAYS
/// `false` (no live media plane exists); [route] is the closed fallback the
/// deferred request degrades to and [reason] explains the deferral.
final class MediaPreflightOutcome {
  const MediaPreflightOutcome({
    required this.admitted,
    required this.route,
    required this.reason,
  });

  /// Whether a live media leg was granted. ALWAYS `false` in v1 (FR-033).
  final bool admitted;

  /// The closed fallback route the deferred request degrades to (text | handoff).
  final PreflightRoute route;

  /// A human-readable deferral reason.
  final String reason;

  @override
  bool operator ==(Object other) =>
      other is MediaPreflightOutcome &&
      other.admitted == admitted &&
      other.route == route &&
      other.reason == reason;

  @override
  int get hashCode => Object.hash(admitted, route, reason);

  @override
  String toString() =>
      'MediaPreflightOutcome(admitted: $admitted, route: ${route.name}, '
      'reason: $reason)';
}

/// The fixture binding of the interface-only [MediaTransport] port. There is NO
/// live implementation in v1: [preflight] fails closed for every request kind,
/// routing to a text or handoff path (FR-033; fail-closed-seam gate viii).
final class FixtureMediaPreflight implements MediaTransport {
  const FixtureMediaPreflight();

  /// The fail-closed default a failed preflight degrades to. Deferred INPUT
  /// modalities (voice / microphone / push-to-talk) degrade to the always-
  /// available [PreflightRoute.text]; a deferred live media SESSION (brokered
  /// SDP / a live media plane), which has no in-app text substitute, escalates
  /// to [PreflightRoute.handoff]. Both are fail-closed outcomes (FR-033).
  static PreflightRoute _routeFor(MediaRequestKind request) {
    switch (request) {
      case MediaRequestKind.voice:
      case MediaRequestKind.microphone:
      case MediaRequestKind.pushToTalk:
        return PreflightRoute.text;
      case MediaRequestKind.brokeredSdp:
      case MediaRequestKind.liveMediaPlane:
        return PreflightRoute.handoff;
    }
  }

  /// Fail-closed preflight: NEVER admits a live media leg. Returns the closed
  /// fallback route + a deferral reason for [request] (FR-033). Pure + total —
  /// the same input always yields an equal outcome.
  MediaPreflightOutcome preflight(MediaRequestKind request) {
    final PreflightRoute route = _routeFor(request);
    return MediaPreflightOutcome(
      admitted: false,
      route: route,
      reason: 'live media is deferred in v1 — ${request.name} is not admitted '
          'to a live media plane; the request fails preflight to a '
          '${route.name} path (FR-033).',
    );
  }
}
