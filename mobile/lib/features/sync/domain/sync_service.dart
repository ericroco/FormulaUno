import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../../leaderboard/data/leaderboard_local_store.dart';
import '../../race/data/lap_local_store.dart';
import '../../race/domain/lap_record.dart';
import '../../settings/data/settings_store.dart';
import '../data/sync_api_client.dart';
import '../data/sync_api_dtos.dart';
import '../data/sync_api_exception.dart';
import 'sync_report.dart';

const defaultSyncBatchSize = 50;
const localStorageFailureMessage =
    'No se pudieron leer o guardar los datos en el celular. Intenta sincronizar de nuevo.';

final class SyncService {
  SyncService({
    required this._laps,
    required this._leaderboards,
    required this._settings,
    required this._httpClient,
    required List<String> trackIds,
    this._batchSize = defaultSyncBatchSize,
    this._now = DateTime.now,
  }) : _trackIds = List.unmodifiable(trackIds);

  final LapLocalStore _laps;
  final LeaderboardLocalStore _leaderboards;
  final SettingsStore _settings;
  final http.Client _httpClient;
  final List<String> _trackIds;
  final int _batchSize;
  final DateTime Function() _now;
  final ValueNotifier<bool> _syncing = ValueNotifier(false);
  Future<SyncReport>? _running;

  ValueListenable<bool> get syncing => _syncing;

  bool get isSyncing => _syncing.value;

  Future<SyncReport> synchronize() => _running ??= _runExclusive();

  void dispose() => _syncing.dispose();

  Future<SyncReport> _runExclusive() async {
    _syncing.value = true;
    try {
      return await _run();
    } on Exception catch (error) {
      debugPrint('Falló la sincronización: $error');
      return const SyncFailed(userMessage: localStorageFailureMessage);
    } finally {
      _syncing.value = false;
      _running = null;
    }
  }

  Future<SyncReport> _run() async {
    final serverUrl = await _settings.readServerUrl();
    if (serverUrl == null) {
      return const SyncNotConfigured();
    }
    final client = SyncApiClient(httpClient: _httpClient, serverUrl: serverUrl);
    final push = await _pushPendingLaps(client);
    final pushFailure = push.failure;
    if (pushFailure != null) {
      return SyncFailed(userMessage: pushFailure.userMessage, syncedBeforeFailure: push.totals.synced);
    }
    try {
      final pull = await _pullLeaderboards(client);
      return SyncCompleted(
        accepted: push.totals.accepted,
        duplicates: push.totals.duplicates,
        rejected: push.totals.rejected,
        tracksUpdated: pull.updated,
        trackWarnings: pull.warnings,
      );
    } on SyncApiException catch (error) {
      return SyncFailed(userMessage: error.userMessage, syncedBeforeFailure: push.totals.synced);
    }
  }

  Future<_PushOutcome> _pushPendingLaps(SyncApiClient client) async {
    final pending = await _laps.pendingLaps();
    var totals = const _PushTotals();
    for (var start = 0; start < pending.length; start += _batchSize) {
      final batch = pending.sublist(start, min(start + _batchSize, pending.length));
      try {
        totals = totals.plus(await _pushBatch(client, batch));
      } on SyncApiException catch (error) {
        return _PushOutcome(totals: totals, failure: error);
      }
    }
    return _PushOutcome(totals: totals);
  }

  Future<_PushTotals> _pushBatch(SyncApiClient client, List<LapRecord> batch) async {
    final results = await client.pushLapBatch(batch);
    await _laps.applyBatchResults(batch, results, _now().toUtc());
    return _PushTotals.fromResults(results);
  }

  Future<_PullTotals> _pullLeaderboards(SyncApiClient client) async {
    var totals = const _PullTotals();
    for (final trackId in _trackIds) {
      totals = totals.plus(await _pullTrack(client, trackId));
    }
    return totals;
  }

  Future<_PullTotals> _pullTrack(SyncApiClient client, String trackId) async {
    final cursor = await _leaderboards.cursorForTrack(trackId);
    try {
      final snapshot = await client.fetchLeaderboard(trackId: trackId, updatedAfter: cursor);
      final syncedAt = _now().toUtc();
      if (snapshot.changed) {
        await _leaderboards.replaceTrackSnapshot(snapshot: snapshot, syncedAt: syncedAt);
        return const _PullTotals(updated: 1);
      }
      final newCursor = snapshot.cursor;
      if (newCursor != null) {
        await _leaderboards.advanceCursor(trackId: trackId, cursor: newCursor, syncedAt: syncedAt);
      }
      return const _PullTotals();
    } on ServerRespondedWithError catch (error) {
      if (error.statusCode != 404) {
        rethrow;
      }
      return _PullTotals(warnings: ['El servidor no conoce el circuito $trackId']);
    }
  }
}

@immutable
final class _PushTotals {
  const _PushTotals({this.accepted = 0, this.duplicates = 0, this.rejected = 0});

  factory _PushTotals.fromResults(List<LapItemResult> results) {
    int count(LapItemStatus status) => results.where((result) => result.status == status).length;
    return _PushTotals(
      accepted: count(LapItemStatus.accepted),
      duplicates: count(LapItemStatus.duplicate),
      rejected: count(LapItemStatus.rejected),
    );
  }

  final int accepted;
  final int duplicates;
  final int rejected;

  int get synced => accepted + duplicates;

  _PushTotals plus(_PushTotals other) => _PushTotals(
        accepted: accepted + other.accepted,
        duplicates: duplicates + other.duplicates,
        rejected: rejected + other.rejected,
      );
}

@immutable
final class _PushOutcome {
  const _PushOutcome({required this.totals, this.failure});

  final _PushTotals totals;
  final SyncApiException? failure;
}

@immutable
final class _PullTotals {
  const _PullTotals({this.updated = 0, this.warnings = const []});

  final int updated;
  final List<String> warnings;

  _PullTotals plus(_PullTotals other) => _PullTotals(
        updated: updated + other.updated,
        warnings: [...warnings, ...other.warnings],
      );
}
