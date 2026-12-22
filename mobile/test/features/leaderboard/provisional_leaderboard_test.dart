import 'package:flutter_test/flutter_test.dart';
import 'package:formula_uno/features/leaderboard/domain/leaderboard_entry.dart';
import 'package:formula_uno/features/leaderboard/domain/provisional_leaderboard.dart';
import 'package:formula_uno/features/race/domain/lap_record.dart';

LeaderboardEntry downloadedEntry(int position, String driverId, int bestLapMs) {
  return LeaderboardEntry(position: position, driverId: driverId, bestLapMs: bestLapMs, points: 0);
}

LapRecord localLap(String id, String driverId, int lapMs, {int second = 0}) {
  return LapRecord(
    id: id,
    driverId: driverId,
    trackId: 'trk-costa',
    lapMs: lapMs,
    recordedAt: DateTime.utc(2026, 1, 1, 12, 0, second),
    syncStatus: SyncStatus.pending,
  );
}

void main() {
  test('a faster local lap moves the driver up and is marked provisional', () {
    final combined = combineWithLocalLaps(
      downloaded: [downloadedEntry(1, 'drv-01', 70000), downloadedEntry(2, 'drv-02', 71000)],
      localLaps: [localLap('a', 'drv-02', 69000)],
    );
    expect(combined, const [
      LeaderboardEntry(position: 1, driverId: 'drv-02', bestLapMs: 69000, points: 25, isProvisional: true),
      LeaderboardEntry(position: 2, driverId: 'drv-01', bestLapMs: 70000, points: 18),
    ]);
  });

  test('a slower local lap does not replace the confirmed time', () {
    final combined = combineWithLocalLaps(
      downloaded: [downloadedEntry(1, 'drv-01', 70000)],
      localLaps: [localLap('a', 'drv-01', 70000), localLap('b', 'drv-01', 90000)],
    );
    expect(combined.single.isProvisional, isFalse);
    expect(combined.single.bestLapMs, 70000);
  });

  test('breaks local ties by recorded_at and then by id', () {
    final combined = combineWithLocalLaps(
      downloaded: const [],
      localLaps: [
        localLap('c', 'drv-03', 70000, second: 1),
        localLap('b', 'drv-02', 70000, second: 1),
        localLap('d', 'drv-04', 70000),
      ],
    );
    expect(combined.map((entry) => entry.driverId), ['drv-04', 'drv-02', 'drv-03']);
  });

  test('the eleventh driver gets no points', () {
    final combined = combineWithLocalLaps(
      downloaded: const [],
      localLaps: [for (var index = 0; index < 11; index++) localLap('$index', 'drv-$index', 60000 + index)],
    );
    expect(combined.map((entry) => entry.points), [25, 18, 15, 12, 10, 8, 6, 4, 2, 1, 0]);
  });
}
