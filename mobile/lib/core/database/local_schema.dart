const localSchemaVersion = 1;

const localSchemaMigrations = <List<String>>[
  [
    '''
CREATE TABLE laps (
  id TEXT PRIMARY KEY,
  driver_id TEXT NOT NULL,
  track_id TEXT NOT NULL,
  lap_ms INTEGER NOT NULL,
  recorded_at_ms INTEGER NOT NULL,
  sync_status TEXT NOT NULL CHECK (sync_status IN ('pending', 'synced', 'rejected')),
  reject_code TEXT,
  reject_message TEXT,
  synced_at_ms INTEGER
)''',
    'CREATE INDEX laps_sync_status_idx ON laps (sync_status, recorded_at_ms)',
    'CREATE INDEX laps_track_idx ON laps (track_id)',
    '''
CREATE TABLE leaderboard_entries (
  track_id TEXT NOT NULL,
  position INTEGER NOT NULL,
  driver_id TEXT NOT NULL,
  driver_name TEXT NOT NULL,
  team_name TEXT NOT NULL,
  best_lap_ms INTEGER NOT NULL,
  best_lap_id TEXT NOT NULL,
  lap_count INTEGER NOT NULL,
  points INTEGER NOT NULL,
  PRIMARY KEY (track_id, position)
)''',
    '''
CREATE TABLE sync_cursors (
  track_id TEXT PRIMARY KEY,
  cursor TEXT,
  last_synced_at_ms INTEGER NOT NULL
)''',
    '''
CREATE TABLE app_settings (
  key TEXT PRIMARY KEY,
  value TEXT NOT NULL
)''',
  ],
];
