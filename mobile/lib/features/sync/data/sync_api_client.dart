import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../../leaderboard/domain/leaderboard_snapshot.dart';
import '../../race/domain/lap_record.dart';
import '../../settings/domain/server_url.dart';
import 'sync_api_dtos.dart';
import 'sync_api_exception.dart';

const defaultRequestTimeout = Duration(seconds: 10);

final class SyncApiClient {
  SyncApiClient({
    required this._httpClient,
    required this._serverUrl,
    this._timeout = defaultRequestTimeout,
  });

  static const _jsonHeaders = {'Content-Type': 'application/json'};

  final http.Client _httpClient;
  final ServerUrl _serverUrl;
  final Duration _timeout;

  Future<List<LapItemResult>> pushLapBatch(List<LapRecord> laps) async {
    final body = jsonEncode({'laps': laps.map(lapToJson).toList()});
    final decoded = await _send(
      () => _httpClient.post(_serverUrl.endpoint('/sync/batch'), headers: _jsonHeaders, body: body),
    );
    return _parse(() => parseBatchResults(decoded));
  }

  Future<LeaderboardSnapshot> fetchLeaderboard({required String trackId, String? updatedAfter}) async {
    final query = {'track_id': trackId, 'updated_after': ?updatedAfter};
    final decoded = await _send(() => _httpClient.get(_serverUrl.endpoint('/leaderboard', query)));
    return _parse(() => parseLeaderboard(decoded, requestedTrackId: trackId));
  }

  Future<void> checkHealth() async {
    final decoded = await _send(() => _httpClient.get(_serverUrl.endpoint('/health')));
    _parse(() => parseHealth(decoded));
  }

  Future<Object?> _send(Future<http.Response> Function() request) async {
    final http.Response response;
    try {
      response = await request().timeout(_timeout);
    } on TimeoutException {
      throw ServerUnreachable(_serverUrl.value);
    } on SocketException {
      throw ServerUnreachable(_serverUrl.value);
    } on http.ClientException {
      throw ServerUnreachable(_serverUrl.value);
    }
    final isSuccess = response.statusCode >= 200 && response.statusCode < 300;
    final decoded = _decodeJson(response, isSuccess: isSuccess);
    if (!isSuccess) {
      final error = parseErrorBody(decoded);
      throw ServerRespondedWithError(
        statusCode: response.statusCode,
        code: error.code,
        message: error.message,
      );
    }
    return decoded;
  }

  Object? _decodeJson(http.Response response, {required bool isSuccess}) {
    try {
      return jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException catch (error) {
      if (isSuccess) {
        throw UnexpectedServerResponse('JSON mal formado: ${error.message}');
      }
      return null;
    }
  }

  T _parse<T>(T Function() parse) {
    try {
      return parse();
    } on FormatException catch (error) {
      throw UnexpectedServerResponse(error.message);
    }
  }
}
