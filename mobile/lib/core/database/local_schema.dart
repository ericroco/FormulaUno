const localSchemaVersion = 2;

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
  [
    'DROP TABLE leaderboard_entries',
    '''
CREATE TABLE leaderboard_entries (
  track_id TEXT NOT NULL,
  position INTEGER NOT NULL,
  driver_id TEXT NOT NULL,
  best_lap_ms INTEGER NOT NULL,
  points INTEGER NOT NULL,
  PRIMARY KEY (track_id, position)
)''',
    'DROP TABLE sync_cursors',
    '''
CREATE TABLE track_sync_state (
  track_id TEXT PRIMARY KEY,
  server_time TEXT NOT NULL,
  last_synced_at_ms INTEGER NOT NULL
)''',
    "UPDATE laps SET driver_id = 'drv-01' WHERE driver_id = 'lucia-ferran'",
    "UPDATE laps SET driver_id = 'drv-02' WHERE driver_id = 'tomas-ibarra'",
    "UPDATE laps SET driver_id = 'drv-03' WHERE driver_id = 'kenji-morioka'",
    "UPDATE laps SET driver_id = 'drv-04' WHERE driver_id = 'amara-nwosu'",
    "UPDATE laps SET driver_id = 'drv-05' WHERE driver_id = 'elias-brandt'",
    "UPDATE laps SET driver_id = 'drv-06' WHERE driver_id = 'sofia-linares'",
    "UPDATE laps SET driver_id = 'drv-07' WHERE driver_id = 'rafael-quintero'",
    "UPDATE laps SET driver_id = 'drv-08' WHERE driver_id = 'nadia-volkova'",
    "UPDATE laps SET driver_id = 'drv-09' WHERE driver_id = 'matias-oyarzun'",
    "UPDATE laps SET driver_id = 'drv-10' WHERE driver_id = 'ingrid-haugland'",
    "UPDATE laps SET driver_id = 'drv-11' WHERE driver_id = 'diego-arrieta'",
    "UPDATE laps SET driver_id = 'drv-12' WHERE driver_id = 'chloe-marchand'",
    "UPDATE laps SET track_id = 'trk-andes' WHERE track_id = 'valle-andino'",
    "UPDATE laps SET track_id = 'trk-costa' WHERE track_id = 'costa-azul'",
    "UPDATE laps SET track_id = 'trk-bosque' WHERE track_id = 'bosque-norte'",
  ],
];
