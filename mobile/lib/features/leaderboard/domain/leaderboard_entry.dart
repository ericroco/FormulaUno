import 'package:flutter/foundation.dart';

@immutable
final class LeaderboardEntry {
  const LeaderboardEntry({
    required this.position,
    required this.driverId,
    required this.bestLapMs,
    required this.points,
    this.isProvisional = false,
  });

  final int position;
  final String driverId;
  final int bestLapMs;
  final int points;
  final bool isProvisional;

  @override
  bool operator ==(Object other) {
    return other is LeaderboardEntry &&
        other.position == position &&
        other.driverId == driverId &&
        other.bestLapMs == bestLapMs &&
        other.points == points &&
        other.isProvisional == isProvisional;
  }

  @override
  int get hashCode => Object.hash(position, driverId, bestLapMs, points, isProvisional);
}
