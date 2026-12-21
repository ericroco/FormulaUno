INSERT INTO drivers (id, display_name, team_name, car_number) VALUES
    ('lucia-ferran', 'Lucía Ferrán', 'Escudería Cóndor', 7),
    ('tomas-ibarra', 'Tomás Ibarra', 'Escudería Cóndor', 12),
    ('kenji-morioka', 'Kenji Morioka', 'Aurora Racing', 21),
    ('amara-nwosu', 'Amara Nwosu', 'Aurora Racing', 9),
    ('elias-brandt', 'Elias Brandt', 'Volta Motorsport', 34),
    ('sofia-linares', 'Sofía Linares', 'Volta Motorsport', 15),
    ('rafael-quintero', 'Rafael Quintero', 'Tormenta GP', 26),
    ('nadia-volkova', 'Nadia Volkova', 'Tormenta GP', 41),
    ('matias-oyarzun', 'Matías Oyarzún', 'Halcón Azul', 52),
    ('ingrid-haugland', 'Ingrid Haugland', 'Halcón Azul', 68),
    ('diego-arrieta', 'Diego Arrieta', 'Nébula Racing', 73),
    ('chloe-marchand', 'Chloé Marchand', 'Nébula Racing', 88)
ON CONFLICT (id) DO NOTHING;

INSERT INTO tracks (id, display_name) VALUES
    ('valle-andino', 'Circuito Valle Andino'),
    ('costa-azul', 'Autódromo Costa Azul'),
    ('bosque-norte', 'Circuito Bosque Norte'),
    ('desierto-rojo', 'Gran Premio Desierto Rojo')
ON CONFLICT (id) DO NOTHING;
