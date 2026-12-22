import 'dart:math';

import 'package:flutter/foundation.dart';

const lapReplayDuration = Duration(seconds: 8);
const minimumSimulatedLapMs = 60000;
const maximumSimulatedLapMs = 95000;

@immutable
final class LapPlan {
  const LapPlan({
    required this.driverId,
    required this.trackId,
    required this.targetLapMs,
  });

  final String driverId;
  final String trackId;
  final int targetLapMs;

  double progressAt(Duration elapsed) {
    final ratio = elapsed.inMicroseconds / lapReplayDuration.inMicroseconds;
    return ratio.clamp(0.0, 1.0).toDouble();
  }

  int simulatedMsAt(Duration elapsed) => (targetLapMs * progressAt(elapsed)).round();

  bool isFinishedAt(Duration elapsed) => elapsed >= lapReplayDuration;
}

final class LapSimulator {
  LapSimulator({Random? random}) : _random = random ?? Random();

  final Random _random;

  LapPlan planLap({required String driverId, required String trackId}) {
    const possibleTimes = maximumSimulatedLapMs - minimumSimulatedLapMs + 1;
    return LapPlan(
      driverId: driverId,
      trackId: trackId,
      targetLapMs: minimumSimulatedLapMs + _random.nextInt(possibleTimes),
    );
  }
}
