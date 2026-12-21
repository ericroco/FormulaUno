import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:formula_uno/core/catalog/race_catalog.dart';
import 'package:formula_uno/features/race/domain/lap_simulator.dart';

const serverMinimumDocumentedInApiMd = 40000;

void main() {
  test('simulated laps stay above the server minimum documented in API.md', () {
    final simulator = LapSimulator(random: Random(20261221));
    for (var lapNumber = 0; lapNumber < 1000; lapNumber++) {
      final driver = raceDrivers[lapNumber % raceDrivers.length];
      final track = raceTracks[lapNumber % raceTracks.length];
      final plan = simulator.planLap(driver: driver, track: track);
      final lowestPossible = track.referenceLapMs * driver.paceFactor * LapSimulator.minimumVariation;
      final highestPossible = track.referenceLapMs * driver.paceFactor * LapSimulator.maximumVariation;
      expect(plan.targetLapMs, greaterThan(serverMinimumDocumentedInApiMd));
      expect(plan.targetLapMs, inInclusiveRange(lowestPossible.floor(), highestPossible.ceil()));
      expect(plan.driverId, driver.id);
      expect(plan.trackId, track.id);
    }
  });

  test('progress reaches 1.0 exactly at the end of the replay', () {
    const plan = LapPlan(driverId: 'lucia-ferran', trackId: 'valle-andino', targetLapMs: 78532);
    expect(plan.progressAt(Duration.zero), 0.0);
    expect(plan.progressAt(const Duration(milliseconds: 2500)), 0.5);
    expect(plan.progressAt(lapReplayDuration), 1.0);
    expect(plan.progressAt(const Duration(seconds: 9)), 1.0);
  });

  test('every lap lasts 5 real seconds and the clock reaches targetLapMs at the end', () {
    const plan = LapPlan(driverId: 'lucia-ferran', trackId: 'desierto-rojo', targetLapMs: 101200);
    expect(plan.isFinishedAt(const Duration(milliseconds: 4950)), isFalse);
    expect(plan.simulatedMsAt(const Duration(milliseconds: 4950)), lessThan(101200));
    expect(plan.isFinishedAt(lapReplayDuration), isTrue);
    expect(plan.simulatedMsAt(lapReplayDuration), 101200);
  });
}
