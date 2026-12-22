import 'dart:async';
import 'dart:io';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:formula_uno/features/race/domain/lap_record.dart';
import 'package:formula_uno/features/settings/domain/server_url.dart';
import 'package:formula_uno/features/sync/data/sync_api_client.dart';
import 'package:formula_uno/features/sync/data/sync_api_dtos.dart';
import 'package:formula_uno/features/sync/data/sync_api_exception.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../../support/http_fakes.dart';

final serverUrl = (ServerUrl.parse('http://192.168.1.50:8080') as ValidServerUrl).url;

final sampleLap = LapRecord(
  id: '0f8b6c1e-6a4d-4c2b-9a51-3c1f2d7e9a10',
  driverId: 'lucia-ferran',
  trackId: 'valle-andino',
  lapMs: 78532,
  recordedAt: DateTime.utc(2026, 12, 21, 18, 25, 1, 123),
  syncStatus: SyncStatus.pending,
);

SyncApiClient clientFor(http.Client httpClient, {Duration timeout = const Duration(seconds: 10)}) {
  return SyncApiClient(httpClient: httpClient, serverUrl: serverUrl, timeout: timeout);
}

void main() {
  test('sends the batch as JSON and parses item results', () async {
    final requests = <http.Request>[];
    final client = clientFor(recordingClient(requests, (request) async {
      return jsonResponse(envelope({
        'results': [itemResult(0, 'rejected', id: sampleLap.id, reasonCode: 'lap_ms_below_minimum')],
      }));
    }));
    final results = await client.pushLapBatch([sampleLap]);
    expect(requests.single.url.toString(), 'http://192.168.1.50:8080/sync/batch');
    final sent = jsonDecode(requests.single.body) as Map<String, Object?>;
    expect(sent['laps'], [
      {
        'id': sampleLap.id,
        'driver_id': 'lucia-ferran',
        'track_id': 'valle-andino',
        'lap_ms': 78532,
        'recorded_at': '2026-12-21T18:25:01.123Z',
      },
    ]);
    expect(results.single.status, LapItemStatus.rejected);
    expect(results.single.reasonCode, 'lap_ms_below_minimum');
  });

  test('throws UnexpectedServerResponse on malformed JSON', () async {
    final client = clientFor(MockClient((request) async => http.Response('<html>', 200)));
    expect(client.pushLapBatch([sampleLap]), throwsA(isA<UnexpectedServerResponse>()));
  });

  test('converts a ClientException into ServerUnreachable', () async {
    final client = clientFor(MockClient((request) async => throw http.ClientException('sin red')));
    expect(client.checkHealth(), throwsA(isA<ServerUnreachable>()));
  });

  test('converts a TLS handshake failure into ServerUnreachable', () async {
    final client = clientFor(MockClient((request) async => throw const HandshakeException('no es TLS')));
    expect(client.checkHealth(), throwsA(isA<ServerUnreachable>()));
  });

  test('converts a timeout into ServerUnreachable', () async {
    final client = clientFor(
      MockClient((request) => Completer<http.Response>().future),
      timeout: const Duration(milliseconds: 20),
    );
    expect(client.checkHealth(), throwsA(isA<ServerUnreachable>()));
  });

  test('maps an error envelope into ServerRespondedWithError', () async {
    final client = clientFor(MockClient((request) async {
      return jsonResponse(errorEnvelope('storage_unavailable', 'sin base'), status: 503);
    }));
    await expectLater(
      client.checkHealth(),
      throwsA(isA<ServerRespondedWithError>()
          .having((error) => error.statusCode, 'statusCode', 503)
          .having((error) => error.code, 'code', 'storage_unavailable')),
    );
  });

  test('builds the leaderboard uri without updated_after the first time', () async {
    final requests = <http.Request>[];
    final client = clientFor(recordingClient(requests, (request) async {
      return jsonResponse(leaderboardBody(trackId: 'valle-andino', changed: true, cursor: 'c1'));
    }));
    await client.fetchLeaderboard(trackId: 'valle-andino');
    await client.fetchLeaderboard(trackId: 'valle-andino', updatedAfter: '2026-12-21T18:40:12.456123Z');
    expect(requests[0].url.queryParameters, {'track_id': 'valle-andino'});
    expect(requests[1].url.queryParameters['updated_after'], '2026-12-21T18:40:12.456123Z');
    expect(requests[1].url.toString(), contains('updated_after=2026-12-21T18%3A40%3A12.456123Z'));
  });

  test('parses leaderboard entries with accents', () async {
    final client = clientFor(MockClient((request) async {
      return jsonResponse(leaderboardBody(
        trackId: 'valle-andino',
        changed: true,
        cursor: 'c1',
        entries: [
          {...entryJson(1, 'lucia-ferran', 77210, 25), 'driver_name': 'Lucía Ferrán'},
        ],
      ));
    }));
    final snapshot = await client.fetchLeaderboard(trackId: 'valle-andino');
    expect(snapshot.entries.single.driverName, 'Lucía Ferrán');
    expect(snapshot.entries.single.points, 25);
    expect(snapshot.cursor, 'c1');
  });
}
