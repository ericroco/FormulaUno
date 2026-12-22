import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:formula_uno/features/leaderboard/data/leaderboard_local_store.dart';
import 'package:formula_uno/features/race/data/lap_local_store.dart';
import 'package:formula_uno/features/race/domain/lap_record.dart';
import 'package:formula_uno/features/settings/data/settings_store.dart';
import 'package:formula_uno/features/settings/domain/server_url.dart';
import 'package:formula_uno/features/sync/domain/sync_report.dart';
import 'package:formula_uno/features/sync/domain/sync_service.dart';
import 'package:http/http.dart' as http;

import '../../support/http_fakes.dart';
import '../../support/test_database.dart';

const valle = 'valle-andino';
const costa = 'costa-azul';

final class SyncHarness {
  SyncHarness._(this.laps, this.leaderboards, this.settings, this.requests);

  final LapLocalStore laps;
  final LeaderboardLocalStore leaderboards;
  final SettingsStore settings;
  final List<http.Request> requests;

  static Future<SyncHarness> create({bool configured = true}) async {
    final database = await openTestDatabase();
    final settings = SettingsStore(database);
    if (configured) {
      await settings.saveServerUrl((ServerUrl.parse('http://192.168.1.50:8080') as ValidServerUrl).url);
    }
    return SyncHarness._(LapLocalStore(database), LeaderboardLocalStore(database), settings, []);
  }

  SyncService service(Responder responder, {List<String> trackIds = const [valle]}) {
    return SyncService(
      laps: laps,
      leaderboards: leaderboards,
      settings: settings,
      httpClient: recordingClient(requests, responder),
      trackIds: trackIds,
      now: () => DateTime.utc(2026, 12, 21, 19),
    );
  }

  Future<List<LapRecord>> savePending(int count, {int lapMs = 80000}) async {
    return [
      for (var index = 0; index < count; index++)
        await laps.savePendingLap(driverId: 'lucia-ferran', trackId: valle, lapMs: lapMs),
    ];
  }

  List<http.Request> get batchRequests => requests.where((r) => r.url.path == '/sync/batch').toList();

  List<http.Request> get leaderboardRequests => requests.where((r) => r.url.path == '/leaderboard').toList();
}

Future<http.Response> acceptAllAndEmptyBoard(http.Request request) async {
  if (request.url.path == '/sync/batch') {
    return jsonResponse(acceptAllBatch(request));
  }
  return jsonResponse(leaderboardBody(trackId: request.url.queryParameters['track_id']!, changed: true, cursor: 'c1'));
}

