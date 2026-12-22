import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:formula_uno/features/race/domain/lap_simulator.dart';

void main() {
  test('simulated laps last between 60000 and 95000 ms', () {
    final simulator = LapSimulator(random: Random(20261221));
    for (var lapNumber = 0; lapNumber < 1000; lapNumber++) {
      final plan = simulator.planLap(driverId: 'drv-01', trackId: 'trk-costa');
      expect(plan.targetLapMs, inInclusiveRange(60000, 95000));
      expect(plan.driverId, 'drv-01');
      expect(plan.trackId, 'trk-costa');
    }
  });

  test('the accelerated clock reaches the lap time after 8 real seconds', () {
    const plan = LapPlan(driverId: 'drv-01', trackId: 'trk-andes', targetLapMs: 78532);
    expect(lapReplayDuration, const Duration(seconds: 8));
    expect(plan.progressAt(Duration.zero), 0.0);
    expect(plan.progressAt(const Duration(seconds: 4)), 0.5);
    expect(plan.isFinishedAt(const Duration(milliseconds: 7950)), isFalse);
    expect(plan.simulatedMsAt(const Duration(milliseconds: 7950)), lessThan(78532));
    expect(plan.isFinishedAt(lapReplayDuration), isTrue);
    expect(plan.simulatedMsAt(const Duration(seconds: 12)), 78532);
  });
}
