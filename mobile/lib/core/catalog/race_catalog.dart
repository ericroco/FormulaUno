import 'catalog_models.dart';

const raceDrivers = <Driver>[
  Driver(id: 'drv-01', name: 'Lucía Ferrán', team: 'Escudería Cóndor', carNumber: 7),
  Driver(id: 'drv-02', name: 'Tomás Ibarra', team: 'Escudería Cóndor', carNumber: 12),
  Driver(id: 'drv-03', name: 'Kenji Morioka', team: 'Aurora Racing', carNumber: 21),
  Driver(id: 'drv-04', name: 'Amara Nwosu', team: 'Aurora Racing', carNumber: 9),
  Driver(id: 'drv-05', name: 'Elias Brandt', team: 'Volta Motorsport', carNumber: 34),
  Driver(id: 'drv-06', name: 'Sofía Linares', team: 'Volta Motorsport', carNumber: 15),
  Driver(id: 'drv-07', name: 'Rafael Quintero', team: 'Tormenta GP', carNumber: 26),
  Driver(id: 'drv-08', name: 'Nadia Volkova', team: 'Tormenta GP', carNumber: 41),
  Driver(id: 'drv-09', name: 'Matías Oyarzún', team: 'Halcón Azul', carNumber: 52),
  Driver(id: 'drv-10', name: 'Ingrid Haugland', team: 'Halcón Azul', carNumber: 68),
  Driver(id: 'drv-11', name: 'Diego Arrieta', team: 'Nébula Racing', carNumber: 73),
  Driver(id: 'drv-12', name: 'Chloé Marchand', team: 'Nébula Racing', carNumber: 88),
];

const raceTracks = <Track>[
  Track(id: 'trk-andes', name: 'Circuito Valle Andino'),
  Track(id: 'trk-costa', name: 'Autódromo Costa Azul'),
  Track(id: 'trk-bosque', name: 'Circuito Bosque Norte'),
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
