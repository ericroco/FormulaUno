import 'package:sqflite/sqflite.dart';

import '../../../core/config/api_config.dart';
import '../domain/server_url.dart';

final class SettingsStore {
  SettingsStore(this._database, {this._defaultServerUrl = apiUrl});

  final Database _database;
  final String _defaultServerUrl;

  static const serverUrlKey = 'server_base_url';
  static const demoCorruptLapKey = 'demo_corrupt_lap_enabled';

  Future<ServerUrl?> readServerUrl() async {
    final raw = await _readValue(_database, serverUrlKey) ?? _defaultServerUrl;
    return switch (ServerUrl.parse(raw)) {
      ValidServerUrl(:final url) => url,
      InvalidServerUrl() => null,
    };
  }

  Future<void> saveServerUrl(ServerUrl url) {
    return _database.transaction((transaction) async {
      final current = await _readValue(transaction, serverUrlKey) ?? _defaultServerUrl;
      if (current != url.value) {
        await transaction.delete('leaderboard_entries');
        await transaction.delete('track_sync_state');
      }
      await _writeValue(transaction, serverUrlKey, url.value);
    });
  }

  Future<bool> readDemoCorruptLapEnabled() async {
    return await _readValue(_database, demoCorruptLapKey) == 'true';
  }

  Future<void> saveDemoCorruptLapEnabled(bool enabled) {
    return _writeValue(_database, demoCorruptLapKey, enabled ? 'true' : 'false');
  }

  static Future<String?> _readValue(DatabaseExecutor executor, String key) async {
    final rows = await executor.query(
      'app_settings',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first['value'] as String?;
  }

  static Future<void> _writeValue(DatabaseExecutor executor, String key, String value) async {
    await executor.insert(
      'app_settings',
      {'key': key, 'value': value},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }
}
