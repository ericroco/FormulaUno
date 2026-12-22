import 'package:material_ui/material_ui.dart';

import 'settings_controller.dart';

const _exampleUrl = 'http://192.168.1.50:8080';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.controller});

  final SettingsController controller;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _urlField = TextEditingController();
  bool _prefilled = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_fillSavedUrl);
    _fillSavedUrl();
  }

  void _fillSavedUrl() {
    final saved = widget.controller.state.savedUrl;
    if (saved == null || _prefilled) {
      return;
    }
    _prefilled = true;
    if (_urlField.text.isEmpty) {
      _urlField.text = saved;
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_fillSavedUrl);
    _urlField.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    return ListenableBuilder(
      listenable: Listenable.merge([controller, controller.syncing]),
      builder: (context, _) {
        final state = controller.state;
        final isSyncing = controller.syncing.value;
        return Scaffold(
          appBar: AppBar(title: const Text('Ajustes')),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text('Servidor', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              TextField(
                key: const Key('server-url-field'),
                controller: _urlField,
                keyboardType: TextInputType.url,
                autocorrect: false,
                decoration: InputDecoration(
                  border: const OutlineInputBorder(),
                  labelText: 'Dirección del backend',
                  hintText: _exampleUrl,
                  errorText: state.errorText,
                  prefixIcon: const Icon(Icons.dns_outlined),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: FilledButton(
                      key: const Key('save-url-button'),
                      onPressed: isSyncing ? null : () => controller.save(_urlField.text),
                      child: const Text('Guardar'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: state.isTesting ? null : () => controller.testConnection(_urlField.text),
                      child: Text(state.isTesting ? 'Probando…' : 'Probar conexión'),
                    ),
                  ),
                ],
              ),
              if (isSyncing) const Text(SettingsController.syncInProgressMessage),
              if (state.statusMessage case final message?)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(message, key: const Key('settings-status')),
                ),
              const SizedBox(height: 16),
              const _ConnectionHelp(),
              const Divider(height: 32),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Modo demostración: vuelta corrupta'),
                subtitle: const Text(
                  'Muestra en Carrera un botón que guarda una vuelta de 35000 ms '
                  'para ver cómo el servidor la rechaza al sincronizar.',
                ),
                value: state.demoCorruptLapEnabled,
                onChanged: controller.setDemoCorruptLap,
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ConnectionHelp extends StatelessWidget {
  const _ConnectionHelp();

  @override
  Widget build(BuildContext context) {
    return const Card(
      child: Padding(
        padding: EdgeInsets.all(16),
        child: Text(
          'Para encontrar la dirección: en la PC abre PowerShell y ejecuta ipconfig. '
          'Usa la "Dirección IPv4" del adaptador Wi-Fi con el puerto 8080, por ejemplo $_exampleUrl. '
          'El celular y la PC tienen que estar en la misma red Wi-Fi y el backend levantado con docker compose up.',
        ),
      ),
    );
  }
}
