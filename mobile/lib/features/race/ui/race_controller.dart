import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/catalog/catalog_models.dart';
import '../../../core/catalog/race_catalog.dart';
import '../../settings/data/settings_store.dart';
import '../data/lap_local_store.dart';
import '../domain/lap_record.dart';
import '../domain/lap_simulator.dart';
import 'race_ui_state.dart';
import 'widgets/race_scene_controller.dart';

typedef PeriodicTimerFactory = Timer Function(Duration period, void Function(Timer timer) onTick);

const raceTickInterval = Duration(milliseconds: 50);
const corruptDemoLapMs = 35000;
const _refreshFailedMessage = 'La vuelta se guardó, pero no se pudo actualizar la lista.';
const _saveFailedMessage = 'No se pudo guardar la vuelta en el celular. Intenta de nuevo.';

Timer _periodicTimer(Duration period, void Function(Timer timer) onTick) {
  return Timer.periodic(period, onTick);
}

final class RaceController extends ChangeNotifier {
  RaceController({
    required this._lapStore,
    required this._settings,
    required this._simulator,
    required this._scene,
    this._timerFactory = _periodicTimer,
  }) : _state = RaceUiState(
          phase: RacePhase.idle,
          driver: raceDrivers.first,
          track: raceTracks.first,
        );

  final LapLocalStore _lapStore;
  final SettingsStore _settings;
  final LapSimulator _simulator;
  final RaceSceneController _scene;
  final PeriodicTimerFactory _timerFactory;
  RaceUiState _state;
  Timer? _timer;
  int _ticks = 0;
  bool _disposed = false;

  RaceUiState get state => _state;

  Future<void> refresh() async {
    final recentLaps = await _lapStore.recentLaps();
    final pendingCount = await _lapStore.pendingCount();
    final demoEnabled = await _settings.readDemoCorruptLapEnabled();
    _emit(_state.copyWith(
      recentLaps: recentLaps,
      pendingCount: pendingCount,
      demoCorruptLapEnabled: demoEnabled,
    ));
  }

  void selectDriver(Driver driver) {
    if (_state.selectorsEnabled) {
      _emit(_state.copyWith(driver: driver));
    }
  }

  void selectTrack(Track track) {
    if (_state.selectorsEnabled) {
      _emit(_state.copyWith(track: track));
    }
  }

  void startLap() {
    if (!_state.canStart) {
      return;
    }
    final plan = _simulator.planLap(driver: _state.driver, track: _state.track);
    _ticks = 0;
    _emit(_state.copyWith(
      phase: RacePhase.running,
      plan: plan,
      elapsed: Duration.zero,
      clearError: true,
    ));
    _timer = _timerFactory(raceTickInterval, (_) => _onTick());
    unawaited(_scene.startLapAnimation());
  }

  Future<LapRecord?> registerLap() async {
    final plan = _state.plan;
    if (!_state.canRegister || plan == null) {
      return null;
    }
    return _saveLap(
      driverId: plan.driverId,
      trackId: plan.trackId,
      lapMs: plan.targetLapMs,
      phaseOnFailure: RacePhase.finished,
    );
  }

  Future<LapRecord?> registerCorruptDemoLap() async {
    if (_state.phase != RacePhase.idle || !_state.demoCorruptLapEnabled) {
      return null;
    }
    return _saveLap(
      driverId: _state.driver.id,
      trackId: _state.track.id,
      lapMs: corruptDemoLapMs,
      phaseOnFailure: RacePhase.idle,
    );
  }

  Future<LapRecord?> _saveLap({
    required String driverId,
    required String trackId,
    required int lapMs,
    required RacePhase phaseOnFailure,
  }) async {
    _emit(_state.copyWith(phase: RacePhase.saving, clearError: true));
    final LapRecord lap;
    try {
      lap = await _lapStore.savePendingLap(driverId: driverId, trackId: trackId, lapMs: lapMs);
    } on Exception {
      _emit(_state.copyWith(phase: phaseOnFailure, errorMessage: _saveFailedMessage));
      return null;
    }
    _emit(_state.copyWith(phase: RacePhase.idle, clearPlan: true, elapsed: Duration.zero));
    try {
      await refresh();
    } on Exception {
      _emit(_state.copyWith(errorMessage: _refreshFailedMessage));
    }
    return lap;
  }

  void _onTick() {
    final plan = _state.plan;
    if (_state.phase != RacePhase.running || plan == null) {
      return;
    }
    _ticks++;
    final elapsed = raceTickInterval * _ticks;
    if (!plan.isFinishedAt(elapsed)) {
      _emit(_state.copyWith(elapsed: elapsed));
      return;
    }
    _timer?.cancel();
    _timer = null;
    _emit(_state.copyWith(phase: RacePhase.finished, elapsed: plan.replayDuration));
    unawaited(_scene.stopLapAnimation());
  }

  void _emit(RaceUiState next) {
    if (_disposed) {
      return;
    }
    _state = next;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}
