import 'package:flutter/foundation.dart';

@immutable
final class Driver {
  const Driver({
    required this.id,
    required this.name,
    required this.team,
    required this.carNumber,
  });

  final String id;
  final String name;
  final String team;
  final int carNumber;
}

@immutable
final class Track {
  const Track({
    required this.id,
    required this.name,
  });

  final String id;
  final String name;
}
