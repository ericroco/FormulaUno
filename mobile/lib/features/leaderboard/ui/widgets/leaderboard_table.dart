import 'package:material_ui/material_ui.dart';

import '../../../../core/catalog/race_catalog.dart';
import '../../../../core/formatting/lap_time_format.dart';
import '../../domain/leaderboard_entry.dart';

class LeaderboardTable extends StatelessWidget {
  const LeaderboardTable({super.key, required this.entries});

  final List<LeaderboardEntry> entries;

  @override
  Widget build(BuildContext context) {
    if (entries.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Text('Todavía no hay vueltas en este circuito.'),
      );
    }
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (final entry in entries) _EntryRow(entry: entry),
        ],
      ),
    );
  }
}

class _EntryRow extends StatelessWidget {
  const _EntryRow({required this.entry});

  final LeaderboardEntry entry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isPodium = entry.position <= 3;
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: isPodium ? theme.colorScheme.primary : theme.colorScheme.surfaceContainerHighest,
        foregroundColor: isPodium ? theme.colorScheme.onPrimary : theme.colorScheme.onSurface,
        child: Text('${entry.position}'),
      ),
      title: Text(driverNameFor(entry.driverId)),
      subtitle: entry.isProvisional ? const Text('Provisional: sin confirmar por el servidor') : null,
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(formatLapTime(entry.bestLapMs), style: theme.textTheme.titleSmall),
          Text(
            entry.points > 0 ? '${entry.points} pts' : 'sin puntos',
            style: theme.textTheme.bodySmall?.copyWith(
              color: entry.points > 0 ? theme.colorScheme.primary : theme.colorScheme.outline,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
