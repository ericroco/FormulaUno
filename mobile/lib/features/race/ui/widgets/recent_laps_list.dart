import 'package:material_ui/material_ui.dart';

import '../../../../core/catalog/race_catalog.dart';
import '../../../../core/formatting/lap_time_format.dart';
import '../../domain/lap_record.dart';
import '../../domain/rejection_reason.dart';
import 'sync_status_chip.dart';

class RecentLapsList extends StatelessWidget {
  const RecentLapsList({super.key, required this.laps});

  final List<LapRecord> laps;

  @override
  Widget build(BuildContext context) {
    if (laps.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Text('Todavía no registraste vueltas.'),
      );
    }
    return Column(
      children: [
        for (final lap in laps)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('${formatLapTime(lap.lapMs)} · ${driverNameFor(lap.driverId)}'),
            subtitle: Text(
              lap.syncStatus == SyncStatus.rejected
                  ? describeRejection(lap.rejectCode)
                  : trackNameFor(lap.trackId),
            ),
            trailing: SyncStatusChip(status: lap.syncStatus),
          ),
      ],
    );
  }
}
