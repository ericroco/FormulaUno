import 'package:flutter_3d_controller/flutter_3d_controller.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../core/catalog/race_catalog.dart';
import '../core/database/local_database.dart';
import '../features/leaderboard/data/leaderboard_local_store.dart';
import '../features/leaderboard/ui/leaderboard_controller.dart';
import '../features/race/data/lap_local_store.dart';
import '../features/race/domain/lap_simulator.dart';
import '../features/race/ui/race_controller.dart';
import '../features/race/ui/widgets/race_scene_controller.dart';
import '../features/settings/data/settings_store.dart';
import '../features/settings/ui/settings_controller.dart';
import '../features/sync/domain/sync_service.dart';

final class AppDependencies {
  AppDependencies._({
    required this.sceneController,
    required this.syncService,
    required this.raceController,
    required this.leaderboardController,
    required this.settingsController,
  });

  final ModelViewerRaceSceneController sceneController;
  final SyncService syncService;
  final RaceController raceController;
  final LeaderboardController leaderboardController;
  final SettingsController settingsController;

  static Future<AppDependencies> create() async {
    final database = await LocalDatabase.open(
      factory: databaseFactory,
      path: p.join(await getDatabasesPath(), localDatabaseFileName),
    );
    final httpClient = http.Client();
    final laps = LapLocalStore(database);
    final leaderboards = LeaderboardLocalStore(database);
    final settings = SettingsStore(database);
    final syncService = SyncService(
      laps: laps,
      leaderboards: leaderboards,
      settings: settings,
      httpClient: httpClient,
      trackIds: raceTrackIds,
    );
    final sceneController = ModelViewerRaceSceneController(Flutter3DController());
    return AppDependencies._(
      sceneController: sceneController,
      syncService: syncService,
      raceController: RaceController(
        lapStore: laps,
        settings: settings,
        simulator: LapSimulator(),
        scene: sceneController,
      ),
      leaderboardController: LeaderboardController(
        leaderboards: leaderboards,
        laps: laps,
        syncService: syncService,
        initialTrackId: raceTracks.first.id,
      ),
      settingsController: SettingsController(
        settings: settings,
        syncService: syncService,
        httpClient: httpClient,
      ),
    );
  }
}
