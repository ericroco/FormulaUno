import 'package:material_ui/material_ui.dart';

import '../../../../core/catalog/catalog_models.dart';
import '../../../../core/catalog/race_catalog.dart';

class DriverTrackSelector extends StatelessWidget {
  const DriverTrackSelector({
    super.key,
    required this.driver,
    required this.track,
    required this.enabled,
    required this.onDriverSelected,
    required this.onTrackSelected,
  });

  final Driver driver;
  final Track track;
  final bool enabled;
  final ValueChanged<Driver> onDriverSelected;
  final ValueChanged<Track> onTrackSelected;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        DropdownMenu<Driver>(
          key: const Key('driver-selector'),
          initialSelection: driver,
          enabled: enabled,
          expandedInsets: EdgeInsets.zero,
          label: const Text('Piloto'),
          leadingIcon: const Icon(Icons.sports_motorsports_outlined),
          dropdownMenuEntries: [
            for (final option in raceDrivers)
              DropdownMenuEntry(value: option, label: '#${option.carNumber} ${option.name} · ${option.team}'),
          ],
          onSelected: (selected) {
            if (selected != null) {
              onDriverSelected(selected);
            }
          },
        ),
        const SizedBox(height: 12),
        DropdownMenu<Track>(
          key: const Key('track-selector'),
          initialSelection: track,
          enabled: enabled,
          expandedInsets: EdgeInsets.zero,
          label: const Text('Circuito'),
          leadingIcon: const Icon(Icons.route_outlined),
          dropdownMenuEntries: [
            for (final option in raceTracks) DropdownMenuEntry(value: option, label: option.name),
          ],
          onSelected: (selected) {
            if (selected != null) {
              onTrackSelected(selected);
            }
          },
        ),
      ],
    );
  }
}
