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

const _trackId = 'valle-andino';

LeaderboardEntry _entry({required int position, required String name, required int points}) {
  return LeaderboardEntry(
    position: position,
    driverId: 'driver-$position',
    driverName: name,
    teamName: 'Escudería Cóndor',
    bestLapMs: 77210 + position,
    bestLapId: 'lap-$position',
    lapCount: 4,
    points: points,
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
        settings: SettingsStore(database),
        httpClient: recordingClient(requests, (request) async => jsonResponse(envelope({}))),
        trackIds: const [_trackId],
      ),
      initialTrackId: _trackId,
    );
  });

  tearDown(() => controller.dispose());

  testWidgets('shows the stored leaderboard with points and the pending laps apart', (tester) async {
    await leaderboards.replaceTrackSnapshot(
      snapshot: LeaderboardSnapshot(
        trackId: _trackId,
        changed: true,
        cursor: 'c1',
        entries: [
          _entry(position: 1, name: 'Lucía Ferrán', points: 25),
          _entry(position: 11, name: 'Piloto Once', points: 0),
        ],
      ),
      syncedAt: DateTime.utc(2026, 12, 21, 18, 40),
    );
    await laps.savePendingLap(driverId: 'kenji-morioka', trackId: _trackId, lapMs: 79000);

    await pumpScreen(tester);

    expect(find.text('Lucía Ferrán'), findsOneWidget);
    expect(find.text('1:17.211'), findsOneWidget);
    expect(find.text('25 pts'), findsOneWidget);
    expect(find.text('sin puntos'), findsOneWidget);
    expect(find.textContaining('Última sincronización'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('PENDIENTE'), 100, scrollable: find.byType(Scrollable).first);
    expect(find.text('Tus vueltas sin sincronizar'), findsOneWidget);
    expect(find.textContaining('1:19.000'), findsOneWidget);
    expect(requests, isEmpty);
  });

  testWidgets('explains that there is no server data before the first sync', (tester) async {
    await pumpScreen(tester);

    expect(find.text('Sin datos del servidor: pulsa Sincronizar'), findsOneWidget);
    expect(find.text('El servidor todavía no tiene vueltas en este circuito.'), findsOneWidget);
    expect(find.text('Tus vueltas sin sincronizar'), findsNothing);
  });

  testWidgets('offers to open settings when the server is not configured', (tester) async {
    await pumpScreen(tester);

    await tester.tap(find.byKey(const Key('sync-button')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Configura la dirección del servidor'), findsOneWidget);

    await tester.tap(find.text('Ajustes'));
    expect(settingsOpened, 1);
    expect(requests, isEmpty);
  });
}
