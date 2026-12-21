import 'package:sqflite/sqflite.dart';

import '../domain/leaderboard_entry.dart';
import '../domain/leaderboard_snapshot.dart';

final class LeaderboardLocalStore {
  LeaderboardLocalStore(this._database);

  static const _entriesTable = 'leaderboard_entries';
  static const _cursorsTable = 'sync_cursors';

  final Database _database;

  Future<List<LeaderboardEntry>> entriesForTrack(String trackId) async {
    final rows = await _database.query(
      _entriesTable,
      where: 'track_id = ?',
      whereArgs: [trackId],
      orderBy: 'position ASC',
    );
    return rows.map(_entryFromRow).toList(growable: false);
  }

  Future<String?> cursorForTrack(String trackId) async {
    final row = await _cursorRow(trackId);
    return row?['cursor'] as String?;
  }

  Future<DateTime?> lastSyncedAt(String trackId) async {
    final row = await _cursorRow(trackId);
    final millis = row?['last_synced_at_ms'] as int?;
    return millis == null ? null : DateTime.fromMillisecondsSinceEpoch(millis, isUtc: true);
  }

  Future<void> replaceTrackSnapshot({
    required LeaderboardSnapshot snapshot,
    required DateTime syncedAt,
  }) {
    return _database.transaction((transaction) async {
      await transaction.delete(_entriesTable, where: 'track_id = ?', whereArgs: [snapshot.trackId]);
      final batch = transaction.batch();
      for (final entry in snapshot.entries) {
        batch.insert(_entriesTable, _entryToRow(snapshot.trackId, entry));
      }
      await batch.commit(noResult: true);
      await _writeCursor(transaction, snapshot.trackId, snapshot.cursor, syncedAt);
    });
  }

  Future<void> advanceCursor({
    required String trackId,
    required String cursor,
    required DateTime syncedAt,
  }) {
    return _writeCursor(_database, trackId, cursor, syncedAt);
  }

  Future<Map<String, Object?>?> _cursorRow(String trackId) async {
    final rows = await _database.query(
      _cursorsTable,
      where: 'track_id = ?',
      whereArgs: [trackId],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first;
  }

  static Future<void> _writeCursor(
    DatabaseExecutor executor,
    String trackId,
    String? cursor,
    DateTime syncedAt,
  ) async {
    await executor.insert(
      _cursorsTable,
      {
        'track_id': trackId,
        'cursor': cursor,
        'last_synced_at_ms': syncedAt.millisecondsSinceEpoch,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  static Map<String, Object?> _entryToRow(String trackId, LeaderboardEntry entry) {
    return {
      'track_id': trackId,
      'position': entry.position,
      'driver_id': entry.driverId,
      'driver_name': entry.driverName,
      'team_name': entry.teamName,
      'best_lap_ms': entry.bestLapMs,
      'best_lap_id': entry.bestLapId,
      'lap_count': entry.lapCount,
      'points': entry.points,
    };
  }

  static LeaderboardEntry _entryFromRow(Map<String, Object?> row) {
    return LeaderboardEntry(
      position: row['position']! as int,
      driverId: row['driver_id']! as String,
      driverName: row['driver_name']! as String,
      teamName: row['team_name']! as String,
      bestLapMs: row['best_lap_ms']! as int,
      bestLapId: row['best_lap_id']! as String,
      lapCount: row['lap_count']! as int,
      points: row['points']! as int,
    );
  }
}
