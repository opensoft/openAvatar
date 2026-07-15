// The XF_LAB developer harness entrypoint — the three M0 harness controls (T042
// — US1 / M0; contracts/shell-and-ui.md § Keyboard focus note; FR-031).
//
// COMPILED OUT OF PRODUCTION: this is the DEV harness entrypoint, distinct from
// the production `main.dart` (a US5 task, T088 — NOT created now). It is gated by
// the `XF_LAB` compile-out ([_kXfLab] via `bool.fromEnvironment`): the harness
// runs only when built with `--dart-define=XF_LAB=true`; the production build
// never compiles this surface, and gate (vii) asserts it absent. The full lab
// harness (latency/failure injection, viewport switch, pseudo-locale + reduced-
// motion toggles, event scrub) is US5/F4 — this M0 slice ships exactly THREE
// controls:
//   1. SCENARIO SELECTOR over the vendored deterministic seeds — the fixture-
//      replay seam, wired as a `sessionScenarioProvider` OVERRIDE per selection.
//   2. EVENT STEP-BY-SEQUENCE — folds the next ordered `InboundFrame` through the
//      thin Notifier's `reduce` (`stepNext`), or all at once (`stepAll`).
//   3. EMITTED-EVENT INSPECTOR — the running log of `Effect` descriptors the
//      reducer emitted per step (never executed here — descriptors only).
//
// The seeds are the VENDORED deterministic fixtures (read-only assets); the
// harness loads them from disk through the SAME pure surfaces the gates use (the
// fixture loader → `m0FramesFromSeed`), never ad-hoc YAML traversal.
library;

import 'dart:io' show Directory, File;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:yaml/yaml.dart' show loadYaml;

import 'package:avc_contracts/fixtures/fixtures.dart';
import 'package:avc_session/avc_session.dart';

import 'adaptive_avatar_shell.dart';
import 'session_notifier.dart';

/// The `XF_LAB` compile-out switch. The harness runs ONLY when built with
/// `--dart-define=XF_LAB=true`; production never sets it (gate vii asserts the
/// harness absent).
const bool _kXfLab = bool.fromEnvironment('XF_LAB');

/// An optional starting scenario id (`--dart-define=XF_LAB_SCENARIO=...`).
const String _kInitialScenario =
    String.fromEnvironment('XF_LAB_SCENARIO', defaultValue: 'offline-acceptance');

void main() {
  assert(
    _kXfLab,
    'main_lab is the XF_LAB dev harness; build it with --dart-define=XF_LAB=true '
    '(production uses main.dart — a US5 task — and never compiles this surface).',
  );
  runApp(const ProviderScope(child: _LabApp()));
}

/// One selectable harness scenario: a named vendored deterministic seed reduced
/// to its ordered [InboundFrame]s (via `m0FramesFromSeed`).
class LabScenario {
  const LabScenario({required this.id, required this.frames});

  final String id;
  final List<InboundFrame> frames;
}

/// Load every vendored deterministic seed as a [LabScenario], resolving the
/// seeds directory across the desktop run working directories (app-root or the
/// `packages/app` package dir), mirroring the gate (iii) runner's candidates.
Future<List<LabScenario>> loadDeterministicScenarios() async {
  const List<String> candidates = <String>[
    'packages/avc_contracts/assets/contract-v1.8/examples/avatar-first-ui/fixtures/deterministic',
    '../avc_contracts/assets/contract-v1.8/examples/avatar-first-ui/fixtures/deterministic',
    '../../packages/avc_contracts/assets/contract-v1.8/examples/avatar-first-ui/fixtures/deterministic',
  ];
  Directory? dir;
  for (final String candidate in candidates) {
    if (Directory(candidate).existsSync()) {
      dir = Directory(candidate);
      break;
    }
  }
  if (dir == null) {
    return const <LabScenario>[];
  }

  final List<File> files = dir
      .listSync()
      .whereType<File>()
      .where((File f) => f.path.endsWith('.yaml'))
      .toList()
    ..sort((File a, File b) => a.path.compareTo(b.path));

  const FixtureLoader loader = FixtureLoader();
  final List<LabScenario> scenarios = <LabScenario>[];
  for (final File file in files) {
    final Object? doc = loadYaml(file.readAsStringSync());
    final FixtureRecord record = loader.loadUiExampleFixture(doc);
    final FixturePayload payload = record.payload;
    if (payload is! SeedPayload) {
      continue; // not a deterministic seed
    }
    scenarios.add(
      LabScenario(id: record.id, frames: m0FramesFromSeed(payload)),
    );
  }
  return scenarios;
}

class _LabApp extends StatelessWidget {
  const _LabApp();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Avatar Client Lab — XF_LAB harness',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(brightness: Brightness.dark, useMaterial3: true),
      home: FutureBuilder<List<LabScenario>>(
        future: loadDeterministicScenarios(),
        builder: (BuildContext context, AsyncSnapshot<List<LabScenario>> snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          }
          final List<LabScenario> scenarios = snap.data ?? const <LabScenario>[];
          if (scenarios.isEmpty) {
            return const Scaffold(
              body: Center(
                child: Text('No vendored deterministic seeds found.'),
              ),
            );
          }
          return _LabHome(scenarios: scenarios);
        },
      ),
    );
  }
}

