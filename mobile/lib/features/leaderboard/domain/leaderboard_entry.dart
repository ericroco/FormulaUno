import 'package:flutter/foundation.dart';

@immutable
final class LeaderboardEntry {
  const LeaderboardEntry({
    required this.position,
    required this.driverId,
    required this.driverName,
    required this.teamName,
    required this.bestLapMs,
    required this.bestLapId,
    required this.lapCount,
    required this.points,
  });

  final int position;
  final String driverId;
  final String driverName;
  final String teamName;
  final int bestLapMs;
  final String bestLapId;
  final int lapCount;
  final int points;

  @override
  bool operator ==(Object other) {
    return other is LeaderboardEntry &&
        other.position == position &&
        other.driverId == driverId &&
        other.driverName == driverName &&
        other.teamName == teamName &&
        other.bestLapMs == bestLapMs &&
        other.bestLapId == bestLapId &&
        other.lapCount == lapCount &&
        other.points == points;
  }

  @override
  int get hashCode => Object.hash(
        position,
        driverId,
        driverName,
        teamName,
        bestLapMs,
        bestLapId,
        lapCount,
        points,
      );
}
