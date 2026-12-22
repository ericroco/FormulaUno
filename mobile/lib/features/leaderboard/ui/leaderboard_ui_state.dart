import 'package:flutter/foundation.dart';

import '../../race/domain/lap_record.dart';
import '../domain/leaderboard_entry.dart';

@immutable
final class LeaderboardUiState {
  const LeaderboardUiState({
    required this.trackId,
    this.entries = const [],
    this.unsyncedLaps = const [],
    this.lastSyncedAt,
    this.isLoading = false,
  });

  final String trackId;
  final List<LeaderboardEntry> entries;
  final List<LapRecord> unsyncedLaps;
  final DateTime? lastSyncedAt;
  final bool isLoading;

  LeaderboardUiState copyWith({
    String? trackId,
    List<LeaderboardEntry>? entries,
    List<LapRecord>? unsyncedLaps,
    DateTime? lastSyncedAt,
    bool clearLastSyncedAt = false,
    bool? isLoading,
  }) {
    return LeaderboardUiState(
      trackId: trackId ?? this.trackId,
      entries: entries ?? this.entries,
      unsyncedLaps: unsyncedLaps ?? this.unsyncedLaps,
      lastSyncedAt: clearLastSyncedAt ? null : lastSyncedAt ?? this.lastSyncedAt,
      isLoading: isLoading ?? this.isLoading,
    );
  }
}
