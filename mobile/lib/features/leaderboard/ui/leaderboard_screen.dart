import 'package:material_ui/material_ui.dart';

import '../../../core/catalog/race_catalog.dart';
import '../../../core/formatting/lap_time_format.dart';
import '../../sync/domain/sync_report.dart';
import 'leaderboard_controller.dart';
import 'widgets/leaderboard_table.dart';
import 'widgets/unsynced_laps_section.dart';

class LeaderboardScreen extends StatelessWidget {
  const LeaderboardScreen({super.key, required this.controller, required this.onOpenSettings});

  final LeaderboardController controller;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([controller, controller.syncing]),
      builder: (context, _) {
        final state = controller.state;
        final isSyncing = controller.syncing.value;
        return Scaffold(
          appBar: AppBar(
            title: const Text('Clasificación'),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: TextButton.icon(
                  key: const Key('sync-button'),
                  onPressed: isSyncing ? null : () => _synchronize(context),
                  icon: isSyncing
                      ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.sync),
                  label: Text(isSyncing ? 'Sincronizando…' : 'Sincronizar'),
                ),
              ),
            ],
          ),
          body: RefreshIndicator(
            onRefresh: () => controller.loadTrack(state.trackId),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      for (final track in raceTracks)
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(track.name),
                            selected: track.id == state.trackId,
                            onSelected: (_) => controller.loadTrack(track.id),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  state.lastSyncedAt == null
                      ? 'Sin sincronizar todavía'
                      : 'Última sincronización: ${formatLocalDateTime(state.lastSyncedAt!)}',
                  key: const Key('last-sync-label'),
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                Text(
                  'Vueltas pendientes de sincronizar: ${state.pendingCount}',
                  key: const Key('pending-count-label'),
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 12),
                LeaderboardTable(entries: state.entries),
                const SizedBox(height: 24),
                UnsyncedLapsSection(laps: state.unsyncedLaps),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _synchronize(BuildContext context) async {
    final report = await controller.synchronize();
    if (!context.mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(describeSyncReport(report)),
        duration: const Duration(seconds: 6),
        action: report is SyncNotConfigured
            ? SnackBarAction(label: 'Ajustes', onPressed: onOpenSettings)
            : null,
      ),
    );
  }
}