/// Holds the current scenario selection; a keyed [ProviderScope] re-initializes
/// the thin Notifier with the selected seed's frames (the OVERRIDE seam).
class _LabHome extends StatefulWidget {
  const _LabHome({required this.scenarios});

  final List<LabScenario> scenarios;

  @override
  State<_LabHome> createState() => _LabHomeState();
}

class _LabHomeState extends State<_LabHome> {
  late int _selected = _initialIndex();

  int _initialIndex() {
    final int i =
        widget.scenarios.indexWhere((LabScenario s) => s.id.contains(_kInitialScenario));
    return i >= 0 ? i : 0;
  }

  @override
  Widget build(BuildContext context) {
    final LabScenario scenario = widget.scenarios[_selected];
    return ProviderScope(
      // Re-key on selection so the Notifier re-builds from the new scenario.
      key: ValueKey<String>('scenario-${scenario.id}'),
      overrides: <Override>[
        // THE fixture-replay seam: override the scenario provider with the
        // selected vendored seed's ordered frames.
        sessionScenarioProvider.overrideWithValue(scenario.frames),
      ],
      child: _LabBody(
        scenarios: widget.scenarios,
        selected: _selected,
        onSelect: (int i) => setState(() => _selected = i),
      ),
    );
  }
}

class _LabBody extends ConsumerStatefulWidget {
  const _LabBody({
    required this.scenarios,
    required this.selected,
    required this.onSelect,
  });

  final List<LabScenario> scenarios;
  final int selected;
  final ValueChanged<int> onSelect;

  @override
  ConsumerState<_LabBody> createState() => _LabBodyState();
}

class _LabBodyState extends ConsumerState<_LabBody> {
  /// The running emitted-event log — appended each step (the inspector's source).
  final List<String> _emittedLog = <String>[];

  @override
  Widget build(BuildContext context) {
    // Append each step's emitted effects to the running inspector log.
    ref.listen<SessionRun>(sessionRunProvider, (SessionRun? prev, SessionRun next) {
      if (next.lastEffects.isEmpty) return;
      setState(() {
        for (final Effect e in next.lastEffects) {
          _emittedLog.add('#${next.cursor}  ${e.runtimeType}: $e');
        }
      });
    });

    final SessionRun run = ref.watch(sessionRunProvider);
    final AvatarPresentationState avatarState =
        ref.watch(avatarPresentationProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Avatar Client Lab — XF_LAB (M0)')),
      body: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          // The live rendered surface (the minimal M0 shell).
          Expanded(
            flex: 3,
            child: AdaptiveAvatarShell(viewState: run.viewState),
          ),
          const VerticalDivider(width: 1),
          // The three M0 harness controls.
          Expanded(
            flex: 2,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  // (1) SCENARIO SELECTOR.
                  const Text('Scenario (vendored deterministic seeds)',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  DropdownButton<int>(
                    value: widget.selected,
                    isExpanded: true,
                    items: <DropdownMenuItem<int>>[
                      for (int i = 0; i < widget.scenarios.length; i++)
                        DropdownMenuItem<int>(
                          value: i,
                          child: Text(widget.scenarios[i].id),
                        ),
                    ],
                    onChanged: (int? i) {
                      if (i != null) {
                        setState(_emittedLog.clear);
                        widget.onSelect(i);
                      }
                    },
                  ),
                  const SizedBox(height: 16),
                  // (2) EVENT STEP-BY-SEQUENCE.
                  Text('Step ${run.cursor} / ${run.total}',
                      style: const TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    children: <Widget>[
                      FilledButton(
                        onPressed: run.hasNext
                            ? () =>
                                ref.read(sessionRunProvider.notifier).stepNext()
                            : null,
                        child: const Text('Step'),
                      ),
                      OutlinedButton(
                        onPressed: run.hasNext
                            ? () =>
                                ref.read(sessionRunProvider.notifier).stepAll()
                            : null,
                        child: const Text('Step all'),
                      ),
                      OutlinedButton(
                        onPressed: () {
                          ref.read(sessionRunProvider.notifier).reset();
                          setState(_emittedLog.clear);
                        },
                        child: const Text('Reset'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text('avatar: ${avatarState.name}'),
                  const SizedBox(height: 16),
                  // (3) EMITTED-EVENT INSPECTOR.
                  const Text('Emitted effects (descriptors)',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  Expanded(
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(8),
                      color: const Color(0xFF10131A),
                      child: _emittedLog.isEmpty
                          ? const Text('(none emitted yet)')
                          : ListView(
                              children: <Widget>[
                                for (final String line in _emittedLog)
                                  Text(line,
                                      style: const TextStyle(fontSize: 12)),
                              ],
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
