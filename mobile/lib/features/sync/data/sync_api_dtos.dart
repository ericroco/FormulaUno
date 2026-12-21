import 'package:flutter/foundation.dart';

import '../../leaderboard/domain/leaderboard_entry.dart';
import '../../leaderboard/domain/leaderboard_snapshot.dart';
import '../../race/domain/lap_record.dart';

enum LapItemStatus {
  accepted,
  duplicate,
  rejected;

  static LapItemStatus fromWire(String raw) {
    return switch (raw) {
      'accepted' => LapItemStatus.accepted,
      'duplicate' => LapItemStatus.duplicate,
      'rejected' => LapItemStatus.rejected,
      _ => throw FormatException('estado de vuelta desconocido: $raw'),
    };
  }
}

@immutable
final class LapItemResult {
  const LapItemResult({
    required this.index,
    required this.status,
    this.id,
    this.reasonCode,
    this.reasonMessage,
  });

  final int index;
  final String? id;
  final LapItemStatus status;
  final String? reasonCode;
  final String? reasonMessage;
}

typedef ApiErrorBody = ({String? code, String? message});

Map<String, Object> lapToJson(LapRecord lap) {
  return {
    'id': lap.id,
    'driver_id': lap.driverId,
    'track_id': lap.trackId,
    'lap_ms': lap.lapMs,
    'recorded_at': lap.recordedAt.toUtc().toIso8601String(),
  };
}

List<LapItemResult> parseBatchResults(Object? decoded) {
  final results = _successData(decoded)['results'];
  if (results is! List<Object?>) {
    throw const FormatException('la respuesta del lote no trae data.results');
  }
  return results.map(_parseItemResult).toList(growable: false);
}

LeaderboardSnapshot parseLeaderboard(Object? decoded, {required String requestedTrackId}) {
  final data = _successData(decoded);
  final changed = data['changed'];
  final cursor = data['cursor'];
  final entries = data['entries'];
  if (changed is! bool || entries is! List<Object?> || (cursor != null && cursor is! String)) {
    throw const FormatException('la clasificación no trae changed, cursor o entries válidos');
  }
  return LeaderboardSnapshot(
    trackId: requestedTrackId,
    changed: changed,
    cursor: cursor as String?,
    entries: entries.map(_parseEntry).toList(growable: false),
  );
}

void parseHealth(Object? decoded) {
  if (_successData(decoded)['status'] != 'ok') {
    throw const FormatException('/health no respondió status ok');
  }
}

ApiErrorBody parseErrorBody(Object? decoded) {
  if (decoded is Map<String, Object?> && decoded['error'] is Map<String, Object?>) {
    final error = decoded['error']! as Map<String, Object?>;
    return (code: _optionalString(error['code']), message: _optionalString(error['message']));
  }
  return (code: null, message: null);
}

Map<String, Object?> _successData(Object? decoded) {
  if (decoded is Map<String, Object?> && decoded['success'] == true && decoded['data'] is Map<String, Object?>) {
    return decoded['data']! as Map<String, Object?>;
  }
  throw const FormatException('la respuesta no tiene el sobre {success, data, error}');
}

LapItemResult _parseItemResult(Object? item) {
  if (item is! Map<String, Object?>) {
    throw const FormatException('resultado de lote inválido');
  }
  final index = item['index'];
  final status = item['status'];
  if (index is! int || status is! String) {
    throw const FormatException('resultado de lote sin index o status');
  }
  final reason = item['reason'];
  final reasonFields = reason is Map<String, Object?> ? reason : const <String, Object?>{};
  return LapItemResult(
    index: index,
    id: _optionalString(item['id']),
    status: LapItemStatus.fromWire(status),
    reasonCode: _optionalString(reasonFields['code']),
    reasonMessage: _optionalString(reasonFields['message']),
  );
}

LeaderboardEntry _parseEntry(Object? item) {
  if (item is! Map<String, Object?>) {
    throw const FormatException('fila de clasificación inválida');
  }
  return LeaderboardEntry(
    position: _requiredInt(item, 'position'),
    driverId: _requiredString(item, 'driver_id'),
    driverName: _requiredString(item, 'driver_name'),
    teamName: _requiredString(item, 'team_name'),
    bestLapMs: _requiredInt(item, 'best_lap_ms'),
    bestLapId: _requiredString(item, 'best_lap_id'),
    lapCount: _requiredInt(item, 'lap_count'),
    points: _requiredInt(item, 'points'),
  );
}

String? _optionalString(Object? value) => value is String ? value : null;

String _requiredString(Map<String, Object?> fields, String key) {
  final value = fields[key];
  if (value is String) {
    return value;
  }
  throw FormatException('falta el campo de texto $key');
}

int _requiredInt(Map<String, Object?> fields, String key) {
  final value = fields[key];
  if (value is int) {
    return value;
  }
  throw FormatException('falta el campo numérico $key');
}
