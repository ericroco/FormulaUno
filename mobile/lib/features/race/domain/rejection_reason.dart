String describeRejection(String? code) {
  return switch (code) {
    'lap_too_fast' => 'Tiempo imposible: debe superar los 40 segundos',
    'lap_too_slow' => 'Tiempo demasiado largo para una vuelta',
    'unknown_driver' || 'invalid_driver_id' => 'El servidor no conoce al piloto',
    'unknown_track' || 'invalid_track_id' => 'El servidor no conoce el circuito',
    'lap_id_conflict' => 'Ya existe otra vuelta distinta con el mismo identificador',
    null => 'Rechazada por el servidor',
    _ => 'Rechazada por el servidor ($code)',
  };
}
