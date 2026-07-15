// Media-preflight fail-closed tests (T090 — US6 / Phase 8; FR-033, gate viii).
//
// FR-033 (settled law): live voice, WebRTC media, brokered SDP, the real session
// broker, and the real Hermes control channel exist ONLY as port interfaces with
// fixture adapters. A request to use voice / microphone / push-to-talk / brokered
// SDP / a live media plane MUST **fail preflight** to a text OR handoff path —
// never admitted, never granting a live media leg. The `MediaTransport` port is
// interface-only in v1 (contracts/ports.md); the fixture adapter is the ONLY
// binding and it is fail-closed.
//
// TDD posture (LAW — authored RED-first): the intended fail-closed preflight
// adapter `packages/avc_adapters_fixture/lib/media_preflight.dart` (T094) does
// NOT exist yet, so the import below fails to resolve TODAY — the by-design RED
// for "the preflight is not implemented yet". T094 lands `FixtureMediaPreflight`
// (a fixture binding of the interface-only `MediaTransport` port) with the
// fail-closed preflight and turns this suite green.
//
// The API this suite pins for T094 (the test IS the spec):
//   enum MediaRequestKind { voice, microphone, pushToTalk, brokeredSdp,
//                           liveMediaPlane }   // the deferred live-media kinds
//   enum PreflightRoute { text, handoff }      // the two fail-closed fallbacks
//   final class MediaPreflightOutcome {
//     bool admitted;            // ALWAYS false in v1 (no live media plane)
//     PreflightRoute route;     // text | handoff — the fallback path
//     String reason;            // human-readable deferral reason
//   }
//   final class FixtureMediaPreflight implements MediaTransport {
//     const FixtureMediaPreflight();
//     MediaPreflightOutcome preflight(MediaRequestKind request);
//   }
//
// Purity: pure Dart. No wall-clock, no entropy, no network — the preflight is a
// pure fail-closed decision (the determinism guard scans this package).

import 'package:test/test.dart';

import 'package:avc_session/avc_session.dart' show MediaTransport;
// RED-first: the fail-closed preflight adapter (T094) does not exist yet.
import 'package:avc_adapters_fixture/media_preflight.dart';

/// Every deferred live-media request kind FR-033 names — the exhaustive closed
/// set the preflight must fail closed on.
const List<MediaRequestKind> _allMediaRequestKinds = <MediaRequestKind>[
  MediaRequestKind.voice,
  MediaRequestKind.microphone,
  MediaRequestKind.pushToTalk,
  MediaRequestKind.brokeredSdp,
  MediaRequestKind.liveMediaPlane,
];

void main() {
  const FixtureMediaPreflight preflight = FixtureMediaPreflight();

  group('MediaTransport is interface-only; the fixture adapter is fail-closed',
      () {
    test('the fixture preflight binds the interface-only MediaTransport port', () {
      // v1 has NO live MediaTransport implementation — the fixture adapter is the
      // only binding, and it fails closed (contracts/ports.md § MediaTransport).
      expect(preflight, isA<MediaTransport>(),
          reason: 'FixtureMediaPreflight binds the interface-only MediaTransport '
              'port — the deferred live media plane exists only behind it');
    });
  });

  group('FR-033 — every live-media request fails preflight to text or handoff',
      () {
    for (final MediaRequestKind kind in _allMediaRequestKinds) {
      test('$kind is NOT admitted (no live media leg is ever granted)', () {
        final MediaPreflightOutcome outcome = preflight.preflight(kind);
        expect(outcome.admitted, isFalse,
            reason: '$kind is a deferred live-media capability — it must fail '
                'preflight, never be admitted to a live media plane (FR-033)');
      });

      test('$kind routes to a text OR handoff path (never a live/grant path)',
          () {
        final MediaPreflightOutcome outcome = preflight.preflight(kind);
        expect(
          outcome.route,
          anyOf(equals(PreflightRoute.text), equals(PreflightRoute.handoff)),
          reason: '$kind must fail preflight to a text or handoff path (FR-033); '
              'those are the ONLY two closed fallback routes',
        );
      });

      test('$kind carries a non-empty deferral reason', () {
        final MediaPreflightOutcome outcome = preflight.preflight(kind);
        expect(outcome.reason.trim(), isNotEmpty,
            reason: 'the fail-closed outcome explains the deferral');
      });
    }

    test('NO request kind is EVER admitted — the fail-closed invariant is total',
        () {
      // The load-bearing FR-033 invariant across the whole enum: there is no
      // input for which the preflight grants a live media plane.
      final Iterable<bool> admissions =
          _allMediaRequestKinds.map((k) => preflight.preflight(k).admitted);
      expect(admissions.any((bool a) => a), isFalse,
          reason: 'not a single live-media request is admitted in v1 (FR-033)');
    });
  });

  group('interface-lock closed default — push_to_talk fails to text/handoff', () {
    test('push-to-talk maps to preflight_fails_to_text_or_handoff', () {
      // The vendored interface-lock closed-defaults set pins
      // `push_to_talk: preflight_fails_to_text_or_handoff` — the fixture adapter
      // must hold that closed set independently of the app policy file (T095).
      final MediaPreflightOutcome outcome =
          preflight.preflight(MediaRequestKind.pushToTalk);
      expect(outcome.admitted, isFalse);
      expect(
        outcome.route,
        anyOf(equals(PreflightRoute.text), equals(PreflightRoute.handoff)),
        reason: 'interface-lock: push_to_talk ⇒ preflight_fails_to_text_or_handoff',
      );
    });
  });

  group('determinism — the preflight is a pure fail-closed decision', () {
    test('repeated preflights of the same kind yield an equal outcome', () {
      for (final MediaRequestKind kind in _allMediaRequestKinds) {
        final MediaPreflightOutcome a = preflight.preflight(kind);
        final MediaPreflightOutcome b = preflight.preflight(kind);
        expect(a.admitted, b.admitted, reason: '$kind admission is deterministic');
        expect(a.route, b.route, reason: '$kind route is deterministic');
      }
    });
  });
}
