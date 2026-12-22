import 'package:flutter/foundation.dart';

import '../../../core/catalog/catalog_models.dart';
import '../domain/lap_record.dart';
import '../domain/lap_simulator.dart';

enum RacePhase { idle, running, finished, saving }

@immutable
final class RaceUiState {
  const RaceUiState({
    required this.phase,
    required this.driver,
    required this.track,
    this.plan,
    this.elapsed = Duration.zero,
    this.recentLaps = const [],
    this.pendingCount = 0,
    this.demoCorruptLapEnabled = false,
    this.errorMessage,
    this.savedMessage,
  });

  final RacePhase phase;
  final Driver driver;
  final Track track;
  final LapPlan? plan;
  final Duration elapsed;
  final List<LapRecord> recentLaps;
  final int pendingCount;
  final bool demoCorruptLapEnabled;
  final String? errorMessage;
  final String? savedMessage;

  bool get selectorsEnabled => phase == RacePhase.idle;

  bool get canStart => phase == RacePhase.idle;

  bool get canRegister => phase == RacePhase.finished;

  int get clockMs => plan?.simulatedMsAt(elapsed) ?? 0;

  double get progress => plan?.progressAt(elapsed) ?? 0;

  RaceUiState copyWith({
    RacePhase? phase,
    Driver? driver,
    Track? track,
    LapPlan? plan,
    Duration? elapsed,
    List<LapRecord>? recentLaps,
    int? pendingCount,
    bool? demoCorruptLapEnabled,
    String? errorMessage,
    String? savedMessage,
    bool clearMessages = false,
  }) {
    return RaceUiState(
      phase: phase ?? this.phase,
      driver: driver ?? this.driver,
      track: track ?? this.track,
      plan: plan ?? this.plan,
      elapsed: elapsed ?? this.elapsed,
      recentLaps: recentLaps ?? this.recentLaps,
      pendingCount: pendingCount ?? this.pendingCount,
      demoCorruptLapEnabled: demoCorruptLapEnabled ?? this.demoCorruptLapEnabled,
      errorMessage: clearMessages ? null : errorMessage ?? this.errorMessage,
      savedMessage: clearMessages ? null : savedMessage ?? this.savedMessage,
    );
  }
}
