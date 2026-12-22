import 'package:sqflite/sqflite.dart';

import '../domain/leaderboard_entry.dart';
import '../domain/leaderboard_snapshot.dart';

final class LeaderboardLocalStore {
  LeaderboardLocalStore(this._database);

  static const _entriesTable = 'leaderboard_entries';
  static const _syncStateTable = 'track_sync_state';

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

  Future<String?> serverTimeForTrack(String trackId) async {
    final row = await _syncStateRow(trackId);
    return row?['server_time'] as String?;
  }

  Future<DateTime?> lastSyncedAt(String trackId) async {
    final row = await _syncStateRow(trackId);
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
      await _writeServerTime(transaction, snapshot.trackId, snapshot.serverTime, syncedAt);
    });
  }

  Future<void> saveServerTime({
    required String trackId,
    required String serverTime,
    required DateTime syncedAt,
  }) {
    return _writeServerTime(_database, trackId, serverTime, syncedAt);
  }

  Future<Map<String, Object?>?> _syncStateRow(String trackId) async {
    final rows = await _database.query(
      _syncStateTable,
      where: 'track_id = ?',
      whereArgs: [trackId],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first;
  }

  static Future<void> _writeServerTime(
    DatabaseExecutor executor,
    String trackId,
    String serverTime,
    DateTime syncedAt,
  ) async {
    await executor.insert(
      _syncStateTable,
      {
        'track_id': trackId,
        'server_time': serverTime,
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
      'best_lap_ms': entry.bestLapMs,
      'points': entry.points,
    };
  }

  static LeaderboardEntry _entryFromRow(Map<String, Object?> row) {
    return LeaderboardEntry(
      position: row['position']! as int,
      driverId: row['driver_id']! as String,
      bestLapMs: row['best_lap_ms']! as int,
      points: row['points']! as int,
    );
  }
}
