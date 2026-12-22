import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:formula_uno/features/race/data/lap_local_store.dart';
import 'package:formula_uno/features/race/domain/lap_record.dart';
import 'package:formula_uno/features/sync/data/sync_api_dtos.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart' show Database;

import '../../support/test_database.dart';

final _uuidV4 = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$');

LapLocalStore storeWithClock(Database database, List<DateTime> instants) {
  var next = 0;
  return LapLocalStore(database, now: () => instants[next++]);
}

void main() {
  test('saves the lap as pending with a v4 uuid and recorded_at', () async {
    final instant = DateTime.utc(2026, 12, 21, 18, 25, 1, 123);
    final store = LapLocalStore(await openTestDatabase(), now: () => instant);
    final lap = await store.savePendingLap(driverId: 'drv-01', trackId: 'trk-andes', lapMs: 78532);
    expect(lap.id, matches(_uuidV4));
    expect(lap.syncStatus, SyncStatus.pending);
    expect(lap.recordedAt, instant);
    expect(await store.pendingLaps(), [lap]);
    expect(await store.pendingCount(), 1);
  });

  test('lap survives closing and reopening the database file', () async {
    final directory = await Directory.systemTemp.createTemp('formula_uno_test');
    final path = p.join(directory.path, 'laps.db');
    final firstSession = await openTestDatabase(path: path);
    final saved = await LapLocalStore(firstSession).savePendingLap(
      driverId: 'drv-03',
      trackId: 'trk-costa',
      lapMs: 91000,
    );
    await firstSession.close();
    final secondSession = await openTestDatabase(path: path);
    expect(await LapLocalStore(secondSession).pendingLaps(), [saved]);
    await secondSession.close();
    await directory.delete(recursive: true);
  });

  test('pendingLaps returns only pending laps ordered by recorded_at', () async {
    final database = await openTestDatabase();
    final store = storeWithClock(database, [
      DateTime.utc(2026, 12, 21, 10, 0, 2),
      DateTime.utc(2026, 12, 21, 10, 0, 1),
      DateTime.utc(2026, 12, 21, 10, 0, 3),
    ]);
    final later = await store.savePendingLap(driverId: 'drv-01', trackId: 'trk-andes', lapMs: 80000);
    final earlier = await store.savePendingLap(driverId: 'drv-01', trackId: 'trk-andes', lapMs: 81000);
    final synced = await store.savePendingLap(driverId: 'drv-01', trackId: 'trk-andes', lapMs: 82000);
    await store.applyBatchResults(
      [LapItemResult(id: synced.id, status: LapItemStatus.accepted)],
      DateTime.utc(2026, 12, 21, 11),
    );
    expect(await store.pendingLaps(), [earlier, later]);
  });

  test('applyBatchResults marks accepted and duplicate as synced and rejected with reason', () async {
    final store = LapLocalStore(await openTestDatabase());
    final accepted = await store.savePendingLap(driverId: 'drv-01', trackId: 'trk-andes', lapMs: 80000);
    final duplicate = await store.savePendingLap(driverId: 'drv-02', trackId: 'trk-andes', lapMs: 81000);
    final rejected = await store.savePendingLap(driverId: 'drv-04', trackId: 'trk-andes', lapMs: 35000);
    final syncedAt = DateTime.utc(2026, 12, 21, 12);
    await store.applyBatchResults(
      [
        LapItemResult(id: accepted.id, status: LapItemStatus.accepted),
        LapItemResult(id: duplicate.id, status: LapItemStatus.duplicate),
        LapItemResult(
          id: rejected.id,
          status: LapItemStatus.rejected,
          reason: 'lap_too_fast',
        ),
      ],
      syncedAt,
    );
    final recent = {for (final lap in await store.recentLaps()) lap.id: lap};
    expect(recent[accepted.id]!.syncStatus, SyncStatus.synced);
    expect(recent[accepted.id]!.syncedAt, syncedAt);
    expect(recent[duplicate.id]!.syncStatus, SyncStatus.synced);
    expect(recent[rejected.id]!.syncStatus, SyncStatus.rejected);
    expect(recent[rejected.id]!.rejectCode, 'lap_too_fast');
    expect(await store.unsyncedLapsForTrack('trk-andes'), [recent[rejected.id]]);
  });

  test('laps without a result and unknown ids are left untouched', () async {
    final store = LapLocalStore(await openTestDatabase());
    final lap = await store.savePendingLap(driverId: 'drv-01', trackId: 'trk-andes', lapMs: 80000);
    await store.applyBatchResults(
      [const LapItemResult(id: 'otro-id', status: LapItemStatus.accepted)],
      DateTime.utc(2026, 12, 21, 12),
    );
    expect(await store.pendingLaps(), [lap]);
  });

  test('keeps showing synced laps until a newer leaderboard is downloaded', () async {
    final store = LapLocalStore(await openTestDatabase());
    final lap = await store.savePendingLap(driverId: 'drv-01', trackId: 'trk-andes', lapMs: 80000);
    final syncedAt = DateTime.utc(2026, 12, 21, 12);
    await store.applyBatchResults([LapItemResult(id: lap.id, status: LapItemStatus.accepted)], syncedAt);
    final before = syncedAt.subtract(const Duration(minutes: 1));
    expect(await store.lapsMissingFromLeaderboard('trk-andes'), hasLength(1));
    expect(await store.lapsMissingFromLeaderboard('trk-andes', downloadedAt: before), hasLength(1));
    expect(await store.lapsMissingFromLeaderboard('trk-andes', downloadedAt: syncedAt), isEmpty);
  });
}
