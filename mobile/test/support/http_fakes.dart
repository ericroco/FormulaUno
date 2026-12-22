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

Map<String, Object?> errorBody(String code, String message) {
  return {
    'error': {'code': code, 'message': message},
  };
}

Map<String, Object?> itemResult(String id, String status, {String? reason}) {
  return {'id': id, 'status': status, 'reason': ?reason};
}

Map<String, Object?> acceptAllBatch(http.Request request) {
  final laps = (jsonDecode(request.body) as Map<String, Object?>)['laps']! as List<Object?>;
  return {
    'results': [
      for (final lap in laps) itemResult((lap! as Map<String, Object?>)['id']! as String, 'accepted'),
    ],
  };
}

Map<String, Object?> leaderboardBody({
  required String trackId,
  required bool changed,
  required String serverTime,
  List<Map<String, Object?>> entries = const [],
}) {
  return {'track_id': trackId, 'changed': changed, 'server_time': serverTime, 'entries': entries};
}

Map<String, Object?> entryJson(int position, String driverId, int bestLapMs, int points) {
  return {'position': position, 'driver_id': driverId, 'best_lap_ms': bestLapMs, 'points': points};
}
