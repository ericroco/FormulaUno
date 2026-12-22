import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:formula_uno/core/catalog/race_catalog.dart';
import 'package:formula_uno/features/race/data/lap_local_store.dart';
import 'package:formula_uno/features/race/domain/lap_record.dart';
import 'package:formula_uno/features/race/domain/lap_simulator.dart';
import 'package:formula_uno/features/race/ui/race_controller.dart';
import 'package:formula_uno/features/race/ui/race_ui_state.dart';
import 'package:formula_uno/features/settings/data/settings_store.dart';

import '../../support/fake_race_scene_controller.dart';
import '../../support/manual_timer.dart';
import '../../support/test_database.dart';

final class RaceHarness {
  RaceHarness._(this.controller, this.laps, this.settings, this.scene, this.timers);

  final RaceController controller;
  final LapLocalStore laps;
  final SettingsStore settings;
  final FakeRaceSceneController scene;
  final ManualTimerFactory timers;

  static Future<RaceHarness> create() async {
    final database = await openTestDatabase();
    final laps = LapLocalStore(database);
    final settings = SettingsStore(database);
    final scene = FakeRaceSceneController();
    final timers = ManualTimerFactory();
    final controller = RaceController(
      lapStore: laps,
      settings: settings,
      simulator: LapSimulator(random: Random(7)),
      scene: scene,
      timerFactory: timers.call,
    );
    return RaceHarness._(controller, laps, settings, scene, timers);
  }

  int get ticksPerLap => lapReplayDuration.inMilliseconds ~/ raceTickInterval.inMilliseconds;
}

void main() {
  test('register is disabled until the car crosses the finish line', () async {
    final harness = await RaceHarness.create();
    final controller = harness.controller;
    controller.startLap();
    expect(controller.state.phase, RacePhase.running);
    expect(controller.state.canRegister, isFalse);
    expect(await controller.registerLap(), isNull);
    harness.timers.last.fire(harness.ticksPerLap - 1);
    expect(controller.state.phase, RacePhase.running);
    expect(controller.state.clockMs, lessThan(controller.state.plan!.targetLapMs));
    harness.timers.last.fire();
    expect(controller.state.phase, RacePhase.finished);
    expect(controller.state.clockMs, controller.state.plan!.targetLapMs);
    expect(harness.timers.last.isActive, isFalse);
  });

  test('finishing saves the lap as pending and drives the 3D animation', () async {
    final harness = await RaceHarness.create();
    final controller = harness.controller;
    controller.selectDriver(raceDrivers[2]);
    controller.selectTrack(raceTracks[3]);
    controller.startLap();
    final plan = controller.state.plan!;
    harness.timers.last.fire(harness.ticksPerLap);
    final lap = await controller.registerLap();
    expect(lap, isNotNull);
    expect(lap!.lapMs, plan.targetLapMs);
    expect(lap.driverId, raceDrivers[2].id);
    expect(lap.trackId, raceTracks[3].id);
    expect(lap.syncStatus, SyncStatus.pending);
    expect(harness.scene.startCalls, 1);
    expect(harness.scene.stopCalls, 1);
    expect(controller.state.phase, RacePhase.idle);
    expect(controller.state.pendingCount, 1);
  });

  test('a double tap on register saves a single lap', () async {
    final harness = await RaceHarness.create();
    final controller = harness.controller;
    controller.startLap();
    harness.timers.last.fire(harness.ticksPerLap);
    final first = controller.registerLap();
    final second = controller.registerLap();
    expect(controller.state.phase, RacePhase.saving);
    expect(await second, isNull);
    expect(await first, isNotNull);
    expect(await harness.laps.pendingCount(), 1);
  });

  test('driver and track are frozen while the lap is running', () async {
    final harness = await RaceHarness.create();
    final controller = harness.controller;
    controller.startLap();
    controller.selectDriver(raceDrivers.last);
    controller.selectTrack(raceTracks.last);
    expect(controller.state.driver, raceDrivers.first);
    expect(controller.state.track, raceTracks.first);
  });

  test('the corrupt demo lap only works when the toggle is enabled', () async {
    final harness = await RaceHarness.create();
    final controller = harness.controller;
    await controller.refresh();
    expect(await controller.registerCorruptDemoLap(), isNull);
    await harness.settings.saveDemoCorruptLapEnabled(true);
    await controller.refresh();
    final lap = await controller.registerCorruptDemoLap();
    expect(lap!.lapMs, corruptDemoLapMs);
    expect(await harness.laps.pendingCount(), 1);
  });

  test('a failed refresh after saving does not report the lap as lost', () async {
    final settingsDatabase = await openTestDatabase();
    final laps = LapLocalStore(await openTestDatabase());
    final timers = ManualTimerFactory();
    final controller = RaceController(
      lapStore: laps,
      settings: SettingsStore(settingsDatabase),
      simulator: LapSimulator(random: Random(7)),
      scene: FakeRaceSceneController(),
      timerFactory: timers.call,
    );
    controller.startLap();
    timers.last.fire(lapReplayDuration.inMilliseconds ~/ raceTickInterval.inMilliseconds);
    await settingsDatabase.close();

    expect(await controller.registerLap(), isNotNull);

    expect(controller.state.phase, RacePhase.idle);
    expect(controller.state.errorMessage, contains('se guardó'));
    expect(await laps.pendingCount(), 1);
  });
}
