import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:formula_uno/core/catalog/race_catalog.dart';
import 'package:formula_uno/features/race/data/lap_local_store.dart';
import 'package:formula_uno/features/race/domain/lap_record.dart';
import 'package:formula_uno/features/race/domain/lap_simulator.dart';
import 'package:formula_uno/features/race/ui/race_controller.dart';
import 'package:formula_uno/features/race/ui/race_ui_state.dart';
import 'package:formula_uno/features/settings/data/settings_store.dart';

import '../../support/manual_timer.dart';
import '../../support/test_database.dart';

final class RaceHarness {
  RaceHarness._(this.controller, this.laps, this.settings, this.timers);

  final RaceController controller;
  final LapLocalStore laps;
  final SettingsStore settings;
  final ManualTimerFactory timers;

  static Future<RaceHarness> create() async {
    final database = await openTestDatabase();
    final laps = LapLocalStore(database);
    final settings = SettingsStore(database);
    final timers = ManualTimerFactory();
    final controller = RaceController(
      lapStore: laps,
      settings: settings,
      simulator: LapSimulator(random: Random(7)),
      timerFactory: timers.call,
    );
    return RaceHarness._(controller, laps, settings, timers);
  }

  int get ticksPerLap => lapReplayDuration.inMilliseconds ~/ raceTickInterval.inMilliseconds;
}

Future<void> waitUntilIdle(RaceController controller) async {
  final deadline = DateTime.now().add(const Duration(seconds: 5));
  while (controller.state.phase != RacePhase.idle || controller.state.recentLaps.isEmpty) {
    if (DateTime.now().isAfter(deadline)) {
      fail('la vuelta no terminó de guardarse');
    }
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

void main() {
  test('the lap is saved as pending on its own when it finishes', () async {
    final harness = await RaceHarness.create();
    final controller = harness.controller;
    controller.selectDriver(raceDrivers[2]);
    controller.selectTrack(raceTracks[1]);
    controller.startLap();
    final plan = controller.state.plan!;
    harness.timers.last.fire(harness.ticksPerLap - 1);
    expect(controller.state.phase, RacePhase.running);
    expect(await harness.laps.pendingCount(), 0);
    harness.timers.last.fire();
    expect(controller.state.phase, RacePhase.saving);
    expect(harness.timers.last.isActive, isFalse);
    expect(await controller.registerLap(), isNull);
    await waitUntilIdle(controller);
    final lap = (await harness.laps.pendingLaps()).single;
    expect(lap.lapMs, plan.targetLapMs);
    expect(lap.driverId, raceDrivers[2].id);
    expect(lap.trackId, raceTracks[1].id);
    expect(lap.syncStatus, SyncStatus.pending);
    expect(controller.state.pendingCount, 1);
    expect(controller.state.savedMessage, contains('guardada'));
  });

  test('a lap that could not be saved stays ready to register again', () async {
    final lapsDatabase = await openTestDatabase();
    final timers = ManualTimerFactory();
    final controller = RaceController(
      lapStore: LapLocalStore(lapsDatabase),
      settings: SettingsStore(await openTestDatabase()),
      simulator: LapSimulator(random: Random(7)),
      timerFactory: timers.call,
    );
    controller.startLap();
    await lapsDatabase.close();
    timers.last.fire(lapReplayDuration.inMilliseconds ~/ raceTickInterval.inMilliseconds);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(controller.state.phase, RacePhase.finished);
    expect(controller.state.canRegister, isTrue);
    expect(controller.state.errorMessage, contains('No se pudo guardar'));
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
      timerFactory: timers.call,
    );
    controller.startLap();
    await settingsDatabase.close();
    timers.last.fire(lapReplayDuration.inMilliseconds ~/ raceTickInterval.inMilliseconds);
    await Future<void>.delayed(const Duration(milliseconds: 50));

    expect(controller.state.phase, RacePhase.idle);
    expect(controller.state.errorMessage, contains('se guardó'));
    expect(await laps.pendingCount(), 1);
  });
}
