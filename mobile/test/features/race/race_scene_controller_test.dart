import 'package:flutter_3d_controller/flutter_3d_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:formula_uno/features/race/ui/widgets/race_scene_controller.dart';
import 'package:formula_uno/features/race/ui/widgets/race_scene_view.dart';
import 'package:material_ui/material_ui.dart';

final class _RecordingViewerController extends Flutter3DController {
  final played = <String?>[];
  int pauseCalls = 0;
  bool failOnPlay = false;

  @override
  Future<List<String>> getAvailableAnimations() async => [lapAnimationName];

  @override
  void playAnimation({String? animationName, int loopCount = 0}) {
    if (failOnPlay) {
      throw Exception('visor caído');
    }
    played.add(animationName);
  }

  @override
  void pauseAnimation() => pauseCalls++;
}

void main() {
  late _RecordingViewerController viewer;
  late ModelViewerRaceSceneController scene;

  setUp(() {
    viewer = _RecordingViewerController();
    scene = ModelViewerRaceSceneController(viewer);
  });

  test('a lap started before the model loads is animated once it loads', () async {
    await scene.startLapAnimation();
    expect(viewer.played, isEmpty);

    viewer.onModelLoaded.value = true;
    await scene.onSceneLoaded();

    expect(viewer.played, [lapAnimationName]);
  });

  test('nothing is played when the model loads after the lap ended', () async {
    await scene.startLapAnimation();
    await scene.stopLapAnimation();
    viewer.onModelLoaded.value = true;
    await scene.onSceneLoaded();

    expect(viewer.played, isEmpty);
    expect(viewer.pauseCalls, 0);
  });

  test('a viewer failure never reaches the race', () async {
    viewer.onModelLoaded.value = true;
    viewer.failOnPlay = true;

    await expectLater(scene.startLapAnimation(), completes);
  });

  test('prepareReload replaces the disposed notifier', () {
    viewer.onModelLoaded.dispose();
    scene.prepareReload();

    viewer.onModelLoaded.addListener(() {});
    expect(viewer.onModelLoaded.value, isFalse);
  });

  testWidgets('the unavailable scene offers a retry', (tester) async {
    var retries = 0;
    await tester.pumpWidget(MaterialApp(home: SceneUnavailable(onRetry: () => retries++)));
    await tester.tap(find.text('Reintentar'));
    expect(retries, 1);
  });
}
