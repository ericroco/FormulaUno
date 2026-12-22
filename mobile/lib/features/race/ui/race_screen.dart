import 'package:material_ui/material_ui.dart';

import 'race_controller.dart';
import 'race_ui_state.dart';
import 'widgets/driver_track_selector.dart';
import 'widgets/lap_clock.dart';
import 'widgets/recent_laps_list.dart';

class RaceScreen extends StatelessWidget {
  const RaceScreen({super.key, required this.controller, required this.scene});

  final RaceController controller;
  final Widget scene;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final state = controller.state;
        return Scaffold(
          appBar: AppBar(
            title: const Text('Carrera'),
            actions: [_PendingBadge(count: state.pendingCount)],
          ),
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                scene,
                const SizedBox(height: 16),
                DriverTrackSelector(
                  driver: state.driver,
                  track: state.track,
                  enabled: state.selectorsEnabled,
                  onDriverSelected: controller.selectDriver,
                  onTrackSelected: controller.selectTrack,
                ),
                const SizedBox(height: 16),
                LapClock(state: state),
                if (state.errorMessage case final message?) ...[
                  const SizedBox(height: 8),
                  Text(message, style: TextStyle(color: Theme.of(context).colorScheme.error)),
                ],
                if (state.savedMessage case final message?) ...[
                  const SizedBox(height: 8),
                  Text(message, key: const Key('saved-lap-message')),
                ],
                const SizedBox(height: 16),
                _MainActionButton(state: state, onStart: controller.startLap, onRegister: controller.registerLap),
                if (state.demoCorruptLapEnabled) ...[
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    key: const Key('corrupt-lap-button'),
                    onPressed: state.phase == RacePhase.idle ? controller.registerCorruptDemoLap : null,
                    icon: const Icon(Icons.bug_report_outlined),
                    label: const Text('Registrar vuelta corrupta (35000 ms)'),
                  ),
                ],
                const SizedBox(height: 24),
                Text('Últimas vueltas', style: Theme.of(context).textTheme.titleMedium),
                RecentLapsList(laps: state.recentLaps),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _MainActionButton extends StatelessWidget {
  const _MainActionButton({required this.state, required this.onStart, required this.onRegister});

  final RaceUiState state;
  final VoidCallback onStart;
  final VoidCallback onRegister;

  @override
  Widget build(BuildContext context) {
    final (label, icon, onPressed) = switch (state.phase) {
      RacePhase.idle => ('Iniciar vuelta', Icons.flag_outlined, onStart),
      RacePhase.running => ('Vuelta en curso…', Icons.timer_outlined, null),
      RacePhase.finished => ('Registrar vuelta', Icons.save_outlined, onRegister),
      RacePhase.saving => ('Guardando…', Icons.hourglass_top, null),
    };
    return FilledButton.icon(
      key: const Key('main-race-button'),
      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
      onPressed: onPressed,
      icon: Icon(icon),
      label: Text(label, style: const TextStyle(fontSize: 18)),
    );
  }
}

class _PendingBadge extends StatelessWidget {
  const _PendingBadge({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 16),
      child: Tooltip(
        message: '$count vueltas pendientes de sincronizar',
        child: Badge.count(
          key: const Key('pending-badge'),
          count: count,
          isLabelVisible: count > 0,
          child: const Icon(Icons.cloud_upload_outlined),
        ),
      ),
    );
  }
}
