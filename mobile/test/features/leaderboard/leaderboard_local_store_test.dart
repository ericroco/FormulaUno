import 'package:flutter_test/flutter_test.dart';
import 'package:formula_uno/features/leaderboard/data/leaderboard_local_store.dart';
import 'package:formula_uno/features/leaderboard/domain/leaderboard_entry.dart';
import 'package:formula_uno/features/leaderboard/domain/leaderboard_snapshot.dart';

import '../../support/test_database.dart';

LeaderboardEntry entry(int position, String driverId, int bestLapMs) {
  return LeaderboardEntry(
    position: position,
    driverId: driverId,
    driverName: 'Piloto $driverId',
    teamName: 'Equipo',
    bestLapMs: bestLapMs,
    bestLapId: 'lap-$position',
    lapCount: 1,
    points: position == 1 ? 25 : 18,
  );
}

void main() {
  test('replaceTrackSnapshot replaces only that track and stores the cursor', () async {
    final store = LeaderboardLocalStore(await openTestDatabase());
    final syncedAt = DateTime.utc(2026, 12, 21, 18, 40);
    await store.replaceTrackSnapshot(
      snapshot: LeaderboardSnapshot(trackId: 'costa-azul', changed: true, cursor: 'c-costa', entries: [entry(1, 'kenji-morioka', 90000)]),
      syncedAt: syncedAt,
    );
    await store.replaceTrackSnapshot(
      snapshot: LeaderboardSnapshot(trackId: 'valle-andino', changed: true, cursor: 'c1', entries: [entry(1, 'lucia-ferran', 78000)]),
      syncedAt: syncedAt,
    );
    await store.replaceTrackSnapshot(
      snapshot: LeaderboardSnapshot(
        trackId: 'valle-andino',
        changed: true,
        cursor: 'c2',
        entries: [entry(2, 'lucia-ferran', 78000), entry(1, 'tomas-ibarra', 77000)],
      ),
      syncedAt: syncedAt,
    );
    final valle = await store.entriesForTrack('valle-andino');
    expect(valle.map((row) => row.driverId), ['tomas-ibarra', 'lucia-ferran']);
    expect(await store.cursorForTrack('valle-andino'), 'c2');
    expect(await store.entriesForTrack('costa-azul'), hasLength(1));
    expect(await store.lastSyncedAt('valle-andino'), syncedAt);
  });

  test('advanceCursor keeps the rows untouched', () async {
    final store = LeaderboardLocalStore(await openTestDatabase());
    await store.replaceTrackSnapshot(
      snapshot: LeaderboardSnapshot(trackId: 'valle-andino', changed: true, cursor: 'c1', entries: [entry(1, 'lucia-ferran', 78000)]),
      syncedAt: DateTime.utc(2026, 12, 21, 18),
    );
    await store.advanceCursor(trackId: 'valle-andino', cursor: 'c9', syncedAt: DateTime.utc(2026, 12, 21, 19));
    expect(await store.cursorForTrack('valle-andino'), 'c9');
    expect(await store.entriesForTrack('valle-andino'), [entry(1, 'lucia-ferran', 78000)]);
    expect(await store.lastSyncedAt('valle-andino'), DateTime.utc(2026, 12, 21, 19));
  });

  test('a snapshot without cursor clears rows but remembers the sync time', () async {
    final store = LeaderboardLocalStore(await openTestDatabase());
    await store.replaceTrackSnapshot(
      snapshot: LeaderboardSnapshot(trackId: 'valle-andino', changed: true, cursor: 'c1', entries: [entry(1, 'lucia-ferran', 78000)]),
      syncedAt: DateTime.utc(2026, 12, 21, 18),
    );
    await store.replaceTrackSnapshot(
      snapshot: const LeaderboardSnapshot(trackId: 'valle-andino', changed: true, cursor: null, entries: []),
      syncedAt: DateTime.utc(2026, 12, 21, 20),
    );
    expect(await store.entriesForTrack('valle-andino'), isEmpty);
    expect(await store.cursorForTrack('valle-andino'), isNull);
    expect(await store.lastSyncedAt('valle-andino'), DateTime.utc(2026, 12, 21, 20));
  });
}
