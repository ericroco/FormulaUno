import 'package:flutter_test/flutter_test.dart';
import 'package:formula_uno/features/leaderboard/data/leaderboard_local_store.dart';
import 'package:formula_uno/features/leaderboard/domain/leaderboard_entry.dart';
import 'package:formula_uno/features/leaderboard/domain/leaderboard_snapshot.dart';
import 'package:formula_uno/features/leaderboard/ui/leaderboard_controller.dart';
import 'package:formula_uno/features/race/data/lap_local_store.dart';
import 'package:formula_uno/features/settings/data/settings_store.dart';
import 'package:formula_uno/features/sync/domain/sync_report.dart';
import 'package:formula_uno/features/sync/domain/sync_service.dart';
import 'package:http/http.dart' as http;

import '../../support/http_fakes.dart';
import '../../support/test_database.dart';

void main() {
  test('loads from SQLite without any HTTP call and lists pending laps apart', () async {
    final database = await openTestDatabase();
    final laps = LapLocalStore(database);
    final leaderboards = LeaderboardLocalStore(database);
    final requests = <http.Request>[];
    final syncService = SyncService(
      laps: laps,
      leaderboards: leaderboards,
      settings: SettingsStore(database),
      httpClient: recordingClient(requests, (request) async => jsonResponse(envelope({}))),
      trackIds: const ['valle-andino'],
    );
    await leaderboards.replaceTrackSnapshot(
      snapshot: const LeaderboardSnapshot(
        trackId: 'valle-andino',
        changed: true,
        cursor: 'c1',
        entries: [
          LeaderboardEntry(
            position: 1,
            driverId: 'lucia-ferran',
            driverName: 'Lucía Ferrán',
            teamName: 'Escudería Cóndor',
            bestLapMs: 77210,
            bestLapId: 'b01',
            lapCount: 4,
            points: 25,
          ),
        ],
      ),
      syncedAt: DateTime.utc(2026, 12, 21, 18, 40),
    );
    await laps.savePendingLap(driverId: 'kenji-morioka', trackId: 'valle-andino', lapMs: 79000);
    await laps.savePendingLap(driverId: 'kenji-morioka', trackId: 'costa-azul', lapMs: 93000);
    final controller = LeaderboardController(
      leaderboards: leaderboards,
      laps: laps,
      syncService: syncService,
      initialTrackId: 'valle-andino',
    );

    await controller.loadTrack('valle-andino');

    expect(requests, isEmpty);
    expect(controller.state.entries.single.driverName, 'Lucía Ferrán');
    expect(controller.state.unsyncedLaps.single.lapMs, 79000);
    expect(controller.state.lastSyncedAt, DateTime.utc(2026, 12, 21, 18, 40));
  });

  test('describes sync reports for the user', () {
    expect(
      describeSyncReport(const SyncCompleted(accepted: 1, duplicates: 1, rejected: 1, tracksUpdated: 1)),
      'Sincronizadas 3 vueltas (1 duplicadas, 1 rechazadas). Clasificación actualizada.',
    );
    expect(
      describeSyncReport(const SyncCompleted(accepted: 0, duplicates: 0, rejected: 0, tracksUpdated: 0)),
      'No había vueltas pendientes. Clasificación actualizada.',
    );
    expect(describeSyncReport(const SyncNotConfigured()), contains('Ajustes'));
    expect(describeSyncReport(const SyncFailed(userMessage: 'sin red')), 'sin red');
  });
}
