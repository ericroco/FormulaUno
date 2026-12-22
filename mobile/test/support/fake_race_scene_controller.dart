import 'package:formula_uno/features/race/ui/widgets/race_scene_controller.dart';

final class FakeRaceSceneController implements RaceSceneController {
  int startCalls = 0;
  int stopCalls = 0;

  @override
  Future<void> startLapAnimation() async => startCalls++;

  @override
  Future<void> stopLapAnimation() async => stopCalls++;
}
