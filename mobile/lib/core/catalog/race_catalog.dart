import 'catalog_models.dart';

const raceDrivers = <Driver>[
  Driver(id: 'lucia-ferran', name: 'Lucía Ferrán', team: 'Escudería Cóndor', carNumber: 7, paceFactor: 0.985),
  Driver(id: 'tomas-ibarra', name: 'Tomás Ibarra', team: 'Escudería Cóndor', carNumber: 12, paceFactor: 0.992),
  Driver(id: 'kenji-morioka', name: 'Kenji Morioka', team: 'Aurora Racing', carNumber: 21, paceFactor: 0.988),
  Driver(id: 'amara-nwosu', name: 'Amara Nwosu', team: 'Aurora Racing', carNumber: 9, paceFactor: 0.996),
  Driver(id: 'elias-brandt', name: 'Elias Brandt', team: 'Volta Motorsport', carNumber: 34, paceFactor: 1.000),
  Driver(id: 'sofia-linares', name: 'Sofía Linares', team: 'Volta Motorsport', carNumber: 15, paceFactor: 0.994),
  Driver(id: 'rafael-quintero', name: 'Rafael Quintero', team: 'Tormenta GP', carNumber: 26, paceFactor: 1.006),
  Driver(id: 'nadia-volkova', name: 'Nadia Volkova', team: 'Tormenta GP', carNumber: 41, paceFactor: 1.003),
  Driver(id: 'matias-oyarzun', name: 'Matías Oyarzún', team: 'Halcón Azul', carNumber: 52, paceFactor: 1.012),
  Driver(id: 'ingrid-haugland', name: 'Ingrid Haugland', team: 'Halcón Azul', carNumber: 68, paceFactor: 1.009),
  Driver(id: 'diego-arrieta', name: 'Diego Arrieta', team: 'Nébula Racing', carNumber: 73, paceFactor: 1.021),
  Driver(id: 'chloe-marchand', name: 'Chloé Marchand', team: 'Nébula Racing', carNumber: 88, paceFactor: 1.030),
];

const raceTracks = <Track>[
  Track(id: 'valle-andino', name: 'Circuito Valle Andino', referenceLapMs: 78500),
  Track(id: 'costa-azul', name: 'Autódromo Costa Azul', referenceLapMs: 92300),
  Track(id: 'bosque-norte', name: 'Circuito Bosque Norte', referenceLapMs: 71800),
  Track(id: 'desierto-rojo', name: 'Gran Premio Desierto Rojo', referenceLapMs: 101200),
];

List<String> get raceTrackIds => [for (final track in raceTracks) track.id];

String driverNameFor(String driverId) {
  for (final driver in raceDrivers) {
    if (driver.id == driverId) {
      return driver.name;
    }
  }
  return driverId;
}

String trackNameFor(String trackId) {
  for (final track in raceTracks) {
    if (track.id == trackId) {
      return track.name;
    }
  }
  return trackId;
}
