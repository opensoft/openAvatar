// Harness-side latency + failure injection (T086 — US5 / F4; FR-032).
//
// Latency and failure injection are a HARNESS-SIDE TRANSPORT DECORATION, never a
// change to the pure reducer/adapter libraries — the determinism law still binds
// the pure packages (`avc_session`, `avc_adapters_fixture`, `avc_contracts`). This
// decoration lives entirely in the app harness (compiled out of production,
// FR-031): it wraps the base ordered [InboundFrame] stream and models
//   * LATENCY as an injected VIRTUAL-CLOCK delta the harness applies when stepping
//     (a `Duration` the stepper waits before folding the next frame — a developer
//     convenience, not a wall-clock dependency in any pure package);
//   * FAILURE as a pure frame-STREAM transform (drop a frame to simulate a lost /
//     gapped event; truncate to simulate a stalled transport) — no fabricated
//     authoritative frame is minted in-app.
//
// The decoration is a pure value over the base list; the Notifier folds the
// decorated `frames` through the SAME pure `reduce` the gates use.
library;

import 'package:avc_session/avc_session.dart' show InboundFrame;

/// A harness transport failure to inject (a developer convenience over the
/// deterministic replay — never a real authority event).
enum HarnessFailureMode {
  /// No failure — the base frames replay verbatim.
  none,

  /// Drop the FIRST frame — simulates a lost/gapped inbound event (the reducer's
  /// snapshot-recovery barrier is what the developer then observes).
  dropFirst,

  /// Truncate to the first frame only — simulates a stalled transport mid-stream.
  stallAfterFirst,
}

/// A harness-side decoration over the base ordered [InboundFrame] stream, carrying
/// an injected [latency] (virtual-clock delta the stepper applies) and a
/// [failureMode] frame-stream transform. Pure value type.
class InjectingScenario {
  const InjectingScenario({
    required this.base,
    this.latency = Duration.zero,
    this.failureMode = HarnessFailureMode.none,
  });

  /// The base ordered frames (a vendored deterministic seed, loaded via the SAME
  /// fixture loader the gates use).
  final List<InboundFrame> base;

  /// The injected latency the harness stepper waits before folding the next frame
  /// (the virtual-clock delta — a developer convenience, harness-side only).
  final Duration latency;

  /// The failure to inject as a frame-stream transform.
  final HarnessFailureMode failureMode;

  /// The DECORATED frames the Notifier folds — the [failureMode] transform applied
  /// to [base]. Latency is applied by the stepper (it does not change the frames).
  List<InboundFrame> get frames {
    switch (failureMode) {
      case HarnessFailureMode.none:
        return base;
      case HarnessFailureMode.dropFirst:
        return base.isEmpty ? base : base.sublist(1);
      case HarnessFailureMode.stallAfterFirst:
        return base.isEmpty ? base : base.sublist(0, 1);
    }
  }

  InjectingScenario copyWith({
    List<InboundFrame>? base,
    Duration? latency,
    HarnessFailureMode? failureMode,
  }) =>
      InjectingScenario(
        base: base ?? this.base,
        latency: latency ?? this.latency,
        failureMode: failureMode ?? this.failureMode,
      );
}
