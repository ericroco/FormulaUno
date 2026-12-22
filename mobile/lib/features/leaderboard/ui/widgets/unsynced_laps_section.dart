import 'package:material_ui/material_ui.dart';

import '../../../../core/catalog/race_catalog.dart';
import '../../../../core/formatting/lap_time_format.dart';
import '../../../race/domain/lap_record.dart';
import '../../../race/domain/rejection_reason.dart';
import '../../../race/ui/widgets/sync_status_chip.dart';

class UnsyncedLapsSection extends StatelessWidget {
  const UnsyncedLapsSection({super.key, required this.laps});

  final List<LapRecord> laps;

  @override
  Widget build(BuildContext context) {
    if (laps.isEmpty) {
      return const SizedBox.shrink();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Tus vueltas sin sincronizar', style: Theme.of(context).textTheme.titleMedium),
        const Text('Las pendientes cuentan como provisionales hasta que el servidor las confirme.'),
        for (final lap in laps)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('${driverNameFor(lap.driverId)} · ${formatLapTime(lap.lapMs)}'),
            subtitle: Text(
              lap.syncStatus == SyncStatus.rejected
                  ? 'Motivo: ${describeRejection(lap.rejectCode)}'
                  : 'Guardada en el celular',
            ),
            trailing: SyncStatusChip(status: lap.syncStatus),
          ),
      ],
    );
  }
}
