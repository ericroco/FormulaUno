import 'package:flutter/foundation.dart';

import 'leaderboard_entry.dart';

@immutable
final class LeaderboardSnapshot {
  const LeaderboardSnapshot({
    required this.trackId,
    required this.changed,
    required this.serverTime,
    required this.entries,
  });

  final String trackId;
  final bool changed;
  final String serverTime;
  final List<LeaderboardEntry> entries;
}
