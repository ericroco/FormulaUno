import 'package:flutter/foundation.dart';
import 'package:flutter_3d_controller/flutter_3d_controller.dart';

const raceSceneAsset = 'assets/models/race_scene.glb';
const lapAnimationName = 'VueltaCompleta';

abstract interface class RaceSceneController {
  Future<void> startLapAnimation();

  Future<void> stopLapAnimation();
}

final class ModelViewerRaceSceneController implements RaceSceneController {
  ModelViewerRaceSceneController(this.viewerController);

  final Flutter3DController viewerController;
  bool _lapInProgress = false;

  @override
  Future<void> startLapAnimation() async {
    _lapInProgress = true;
    await _playWhenLoaded();
  }

  @override
  Future<void> stopLapAnimation() async {
    _lapInProgress = false;
    if (!viewerController.onModelLoaded.value) {
      return;
    }
    try {
      viewerController.pauseAnimation();
    } on Exception catch (error) {
      debugPrint('No se pudo pausar la animación 3D: $error');
    }
  }

  Future<void> onSceneLoaded() => _playWhenLoaded();

  void prepareReload() {
    viewerController.onModelLoaded = ValueNotifier(false);
  }

  Future<void> _playWhenLoaded() async {
    if (!_lapInProgress || !viewerController.onModelLoaded.value) {
      return;
    }
    try {
      final available = await viewerController.getAvailableAnimations();
      if (!_lapInProgress) {
        return;
      }
      final animationName = available.contains(lapAnimationName) || available.isEmpty
          ? lapAnimationName
          : available.first;
      viewerController.playAnimation(animationName: animationName, loopCount: 1);
    } on Exception catch (error) {
      debugPrint('No se pudo reproducir la animación 3D: $error');
    }
  }
}
