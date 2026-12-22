import 'package:material_ui/material_ui.dart';

import '../../../../core/formatting/lap_time_format.dart';
import '../race_ui_state.dart';

class LapClock extends StatelessWidget {
  const LapClock({super.key, required this.state});

  final RaceUiState state;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_caption(state.phase), style: theme.textTheme.labelLarge),
            const SizedBox(height: 4),
            Text(
              formatLapTime(state.clockMs),
              key: const Key('lap-clock'),
              style: theme.textTheme.displayMedium?.copyWith(
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(value: state.progress, minHeight: 10),
            ),
          ],
        ),
      ),
    );
  }

  String _caption(RacePhase phase) {
    return switch (phase) {
      RacePhase.idle => 'Listo para largar',
      RacePhase.running => 'En pista (reloj acelerado)',
      RacePhase.finished => 'Cruzó la meta',
      RacePhase.saving => 'Guardando en el celular…',
    };
  }
}
