CREATE TABLE drivers (
    id TEXT PRIMARY KEY,
    display_name TEXT NOT NULL,
    team_name TEXT NOT NULL,
    car_number SMALLINT NOT NULL UNIQUE CHECK (car_number BETWEEN 1 AND 99)
);

CREATE TABLE tracks (
    id TEXT PRIMARY KEY,
    display_name TEXT NOT NULL,
    last_change_at TIMESTAMPTZ
);

CREATE TABLE laps (
    id UUID PRIMARY KEY,
    driver_id TEXT NOT NULL REFERENCES drivers (id),
    track_id TEXT NOT NULL REFERENCES tracks (id),
    lap_ms INTEGER NOT NULL CHECK (lap_ms > 0),
    recorded_at TIMESTAMPTZ NOT NULL,
    received_at TIMESTAMPTZ NOT NULL
);

CREATE INDEX laps_track_received_at_idx ON laps (track_id, received_at);
