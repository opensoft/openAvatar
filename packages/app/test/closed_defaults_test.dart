// Closed-default tests (T091 — US6; FR-034; spec.md § User Story 6 acceptance 2;
// contracts/shell-and-ui.md § Service-intake workflow).
//
// Settled law (exact): each deferred capability keeps a FAIL-CLOSED default when
// unspecified —
//   * web offline drafts DISABLED;
//   * attachments REFERENCE-ONLY;
//   * a second concurrent instance DENIED;
//   * any reserved mode / gate PREFLIGHT-FAILS to text-or-handoff.
// Unspecified ⇒ closed: absent an explicit enablement, every deferred capability
// defaults to its closed posture. (T063's offline-draft-desktop / web-closed-
// default sub-path is coupled to this policy and completes WITH it — the recorded
// US3→US6 forward edge collapses here.)
//
// TDD posture (LAW — authored RED-first): the closed-default policy is
// `package:app/policy/closed_defaults.dart` (`ClosedDefaultPolicy`, T095) — it
// does not exist yet, so THIS SUITE FAILS TO COMPILE (unresolved import +
// undefined `ClosedDefaultPolicy`, `AttachmentMode`, `PreflightOutcome`). T095
// makes it green. Test-only; no production code authored here. Pure policy — no
// clock/entropy/network.
library;

import 'package:flutter_test/flutter_test.dart';

// INTENDED (T095) — does not exist yet: the compile-red anchor.
import 'package:app/policy/closed_defaults.dart';

void main() {
  test('UNSPECIFIED ⇒ offline drafts DISABLED (on every platform) — FR-034', () {
    final ClosedDefaultPolicy policy = ClosedDefaultPolicy.unspecified();
    expect(policy.offlineDraftsEnabled, isFalse);
    expect(policy.offlineDraftAllowed(isWeb: false), isFalse,
        reason: 'unspecified ⇒ disabled on desktop too');
    expect(policy.offlineDraftAllowed(isWeb: true), isFalse,
        reason: 'unspecified ⇒ disabled on web');
  });

  test('WEB offline drafts stay DISABLED even when desktop enables them '
      '(web closed-default) — FR-034 / shell-and-ui.md', () {
    const ClosedDefaultPolicy desktopEnabled =
        ClosedDefaultPolicy(offlineDraftsEnabled: true);
    expect(desktopEnabled.offlineDraftAllowed(isWeb: false), isTrue,
        reason: 'desktop may enable offline drafts explicitly');
    expect(desktopEnabled.offlineDraftAllowed(isWeb: true), isFalse,
        reason: 'web offline drafts are a closed default regardless');
  });

  test('UNSPECIFIED ⇒ attachments REFERENCE-ONLY — FR-034', () {
    expect(ClosedDefaultPolicy.unspecified().attachmentMode,
        AttachmentMode.referenceOnly);
  });

  test('a SECOND concurrent instance is DENIED by default; the first is admitted '
      '— FR-034', () {
    final ClosedDefaultPolicy policy = ClosedDefaultPolicy.unspecified();
    expect(policy.admitInstance(alreadyActive: true), PreflightOutcome.denied,
        reason: 'a second concurrent instance is denied by default');
    expect(policy.admitInstance(alreadyActive: false),
        isNot(PreflightOutcome.denied),
        reason: 'the first instance is admitted');
  });

  test('a RESERVED mode/gate PREFLIGHT-FAILS to text-or-handoff, never enabled '
      '— FR-034', () {
    final ClosedDefaultPolicy policy = ClosedDefaultPolicy.unspecified();
    const List<String> reserved = <String>[
      'voice',
      'microphone',
      'push_to_talk',
      'brokered_sdp',
      'live_media_plane',
    ];
    for (final String mode in reserved) {
      final PreflightOutcome outcome = policy.preflightMode(mode);
      expect(
        outcome,
        anyOf(PreflightOutcome.fallbackToText, PreflightOutcome.handoff),
        reason: 'reserved mode "$mode" MUST preflight-fail to text-or-handoff',
      );
      expect(outcome, isNot(PreflightOutcome.enabled),
          reason: 'reserved mode "$mode" is NEVER enabled');
    }
  });

  test('a known SAFE mode preflights ENABLED (the policy is closed, not '
      'inert) — FR-034', () {
    expect(ClosedDefaultPolicy.unspecified().preflightMode('conversation'),
        PreflightOutcome.enabled);
  });
}
