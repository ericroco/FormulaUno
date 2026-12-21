import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

typedef Responder = Future<http.Response> Function(http.Request request);

MockClient recordingClient(List<http.Request> log, Responder responder) {
  return MockClient((request) {
    log.add(request);
    return responder(request);
  });
}

http.Response jsonResponse(Object body, {int status = 200}) {
  return http.Response(
    jsonEncode(body),
    status,
    headers: {'content-type': 'application/json; charset=utf-8'},
  );
}

Map<String, Object?> envelope(Map<String, Object?> data) {
  return {'success': true, 'data': data, 'error': null};
}

Map<String, Object?> errorEnvelope(String code, String message) {
  return {
    'success': false,
    'data': null,
    'error': {'code': code, 'message': message},
  };
}

Map<String, Object?> itemResult(int index, String status, {String? id, String? reasonCode}) {
  return {
    'index': index,
    'id': id,
    'status': status,
    'reason': reasonCode == null ? null : {'code': reasonCode, 'message': 'motivo $reasonCode'},
  };
}

Map<String, Object?> acceptAllBatch(http.Request request) {
  final laps = (jsonDecode(request.body) as Map<String, Object?>)['laps']! as List<Object?>;
  return envelope({
    'results': [
      for (var index = 0; index < laps.length; index++)
        itemResult(index, 'accepted', id: (laps[index]! as Map<String, Object?>)['id'] as String?),
    ],
  });
}

Map<String, Object?> leaderboardBody({
  required String trackId,
  required bool changed,
  String? cursor,
  List<Map<String, Object?>> entries = const [],
}) {
  return envelope({'track_id': trackId, 'changed': changed, 'cursor': cursor, 'entries': entries});
}

Map<String, Object?> entryJson(int position, String driverId, int bestLapMs, int points) {
  return {
    'position': position,
    'driver_id': driverId,
    'driver_name': 'Piloto $driverId',
    'team_name': 'Equipo',
    'best_lap_ms': bestLapMs,
    'best_lap_id': '00000000-0000-4000-8000-00000000000$position',
    'lap_count': 1,
    'points': points,
  };
}