void main() {
  test('pushes pending laps and marks them synced', () async {
    final harness = await SyncHarness.create();
    await harness.savePending(2);
    final report = await harness.service(acceptAllAndEmptyBoard).synchronize();
    expect(report, isA<SyncCompleted>());
    expect((report as SyncCompleted).accepted, 2);
    expect(await harness.laps.pendingCount(), 0);
  });

  test('marks rejected laps with the server reason', () async {
    final harness = await SyncHarness.create();
    final saved = await harness.savePending(1, lapMs: 35000);
    final service = harness.service((request) async {
      if (request.url.path == '/sync/batch') {
        return jsonResponse(envelope({
          'results': [itemResult(0, 'rejected', id: saved.single.id, reasonCode: 'lap_ms_below_minimum')],
        }));
      }
      return jsonResponse(leaderboardBody(trackId: valle, changed: true, cursor: 'c1'));
    });
    final report = await service.synchronize() as SyncCompleted;
    expect(report.rejected, 1);
    final unsynced = await harness.laps.unsyncedLapsForTrack(valle);
    expect(unsynced.single.syncStatus, SyncStatus.rejected);
    expect(unsynced.single.rejectCode, 'lap_ms_below_minimum');
  });

  test('keeps laps pending when the network fails', () async {
    final harness = await SyncHarness.create();
    await harness.savePending(3);
    final report = await harness.service((request) async => throw http.ClientException('sin red')).synchronize();
    expect(report, isA<SyncFailed>());
    expect((report as SyncFailed).userMessage, contains('siguen guardadas como pendientes'));
    expect(await harness.laps.pendingCount(), 3);
  });

  test('keeps laps pending when the server answers 503', () async {
    final harness = await SyncHarness.create();
    await harness.savePending(2);
    final service = harness.service((request) async {
      return jsonResponse(errorEnvelope('storage_unavailable', 'sin base'), status: 503);
    });
    expect(await service.synchronize(), isA<SyncFailed>());
    expect(await harness.laps.pendingCount(), 2);
  });

  test('120 pending laps generate 3 POST requests of 50, 50 and 20', () async {
    final harness = await SyncHarness.create();
    await harness.savePending(120);
    await harness.service(acceptAllAndEmptyBoard).synchronize();
    final sizes = [
      for (final request in harness.batchRequests) RegExp('"id"').allMatches(request.body).length,
    ];
    expect(sizes, [50, 50, 20]);
    expect(await harness.laps.pendingCount(), 0);
  });

  test('when the second batch fails the first stays synced and the rest pending', () async {
    final harness = await SyncHarness.create();
    await harness.savePending(120);
    var batchCalls = 0;
    final report = await harness.service((request) async {
      batchCalls++;
      if (batchCalls == 2) {
        throw http.ClientException('se cortó el Wi-Fi');
      }
      return jsonResponse(acceptAllBatch(request));
    }).synchronize();
    expect(report, isA<SyncFailed>());
    expect((report as SyncFailed).syncedBeforeFailure, 50);
    expect(await harness.laps.pendingCount(), 70);
  });

  test('omits updated_after on the first sync and sends the stored cursor afterwards', () async {
    final harness = await SyncHarness.create();
    var cursorNumber = 0;
    final service = harness.service((request) async {
      cursorNumber++;
      return jsonResponse(leaderboardBody(trackId: valle, changed: true, cursor: 'cursor-$cursorNumber'));
    });
    await service.synchronize();
    await service.synchronize();
    final queries = harness.leaderboardRequests.map((r) => r.url.queryParameters).toList();
    expect(queries[0].containsKey('updated_after'), isFalse);
    expect(queries[1]['updated_after'], 'cursor-1');
    expect(await harness.leaderboards.cursorForTrack(valle), 'cursor-2');
  });

  test('changed:false advances the cursor without touching rows', () async {
    final harness = await SyncHarness.create();
    var call = 0;
    final service = harness.service((request) async {
      call++;
      return call == 1
          ? jsonResponse(leaderboardBody(trackId: valle, changed: true, cursor: 'c1', entries: [entryJson(1, 'lucia-ferran', 78000, 25)]))
          : jsonResponse(leaderboardBody(trackId: valle, changed: false, cursor: 'c1'));
    });
    await service.synchronize();
    await service.synchronize();
    expect(await harness.leaderboards.entriesForTrack(valle), hasLength(1));
    expect(await harness.leaderboards.cursorForTrack(valle), 'c1');
  });

  test('changed:true replaces the rows', () async {
    final harness = await SyncHarness.create();
    var call = 0;
    final service = harness.service((request) async {
      call++;
      final entries = call == 1
          ? [entryJson(1, 'lucia-ferran', 78000, 25)]
          : [entryJson(1, 'tomas-ibarra', 77000, 25), entryJson(2, 'lucia-ferran', 78000, 18)];
      return jsonResponse(leaderboardBody(trackId: valle, changed: true, cursor: 'c$call', entries: entries));
    });
    await service.synchronize();
    await service.synchronize();
    final rows = await harness.leaderboards.entriesForTrack(valle);
    expect(rows.map((row) => row.driverId), ['tomas-ibarra', 'lucia-ferran']);
  });

  test('two concurrent calls produce a single POST', () async {
    final harness = await SyncHarness.create();
    await harness.savePending(1);
    final release = Completer<void>();
    final service = harness.service((request) async {
      await release.future;
      return acceptAllAndEmptyBoard(request);
    });
    final first = service.synchronize();
    final second = service.synchronize();
    expect(identical(first, second), isTrue);
    expect(service.isSyncing, isTrue);
    release.complete();
    await Future.wait([first, second]);
    expect(harness.batchRequests, hasLength(1));
    expect(service.isSyncing, isFalse);
  });

  test('returns SyncNotConfigured without HTTP calls when there is no url', () async {
    final harness = await SyncHarness.create(configured: false);
    await harness.savePending(1);
    final report = await harness.service(acceptAllAndEmptyBoard).synchronize();
    expect(report, isA<SyncNotConfigured>());
    expect(harness.requests, isEmpty);
  });

  test('downloads leaderboards even without pending laps', () async {
    final harness = await SyncHarness.create();
    await harness.service(acceptAllAndEmptyBoard, trackIds: const [valle, costa]).synchronize();
    expect(harness.batchRequests, isEmpty);
    expect(harness.leaderboardRequests, hasLength(2));
  });

  test('a 404 for one track does not stop the others', () async {
    final harness = await SyncHarness.create();
    final service = harness.service((request) async {
      final trackId = request.url.queryParameters['track_id']!;
      if (trackId == valle) {
        return jsonResponse(errorEnvelope('track_not_found', 'no existe'), status: 404);
      }
      return jsonResponse(leaderboardBody(trackId: trackId, changed: true, cursor: 'c-costa'));
    }, trackIds: const [valle, costa]);
    final report = await service.synchronize() as SyncCompleted;
    expect(report.trackWarnings, hasLength(1));
    expect(report.tracksUpdated, 1);
    expect(await harness.leaderboards.cursorForTrack(costa), 'c-costa');
  });

  test('reports a local storage failure instead of throwing', () async {
    final database = await openTestDatabase();
    final service = SyncService(
      laps: LapLocalStore(database),
      leaderboards: LeaderboardLocalStore(database),
      settings: SettingsStore(database),
      httpClient: recordingClient(<http.Request>[], (request) async => jsonResponse(envelope({}))),
      trackIds: const [valle],
    );
    await database.close();

    final report = await service.synchronize();

    expect(report, isA<SyncFailed>().having((failed) => failed.userMessage, 'message', localStorageFailureMessage));
    expect(service.isSyncing, isFalse);
  });
}
