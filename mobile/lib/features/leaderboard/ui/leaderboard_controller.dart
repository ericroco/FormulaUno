import 'package:flutter/foundation.dart';

import '../../race/data/lap_local_store.dart';
import '../../sync/domain/sync_report.dart';
import '../../sync/domain/sync_service.dart';
import '../data/leaderboard_local_store.dart';
import '../domain/provisional_leaderboard.dart';
import 'leaderboard_ui_state.dart';

final class LeaderboardController extends ChangeNotifier {
  LeaderboardController({
    required this._leaderboards,
    required this._laps,
    required this._syncService,
    required String initialTrackId,
  }) : _state = LeaderboardUiState(trackId: initialTrackId);

  final LeaderboardLocalStore _leaderboards;
  final LapLocalStore _laps;
  final SyncService _syncService;
  LeaderboardUiState _state;
  bool _disposed = false;

  LeaderboardUiState get state => _state;

  ValueListenable<bool> get syncing => _syncService.syncing;

  Future<void> loadTrack(String trackId) async {
    _emit(_state.copyWith(trackId: trackId, isLoading: true));
    final downloaded = await _leaderboards.entriesForTrack(trackId);
    final lastSyncedAt = await _leaderboards.lastSyncedAt(trackId);
    final localLaps = await _laps.lapsMissingFromLeaderboard(trackId, downloadedAt: lastSyncedAt);
    final unsynced = await _laps.unsyncedLapsForTrack(trackId);
    final pendingCount = await _laps.pendingCount();
    if (_state.trackId != trackId) {
      return;
    }
    _emit(LeaderboardUiState(
      trackId: trackId,
      entries: combineWithLocalLaps(downloaded: downloaded, localLaps: localLaps),
      unsyncedLaps: unsynced,
      lastSyncedAt: lastSyncedAt,
      pendingCount: pendingCount,
    ));
  }

  Future<SyncReport> synchronize() async {
    final report = await _syncService.synchronize();
    await loadTrack(_state.trackId);
    return report;
  }

  void _emit(LeaderboardUiState next) {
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

String describeSyncReport(SyncReport report) {
  return switch (report) {
    SyncCompleted(sent: 0, :final trackWarnings) =>
      _withWarnings('No había vueltas pendientes. Clasificación actualizada.', trackWarnings),
    SyncCompleted(:final sent, :final duplicates, :final rejected, :final trackWarnings) => _withWarnings(
        'Sincronizadas $sent vueltas ($duplicates duplicadas, $rejected rechazadas). Clasificación actualizada.',
        trackWarnings,
      ),
    SyncFailed(:final userMessage) => userMessage,
    SyncNotConfigured() => 'La dirección del servidor no es válida: corrígela en Ajustes para sincronizar.',
  };
}

String _withWarnings(String message, List<String> warnings) {
  return warnings.isEmpty ? message : '$message ${warnings.join('. ')}.';
}
