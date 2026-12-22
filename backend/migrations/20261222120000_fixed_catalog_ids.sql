ALTER TABLE laps
    DROP CONSTRAINT laps_driver_id_fkey,
    DROP CONSTRAINT laps_track_id_fkey;

DELETE FROM laps WHERE track_id = 'desierto-rojo';
DELETE FROM tracks WHERE id = 'desierto-rojo';

UPDATE drivers SET id = renamed.new_id
FROM (VALUES
    ('lucia-ferran', 'drv-01'),
    ('tomas-ibarra', 'drv-02'),
    ('kenji-morioka', 'drv-03'),
    ('amara-nwosu', 'drv-04'),
    ('elias-brandt', 'drv-05'),
    ('sofia-linares', 'drv-06'),
    ('rafael-quintero', 'drv-07'),
    ('nadia-volkova', 'drv-08'),
    ('matias-oyarzun', 'drv-09'),
    ('ingrid-haugland', 'drv-10'),
    ('diego-arrieta', 'drv-11'),
    ('chloe-marchand', 'drv-12')
) AS renamed (old_id, new_id)
WHERE drivers.id = renamed.old_id;

UPDATE laps SET driver_id = renamed.new_id
FROM (VALUES
    ('lucia-ferran', 'drv-01'),
    ('tomas-ibarra', 'drv-02'),
    ('kenji-morioka', 'drv-03'),
    ('amara-nwosu', 'drv-04'),
    ('elias-brandt', 'drv-05'),
    ('sofia-linares', 'drv-06'),
    ('rafael-quintero', 'drv-07'),
    ('nadia-volkova', 'drv-08'),
    ('matias-oyarzun', 'drv-09'),
    ('ingrid-haugland', 'drv-10'),
    ('diego-arrieta', 'drv-11'),
    ('chloe-marchand', 'drv-12')
) AS renamed (old_id, new_id)
WHERE laps.driver_id = renamed.old_id;

UPDATE tracks SET id = renamed.new_id
FROM (VALUES
    ('valle-andino', 'trk-andes'),
    ('costa-azul', 'trk-costa'),
    ('bosque-norte', 'trk-bosque')
) AS renamed (old_id, new_id)
WHERE tracks.id = renamed.old_id;

UPDATE laps SET track_id = renamed.new_id
FROM (VALUES
    ('valle-andino', 'trk-andes'),
    ('costa-azul', 'trk-costa'),
    ('bosque-norte', 'trk-bosque')
) AS renamed (old_id, new_id)
WHERE laps.track_id = renamed.old_id;

ALTER TABLE laps
    ADD CONSTRAINT laps_driver_id_fkey FOREIGN KEY (driver_id) REFERENCES drivers (id),
    ADD CONSTRAINT laps_track_id_fkey FOREIGN KEY (track_id) REFERENCES tracks (id),
    ALTER COLUMN received_at SET DEFAULT clock_timestamp();

ALTER TABLE tracks DROP COLUMN last_change_at;
