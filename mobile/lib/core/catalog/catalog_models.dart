import 'package:flutter/foundation.dart';

@immutable
final class Driver {
  const Driver({
    required this.id,
    required this.name,
    required this.team,
    required this.carNumber,
    required this.paceFactor,
  });

  final String id;
  final String name;
  final String team;
  final int carNumber;
  final double paceFactor;
}

@immutable
final class Track {
  const Track({
    required this.id,
    required this.name,
    required this.referenceLapMs,
  });

  final String id;
  final String name;
  final int referenceLapMs;
}
