import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../../sync/data/sync_api_client.dart';
import '../../sync/data/sync_api_exception.dart';
import '../../sync/domain/sync_service.dart';
import '../data/settings_store.dart';
import '../domain/server_url.dart';

@immutable
final class SettingsUiState {
  const SettingsUiState({
    this.savedUrl,
    this.errorText,
    this.statusMessage,
    this.isTesting = false,
    this.demoCorruptLapEnabled = false,
  });

  final String? savedUrl;
  final String? errorText;
  final String? statusMessage;
  final bool isTesting;
  final bool demoCorruptLapEnabled;

  SettingsUiState copyWith({
    String? savedUrl,
    String? errorText,
    String? statusMessage,
    bool? isTesting,
    bool? demoCorruptLapEnabled,
    bool clearMessages = false,
  }) {
    return SettingsUiState(
      savedUrl: savedUrl ?? this.savedUrl,
      errorText: errorText ?? (clearMessages ? null : this.errorText),
      statusMessage: statusMessage ?? (clearMessages ? null : this.statusMessage),
      isTesting: isTesting ?? this.isTesting,
      demoCorruptLapEnabled: demoCorruptLapEnabled ?? this.demoCorruptLapEnabled,
    );
  }
}

final class SettingsController extends ChangeNotifier {
  SettingsController({
    required this._settings,
    required this._syncService,
    required this._httpClient,
  });

  static const syncInProgressMessage =
      'Espera a que termine la sincronización para cambiar de servidor.';

  final SettingsStore _settings;
  final SyncService _syncService;
  final http.Client _httpClient;
  SettingsUiState _state = const SettingsUiState();
  bool _disposed = false;

  SettingsUiState get state => _state;

  ValueListenable<bool> get syncing => _syncService.syncing;

  Future<void> load() async {
    final url = await _settings.readServerUrl();
    final demoEnabled = await _settings.readDemoCorruptLapEnabled();
    _emit(_state.copyWith(savedUrl: url?.value, demoCorruptLapEnabled: demoEnabled));
  }

  Future<bool> save(String raw) async {
    if (_syncService.isSyncing) {
      _emit(_state.copyWith(clearMessages: true, statusMessage: syncInProgressMessage));
      return false;
    }
    switch (ServerUrl.parse(raw)) {
      case InvalidServerUrl(:final message):
        _emit(_state.copyWith(clearMessages: true, errorText: message));
        return false;
      case ValidServerUrl(:final url):
        await _settings.saveServerUrl(url);
        _emit(_state.copyWith(clearMessages: true, savedUrl: url.value, statusMessage: 'Servidor guardado: $url'));
        return true;
    }
  }

  Future<void> testConnection(String raw) async {
    final url = switch (ServerUrl.parse(raw)) {
      ValidServerUrl(:final url) => url,
      InvalidServerUrl(:final message) => _rejectInput(message),
    };
    if (url == null) {
      return;
    }
    _emit(_state.copyWith(clearMessages: true, isTesting: true));
    try {
      await SyncApiClient(httpClient: _httpClient, serverUrl: url).checkHealth();
      _emit(_state.copyWith(statusMessage: 'Conectado con $url'));
    } on SyncApiException catch (error) {
      _emit(_state.copyWith(statusMessage: error.userMessage));
    } finally {
      _emit(_state.copyWith(isTesting: false));
    }
  }

  Future<void> setDemoCorruptLap(bool enabled) async {
    await _settings.saveDemoCorruptLapEnabled(enabled);
    _emit(_state.copyWith(demoCorruptLapEnabled: enabled));
  }

  ServerUrl? _rejectInput(String message) {
    _emit(_state.copyWith(clearMessages: true, errorText: message));
    return null;
  }

  void _emit(SettingsUiState next) {
    if (_disposed) {
      return;
    }
    _state = next;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
