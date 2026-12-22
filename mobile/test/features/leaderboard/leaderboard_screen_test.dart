import 'package:flutter_test/flutter_test.dart';
import 'package:formula_uno/features/leaderboard/data/leaderboard_local_store.dart';
import 'package:formula_uno/features/leaderboard/domain/leaderboard_entry.dart';
import 'package:formula_uno/features/leaderboard/domain/leaderboard_snapshot.dart';
import 'package:formula_uno/features/leaderboard/ui/leaderboard_controller.dart';
import 'package:formula_uno/features/leaderboard/ui/leaderboard_screen.dart';
import 'package:formula_uno/features/race/data/lap_local_store.dart';
import 'package:formula_uno/features/settings/data/settings_store.dart';
import 'package:formula_uno/features/sync/domain/sync_service.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import '../../support/http_fakes.dart';
import '../../support/test_database.dart';

const _trackId = 'trk-andes';

LeaderboardEntry _entry(int position) {
  return LeaderboardEntry(
    position: position,
    driverId: 'drv-${position.toString().padLeft(2, '0')}',
    bestLapMs: 77210 + position,
    points: 0,
  );
}

void main() {
  late LapLocalStore laps;
  late LeaderboardLocalStore leaderboards;
  late LeaderboardController controller;
  late List<http.Request> requests;
  late int settingsOpened;

  Future<void> pumpScreen(WidgetTester tester) async {
    await controller.loadTrack(_trackId);
    await tester.pumpWidget(MaterialApp(
      home: LeaderboardScreen(controller: controller, onOpenSettings: () => settingsOpened++),
    ));
  }

  setUp(() async {
    final database = await openTestDatabase();
    laps = LapLocalStore(database);
    leaderboards = LeaderboardLocalStore(database);
    requests = [];
    settingsOpened = 0;
    controller = LeaderboardController(
      leaderboards: leaderboards,
      laps: laps,
      syncService: SyncService(
        laps: laps,
        leaderboards: leaderboards,
        settings: SettingsStore(database, defaultServerUrl: 'sin-esquema'),
        httpClient: recordingClient(requests, (request) async => jsonResponse(<String, Object?>{})),
        trackIds: const [_trackId],
      ),
      initialTrackId: _trackId,
    );
  });

  tearDown(() => controller.dispose());

  testWidgets('shows the stored leaderboard with points and the pending laps as provisional', (tester) async {
    await leaderboards.replaceTrackSnapshot(
      snapshot: LeaderboardSnapshot(
        trackId: _trackId,
        changed: true,
        serverTime: 'c1',
        entries: [for (var position = 1; position <= 10; position++) _entry(position)],
      ),
      syncedAt: DateTime.utc(2026, 12, 21, 18, 40),
    );
    await laps.savePendingLap(driverId: 'drv-12', trackId: _trackId, lapMs: 79000);

    await tester.binding.setSurfaceSize(const Size(800, 2000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await pumpScreen(tester);

    expect(find.text('Lucía Ferrán'), findsOneWidget);
    expect(find.text('1:17.211'), findsOneWidget);
    expect(find.text('25 pts'), findsOneWidget);
    expect(find.text('sin puntos'), findsOneWidget);
    expect(find.textContaining('Última sincronización'), findsOneWidget);
    expect(find.textContaining('Provisional'), findsOneWidget);
    expect(find.text('Vueltas pendientes de sincronizar: 1'), findsOneWidget);
    expect(find.text('Tus vueltas sin sincronizar'), findsOneWidget);
    expect(find.textContaining('1:19.000'), findsNWidgets(2));
    expect(requests, isEmpty);
  });

  testWidgets('explains that there is no server data before the first sync', (tester) async {
    await pumpScreen(tester);

    expect(find.text('Sin sincronizar todavía'), findsOneWidget);
    expect(find.text('Todavía no hay vueltas en este circuito.'), findsOneWidget);
    expect(find.text('Tus vueltas sin sincronizar'), findsNothing);
  });

  testWidgets('offers to open settings when the server url is invalid', (tester) async {
    await pumpScreen(tester);

    await tester.tap(find.byKey(const Key('sync-button')));
    await tester.pumpAndSettle();
    expect(find.textContaining('La dirección del servidor no es válida'), findsOneWidget);

    await tester.tap(find.text('Ajustes'));
    expect(settingsOpened, 1);
    expect(requests, isEmpty);
  });
}
