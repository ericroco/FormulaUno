import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:formula_uno/features/race/ui/widgets/car_model_view.dart';
import 'package:material_ui/material_ui.dart';

final class _BundleWithoutModel extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) {
    return key == carModelAsset ? throw FlutterError('no existe $key') : rootBundle.load(key);
  }
}

void main() {
  final fallbackImage = find.byKey(const Key('car-fallback-image'));
  const viewerKey = Key('fake-viewer');
  late VoidCallback notifyLoaded;
  late VoidCallback notifyError;

  Widget fakeViewer({required VoidCallback onLoaded, required VoidCallback onError}) {
    notifyLoaded = onLoaded;
    notifyError = onError;
    return const SizedBox(key: viewerKey);
  }

  Future<void> pumpView(WidgetTester tester, {AssetBundle? bundle}) async {
    await tester.pumpWidget(MaterialApp(
      home: DefaultAssetBundle(
        bundle: bundle ?? rootBundle,
        child: CarModelView(viewerBuilder: fakeViewer),
      ),
    ));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();
  }

  testWidgets('replaces the image with the 3D model once it loads', (tester) async {
    await pumpView(tester);
    expect(fallbackImage, findsOneWidget);
    expect(find.byKey(viewerKey), findsOneWidget);
    notifyLoaded();
    await tester.pump();
    expect(fallbackImage, findsNothing);
  });

  testWidgets('shows the fixed image when the model file is missing', (tester) async {
    await pumpView(tester, bundle: _BundleWithoutModel());
    expect(fallbackImage, findsOneWidget);
    expect(find.byKey(viewerKey), findsNothing);
  });

  testWidgets('shows the fixed image when the viewer fails', (tester) async {
    await pumpView(tester);
    notifyError();
    await tester.pump();
    expect(fallbackImage, findsOneWidget);
    expect(find.byKey(viewerKey), findsNothing);
  });

  testWidgets('shows the fixed image when the model never finishes loading', (tester) async {
    await pumpView(tester);
    await tester.pump(carLoadTimeout);
    expect(fallbackImage, findsOneWidget);
    expect(find.byKey(viewerKey), findsNothing);
  });
}
