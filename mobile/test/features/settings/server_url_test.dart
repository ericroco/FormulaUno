import 'package:flutter_test/flutter_test.dart';
import 'package:formula_uno/features/settings/domain/server_url.dart';

String? validValue(String raw) {
  return switch (ServerUrl.parse(raw)) {
    ValidServerUrl(:final url) => url.value,
    InvalidServerUrl() => null,
  };
}

void main() {
  test('accepts a LAN address with port', () {
    expect(validValue('http://192.168.1.50:8080'), 'http://192.168.1.50:8080');
  });

  test('release builds only accept https', () {
    expect(ServerUrl.parse('http://10.0.2.2:8080', allowCleartext: false), isA<InvalidServerUrl>());
    expect(ServerUrl.parse('https://formula-uno.local', allowCleartext: false), isA<ValidServerUrl>());
  });

  test('trims spaces and removes the trailing slash', () {
    expect(validValue('  http://192.168.1.50:8080/  '), 'http://192.168.1.50:8080');
  });

  test('accepts https without port', () {
    expect(validValue('https://formula-uno.local'), 'https://formula-uno.local');
  });

  test('rejects invalid addresses', () {
    const invalid = [
      '',
      '192.168.1.50:8080',
      'ftp://192.168.1.50',
      'http://',
      'http://192.168.1.50:8080/api',
      'http://192.168.1.50:8080?x=1',
      'http://192.168.1.50:0',
      'http://192.168.1.50:70000',
    ];
    for (final raw in invalid) {
      expect(ServerUrl.parse(raw), isA<InvalidServerUrl>(), reason: raw);
    }
  });

  test('builds endpoints with encoded query parameters', () {
    final url = (ServerUrl.parse('http://10.0.0.2:8080') as ValidServerUrl).url;
    final uri = url.endpoint('/leaderboard', {'track_id': 'trk-andes', 'updated_after': '2026-12-21T18:40:12.456123+00:00'});
    expect(uri.toString(), contains('updated_after=2026-12-21T18%3A40%3A12.456123%2B00%3A00'));
  });
}
