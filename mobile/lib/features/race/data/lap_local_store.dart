import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../sync/data/sync_api_dtos.dart';
import '../domain/lap_record.dart';

final class LapLocalStore {
  LapLocalStore(this._database, {String Function()? generateId, DateTime Function()? now})
      : _generateId = generateId ?? _uuid.v4,
        _now = now ?? DateTime.now;

  static const _uuid = Uuid();
  static const _table = 'laps';

  final Database _database;
  final String Function() _generateId;
  final DateTime Function() _now;

  Future<LapRecord> savePendingLap({
    required String driverId,
    required String trackId,
    required int lapMs,
  }) async {
    final lap = LapRecord(
      id: _generateId(),
      driverId: driverId,
      trackId: trackId,
      lapMs: lapMs,
      recordedAt: DateTime.fromMillisecondsSinceEpoch(_now().millisecondsSinceEpoch, isUtc: true),
      syncStatus: SyncStatus.pending,
    );
    await _database.insert(_table, _toRow(lap));
    return lap;
  }

  Future<List<LapRecord>> pendingLaps() {
    return _query(
      where: 'sync_status = ?',
      whereArgs: [SyncStatus.pending.name],
      orderBy: 'recorded_at_ms ASC, id ASC',
    );
  }

  Future<int> pendingCount() async {
    final count = Sqflite.firstIntValue(await _database.rawQuery(
      'SELECT COUNT(*) FROM $_table WHERE sync_status = ?',
      [SyncStatus.pending.name],
    ));
    return count ?? 0;
  }

  Future<List<LapRecord>> recentLaps({int limit = 20}) {
    return _query(orderBy: 'recorded_at_ms DESC, id DESC', limit: limit);
  }

  Future<List<LapRecord>> unsyncedLapsForTrack(String trackId) {
    return _query(
      where: 'track_id = ? AND sync_status IN (?, ?)',
      whereArgs: [trackId, SyncStatus.pending.name, SyncStatus.rejected.name],
      orderBy: 'recorded_at_ms DESC, id DESC',
    );
  }

  Future<void> applyBatchResults(
    List<LapRecord> sentLaps,
    List<LapItemResult> results,
    DateTime syncedAt,
  ) {
    return _database.transaction((transaction) async {
      for (final result in results) {
        final lap = _lapForResult(sentLaps, result);
        if (lap == null) {
          continue;
        }
        await transaction.update(
          _table,
          _columnsForResult(result, syncedAt),
          where: 'id = ? AND sync_status = ?',
          whereArgs: [lap.id, SyncStatus.pending.name],
        );
      }
    });
  }

  LapRecord? _lapForResult(List<LapRecord> sentLaps, LapItemResult result) {
    if (result.index < 0 || result.index >= sentLaps.length) {
      return null;
    }
    final lap = sentLaps[result.index];
    final idMatches = result.id == null || result.id == lap.id;
    return idMatches ? lap : null;
  }

  Map<String, Object?> _columnsForResult(LapItemResult result, DateTime syncedAt) {
    return switch (result.status) {
      LapItemStatus.accepted || LapItemStatus.duplicate => {
          'sync_status': SyncStatus.synced.name,
          'synced_at_ms': syncedAt.millisecondsSinceEpoch,
          'reject_code': null,
          'reject_message': null,
        },
      LapItemStatus.rejected => {
          'sync_status': SyncStatus.rejected.name,
          'reject_code': result.reasonCode,
          'reject_message': result.reasonMessage,
        },
    };
  }

  Future<List<LapRecord>> _query({
    String? where,
    List<Object?>? whereArgs,
    String? orderBy,
    int? limit,
  }) async {
    final rows = await _database.query(
      _table,
      where: where,
      whereArgs: whereArgs,
      orderBy: orderBy,
      limit: limit,
    );
    return rows.map(_fromRow).toList(growable: false);
  }

  static Map<String, Object?> _toRow(LapRecord lap) {
    return {
      'id': lap.id,
      'driver_id': lap.driverId,
      'track_id': lap.trackId,
      'lap_ms': lap.lapMs,
      'recorded_at_ms': lap.recordedAt.millisecondsSinceEpoch,
      'sync_status': lap.syncStatus.name,
      'reject_code': lap.rejectCode,
      'reject_message': lap.rejectMessage,
      'synced_at_ms': lap.syncedAt?.millisecondsSinceEpoch,
    };
  }

  static LapRecord _fromRow(Map<String, Object?> row) {
    final syncedAtMs = row['synced_at_ms'] as int?;
    return LapRecord(
      id: row['id']! as String,
      driverId: row['driver_id']! as String,
      trackId: row['track_id']! as String,
      lapMs: row['lap_ms']! as int,
      recordedAt: DateTime.fromMillisecondsSinceEpoch(row['recorded_at_ms']! as int, isUtc: true),
      syncStatus: SyncStatus.values.byName(row['sync_status']! as String),
      rejectCode: row['reject_code'] as String?,
      rejectMessage: row['reject_message'] as String?,
      syncedAt: syncedAtMs == null ? null : DateTime.fromMillisecondsSinceEpoch(syncedAtMs, isUtc: true),
    );
  }
}
