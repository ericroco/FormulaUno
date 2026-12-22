import 'package:flutter_test/flutter_test.dart';
import 'package:formula_uno/features/leaderboard/data/leaderboard_local_store.dart';
import 'package:formula_uno/features/leaderboard/domain/leaderboard_entry.dart';
import 'package:formula_uno/features/leaderboard/domain/leaderboard_snapshot.dart';

import '../../support/test_database.dart';

LeaderboardEntry entry(int position, String driverId, int bestLapMs) {
  return LeaderboardEntry(
    position: position,
    driverId: driverId,
    bestLapMs: bestLapMs,
    points: position == 1 ? 25 : 18,
  );
}

void main() {
  test('replaceTrackSnapshot replaces only that track and stores the cursor', () async {
    final store = LeaderboardLocalStore(await openTestDatabase());
    final syncedAt = DateTime.utc(2026, 12, 21, 18, 40);
    await store.replaceTrackSnapshot(
      snapshot: LeaderboardSnapshot(trackId: 'trk-costa', changed: true, serverTime: 'c-costa', entries: [entry(1, 'drv-03', 90000)]),
      syncedAt: syncedAt,
    );
    await store.replaceTrackSnapshot(
      snapshot: LeaderboardSnapshot(trackId: 'trk-andes', changed: true, serverTime: 'c1', entries: [entry(1, 'drv-01', 78000)]),
      syncedAt: syncedAt,
    );
    await store.replaceTrackSnapshot(
      snapshot: LeaderboardSnapshot(
        trackId: 'trk-andes',
        changed: true,
        serverTime: 'c2',
        entries: [entry(2, 'drv-01', 78000), entry(1, 'drv-02', 77000)],
      ),
      syncedAt: syncedAt,
    );
    final valle = await store.entriesForTrack('trk-andes');
    expect(valle.map((row) => row.driverId), ['drv-02', 'drv-01']);
    expect(await store.serverTimeForTrack('trk-andes'), 'c2');
    expect(await store.entriesForTrack('trk-costa'), hasLength(1));
    expect(await store.lastSyncedAt('trk-andes'), syncedAt);
  });

  test('saveServerTime keeps the rows untouched', () async {
    final store = LeaderboardLocalStore(await openTestDatabase());
    await store.replaceTrackSnapshot(
      snapshot: LeaderboardSnapshot(trackId: 'trk-andes', changed: true, serverTime: 'c1', entries: [entry(1, 'drv-01', 78000)]),
      syncedAt: DateTime.utc(2026, 12, 21, 18),
    );
    await store.saveServerTime(trackId: 'trk-andes', serverTime: 'c9', syncedAt: DateTime.utc(2026, 12, 21, 19));
    expect(await store.serverTimeForTrack('trk-andes'), 'c9');
    expect(await store.entriesForTrack('trk-andes'), [entry(1, 'drv-01', 78000)]);
    expect(await store.lastSyncedAt('trk-andes'), DateTime.utc(2026, 12, 21, 19));
  });
}
