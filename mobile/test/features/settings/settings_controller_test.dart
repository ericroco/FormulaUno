import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:formula_uno/features/leaderboard/data/leaderboard_local_store.dart';
import 'package:formula_uno/features/race/data/lap_local_store.dart';
import 'package:formula_uno/features/settings/data/settings_store.dart';
import 'package:formula_uno/features/settings/domain/server_url.dart';
import 'package:formula_uno/features/settings/ui/settings_controller.dart';
import 'package:formula_uno/features/sync/domain/sync_service.dart';
import 'package:http/http.dart' as http;

import '../../support/http_fakes.dart';
import '../../support/test_database.dart';

void main() {
  test('server url cannot change while sync is running', () async {
    final database = await openTestDatabase();
    final settings = SettingsStore(database);
    await settings.saveServerUrl((ServerUrl.parse('http://192.168.1.50:8080') as ValidServerUrl).url);
    final release = Completer<void>();
    final httpClient = recordingClient(<http.Request>[], (request) async {
      await release.future;
      return jsonResponse(leaderboardBody(trackId: 'valle-andino', changed: true, cursor: 'c1'));
    });
    final syncService = SyncService(
      laps: LapLocalStore(database),
      leaderboards: LeaderboardLocalStore(database),
      settings: settings,
      httpClient: httpClient,
      trackIds: const ['valle-andino'],
    );
    final controller = SettingsController(settings: settings, syncService: syncService, httpClient: httpClient);

    final sync = syncService.synchronize();
    final saved = await controller.save('http://10.0.0.9:8080');

    expect(saved, isFalse);
    expect(controller.state.statusMessage, SettingsController.syncInProgressMessage);
    expect((await settings.readServerUrl())!.value, 'http://192.168.1.50:8080');
    release.complete();
    await sync;
    expect(await controller.save('http://10.0.0.9:8080'), isTrue);
    expect((await settings.readServerUrl())!.value, 'http://10.0.0.9:8080');
  });

  test('shows the validation message for an invalid url', () async {
    final database = await openTestDatabase();
    final settings = SettingsStore(database);
    final httpClient = recordingClient(<http.Request>[], (request) async => jsonResponse(envelope({})));
    final controller = SettingsController(
      settings: settings,
      syncService: SyncService(
        laps: LapLocalStore(database),
        leaderboards: LeaderboardLocalStore(database),
        settings: settings,
        httpClient: httpClient,
        trackIds: const [],
      ),
      httpClient: httpClient,
    );
    expect(await controller.save('192.168.1.50:8080'), isFalse);
    expect(controller.state.errorText, contains('http://'));
  });

  test('test connection reports success against /health', () async {
    final database = await openTestDatabase();
    final settings = SettingsStore(database);
    final requests = <http.Request>[];
    final httpClient = recordingClient(requests, (request) async => jsonResponse(envelope({'status': 'ok'})));
    final controller = SettingsController(
      settings: settings,
      syncService: SyncService(
        laps: LapLocalStore(database),
        leaderboards: LeaderboardLocalStore(database),
        settings: settings,
        httpClient: httpClient,
        trackIds: const [],
      ),
      httpClient: httpClient,
    );
    await controller.testConnection('http://192.168.1.50:8080');
    expect(requests.single.url.path, '/health');
    expect(controller.state.statusMessage, 'Conectado con http://192.168.1.50:8080');
  });

  test('test connection with https against an http backend ends with a message', () async {
    final database = await openTestDatabase();
    final settings = SettingsStore(database);
    final httpClient = recordingClient(
      <http.Request>[],
      (request) async => throw const HandshakeException('no es TLS'),
    );
    final controller = SettingsController(
      settings: settings,
      syncService: SyncService(
        laps: LapLocalStore(database),
        leaderboards: LeaderboardLocalStore(database),
        settings: settings,
        httpClient: httpClient,
        trackIds: const [],
      ),
      httpClient: httpClient,
    );
    await controller.testConnection('https://192.168.1.50:8080');
    expect(controller.state.isTesting, isFalse);
    expect(controller.state.statusMessage, contains('No se pudo conectar'));
  });
}
