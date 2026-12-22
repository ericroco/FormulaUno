import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:formula_uno/features/race/data/lap_local_store.dart';
import 'package:formula_uno/features/race/domain/lap_simulator.dart';
import 'package:formula_uno/features/race/ui/race_controller.dart';
import 'package:formula_uno/features/race/ui/race_screen.dart';
import 'package:formula_uno/features/settings/data/settings_store.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_race_scene_controller.dart';
import '../../support/test_database.dart';

Future<void> tapMainButton(WidgetTester tester) async {
  final button = find.byKey(const Key('main-race-button'));
  await tester.ensureVisible(button);
  await tester.tap(button);
}

FilledButton mainButton(WidgetTester tester) {
  return tester.widget<FilledButton>(find.byKey(const Key('main-race-button')));
}

void main() {
  testWidgets('runs a full lap and stores it as pending', (tester) async {
    final database = await openTestDatabase();
    final laps = LapLocalStore(database);
    final scene = FakeRaceSceneController();
    final controller = RaceController(
      lapStore: laps,
      settings: SettingsStore(database),
      simulator: LapSimulator(random: Random(3)),
      scene: scene,
    );
    await tester.pumpWidget(MaterialApp(
      home: RaceScreen(controller: controller, scene: const SizedBox(height: 240)),
    ));
    expect(find.text('Iniciar'), findsOneWidget);
    expect(find.text('0:00.000'), findsOneWidget);

    await tapMainButton(tester);
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Registrar vuelta'), findsOneWidget);
    expect(mainButton(tester).onPressed, isNull);
    expect(find.text('0:00.000'), findsNothing);

    await tester.pump(const Duration(seconds: 3));
    expect(mainButton(tester).onPressed, isNotNull);
    expect(scene.stopCalls, 1);

    await tapMainButton(tester);
    await tester.pumpAndSettle();
    expect(find.textContaining('guardada (pendiente de sincronizar)'), findsOneWidget);
    expect(find.text('PENDIENTE'), findsOneWidget);
    expect(await laps.pendingCount(), 1);
    controller.dispose();
  });
}
