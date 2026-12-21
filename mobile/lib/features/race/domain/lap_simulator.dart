import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../../core/catalog/catalog_models.dart';

const lapReplayDuration = Duration(seconds: 5);

@immutable
final class LapPlan {
  const LapPlan({
    required this.driverId,
    required this.trackId,
    required this.targetLapMs,
    this.replayDuration = lapReplayDuration,
  });

  final String driverId;
  final String trackId;
  final int targetLapMs;
  final Duration replayDuration;

  double progressAt(Duration elapsed) {
    final ratio = elapsed.inMicroseconds / replayDuration.inMicroseconds;
    return ratio.clamp(0.0, 1.0).toDouble();
  }

  int simulatedMsAt(Duration elapsed) => (targetLapMs * progressAt(elapsed)).round();

  bool isFinishedAt(Duration elapsed) => elapsed >= replayDuration;
}

final class LapSimulator {
  LapSimulator({Random? random, this.replayDuration = lapReplayDuration})
      : _random = random ?? Random();

  static const minimumVariation = 0.98;
  static const maximumVariation = 1.04;

  final Random _random;
  final Duration replayDuration;

  LapPlan planLap({required Driver driver, required Track track}) {
    final variation = minimumVariation + _random.nextDouble() * (maximumVariation - minimumVariation);
    return LapPlan(
      driverId: driver.id,
      trackId: track.id,
      targetLapMs: (track.referenceLapMs * driver.paceFactor * variation).round(),
      replayDuration: replayDuration,
    );
  }
}
