import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:formula_uno/core/catalog/race_catalog.dart';
import 'package:formula_uno/features/leaderboard/data/leaderboard_local_store.dart';
import 'package:formula_uno/features/leaderboard/domain/provisional_leaderboard.dart';
import 'package:formula_uno/features/race/data/lap_local_store.dart';
import 'package:formula_uno/features/settings/data/settings_store.dart';
import 'package:formula_uno/features/sync/domain/sync_report.dart';
import 'package:formula_uno/features/sync/domain/sync_service.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../../support/test_database.dart';

const backendUrl = String.fromEnvironment('E2E_API_URL');
const trackId = 'trk-bosque';

void main() {
  test(
    'laps saved offline survive a restart and reach the real backend',
    () async {
      HttpOverrides.global = null;
      final directory = await Directory.systemTemp.createTemp('formula_uno_e2e');
      final path = p.join(directory.path, 'laps.db');
      final offline = await openTestDatabase(path: path);
      final offlineLaps = LapLocalStore(offline);
      for (final (index, driver) in raceDrivers.take(3).indexed) {
        await offlineLaps.savePendingLap(driverId: driver.id, trackId: trackId, lapMs: 60000 + index);
      }
      await offline.close();

      final reopened = await openTestDatabase(path: path);
      final laps = LapLocalStore(reopened);
      final leaderboards = LeaderboardLocalStore(reopened);
      final provisional = combineWithLocalLaps(
        downloaded: await leaderboards.entriesForTrack(trackId),
        localLaps: await laps.lapsMissingFromLeaderboard(trackId),
      );
      expect(provisional, hasLength(3));
      expect(provisional.every((entry) => entry.isProvisional), isTrue);

      final client = http.Client();
      final report = await SyncService(
        laps: laps,
        leaderboards: leaderboards,
        settings: SettingsStore(reopened, defaultServerUrl: backendUrl),
        httpClient: client,
        trackIds: raceTrackIds,
      ).synchronize();

      expect(report, isA<SyncCompleted>().having((done) => done.accepted, 'accepted', 3));
      expect(await laps.pendingCount(), 0);
      final response = await client.get(Uri.parse('$backendUrl/leaderboard?track_id=$trackId'));
      final body = jsonDecode(response.body) as Map<String, Object?>;
      final driverIds = [
        for (final entry in body['entries']! as List<Object?>) (entry! as Map<String, Object?>)['driver_id'],
      ];
      expect(driverIds, containsAll(['drv-01', 'drv-02', 'drv-03']));
      expect((await leaderboards.entriesForTrack(trackId)).map((entry) => entry.driverId), driverIds);
      client.close();
      await reopened.close();
      await directory.delete(recursive: true);
    },
    skip: backendUrl.isEmpty ? 'necesita --dart-define=E2E_API_URL=http://127.0.0.1:8080' : false,
  );
}
