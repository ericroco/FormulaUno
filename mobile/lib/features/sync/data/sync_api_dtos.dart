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
  const LapItemResult({required this.id, required this.status, this.reason});

  final String id;
  final LapItemStatus status;
  final String? reason;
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
  final results = _jsonObject(decoded)['results'];
  if (results is! List<Object?>) {
    throw const FormatException('la respuesta del lote no trae results');
  }
  return results.map(_parseItemResult).toList(growable: false);
}

LeaderboardSnapshot parseLeaderboard(Object? decoded, {required String requestedTrackId}) {
  final data = _jsonObject(decoded);
  final changed = data['changed'];
  final serverTime = data['server_time'];
  final entries = data['entries'];
  if (changed is! bool || entries is! List<Object?> || serverTime is! String) {
    throw const FormatException('la clasificación no trae changed, server_time o entries válidos');
  }
  return LeaderboardSnapshot(
    trackId: requestedTrackId,
    changed: changed,
    serverTime: serverTime,
    entries: entries.map(_parseEntry).toList(growable: false),
  );
}

void parseHealth(Object? decoded) {
  if (_jsonObject(decoded)['status'] != 'ok') {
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

Map<String, Object?> _jsonObject(Object? decoded) {
  if (decoded is Map<String, Object?>) {
    return decoded;
  }
  throw const FormatException('la respuesta no es un objeto JSON');
}

LapItemResult _parseItemResult(Object? item) {
  final result = _jsonObject(item);
  return LapItemResult(
    id: _requiredString(result, 'id'),
    status: LapItemStatus.fromWire(_requiredString(result, 'status')),
    reason: _optionalString(result['reason']),
  );
}

LeaderboardEntry _parseEntry(Object? item) {
  if (item is! Map<String, Object?>) {
    throw const FormatException('fila de clasificación inválida');
  }
  return LeaderboardEntry(
    position: _requiredInt(item, 'position'),
    driverId: _requiredString(item, 'driver_id'),
    bestLapMs: _requiredInt(item, 'best_lap_ms'),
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
