import 'package:flutter/foundation.dart';

import 'leaderboard_entry.dart';

@immutable
final class LeaderboardSnapshot {
  const LeaderboardSnapshot({
    required this.trackId,
    required this.changed,
    required this.cursor,
    required this.entries,
  });

  final String trackId;
  final bool changed;
  final String? cursor;
  final List<LeaderboardEntry> entries;
}
