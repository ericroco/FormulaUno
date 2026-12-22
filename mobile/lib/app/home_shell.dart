import 'package:material_ui/material_ui.dart';

import '../features/leaderboard/ui/leaderboard_screen.dart';
import '../features/race/ui/race_screen.dart';
import '../features/race/ui/widgets/race_scene_view.dart';
import '../features/settings/ui/settings_screen.dart';
import 'app_dependencies.dart';

const _raceTab = 0;
const _leaderboardTab = 1;
const _settingsTab = 2;

class HomeShell extends StatefulWidget {
  const HomeShell({super.key, required this.dependencies});

  final AppDependencies dependencies;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _selectedTab = _raceTab;

  @override
  void initState() {
    super.initState();
    final dependencies = widget.dependencies;
    dependencies.raceController.refresh();
    dependencies.leaderboardController.loadTrack(dependencies.leaderboardController.state.trackId);
    dependencies.settingsController.load();
    dependencies.syncService.syncing.addListener(_refreshRaceAfterSync);
  }

  @override
  void dispose() {
    widget.dependencies.syncService.syncing.removeListener(_refreshRaceAfterSync);
    super.dispose();
  }

  void _refreshRaceAfterSync() {
    if (!widget.dependencies.syncService.isSyncing) {
      widget.dependencies.raceController.refresh();
    }
  }

  void _openTab(int index) {
    final dependencies = widget.dependencies;
    switch (index) {
      case _raceTab:
        dependencies.raceController.refresh();
      case _leaderboardTab:
        dependencies.leaderboardController.loadTrack(dependencies.leaderboardController.state.trackId);
      case _settingsTab:
        dependencies.settingsController.load();
    }
    setState(() => _selectedTab = index);
  }

  @override
  Widget build(BuildContext context) {
    final dependencies = widget.dependencies;
    return Scaffold(
      body: IndexedStack(
        index: _selectedTab,
        children: [
          RaceScreen(
            controller: dependencies.raceController,
            scene: RaceSceneView(sceneController: dependencies.sceneController),
          ),
          LeaderboardScreen(
            controller: dependencies.leaderboardController,
            onOpenSettings: () => _openTab(_settingsTab),
          ),
          SettingsScreen(controller: dependencies.settingsController),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedTab,
        onDestinationSelected: _openTab,
        destinations: const [
          NavigationDestination(icon: Icon(Icons.flag_outlined), selectedIcon: Icon(Icons.flag), label: 'Carrera'),
          NavigationDestination(
            icon: Icon(Icons.leaderboard_outlined),
            selectedIcon: Icon(Icons.leaderboard),
            label: 'Clasificación',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            selectedIcon: Icon(Icons.settings),
            label: 'Ajustes',
          ),
        ],
      ),
    );
  }
}
