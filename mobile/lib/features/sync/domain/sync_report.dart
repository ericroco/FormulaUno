import 'package:flutter/foundation.dart';

@immutable
sealed class SyncReport {
  const SyncReport();
}

final class SyncCompleted extends SyncReport {
  const SyncCompleted({
    required this.accepted,
    required this.duplicates,
    required this.rejected,
    required this.tracksUpdated,
    this.trackWarnings = const [],
  });

  final int accepted;
  final int duplicates;
  final int rejected;
  final int tracksUpdated;
  final List<String> trackWarnings;

  int get sent => accepted + duplicates + rejected;
}

final class SyncFailed extends SyncReport {
  const SyncFailed({required this.userMessage, this.syncedBeforeFailure = 0});

  final String userMessage;
  final int syncedBeforeFailure;
}

final class SyncNotConfigured extends SyncReport {
  const SyncNotConfigured();
}
