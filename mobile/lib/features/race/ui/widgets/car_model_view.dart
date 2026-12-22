import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:model_viewer_plus/model_viewer_plus.dart';

const carModelAsset = 'assets/models/car.glb';
const carFallbackImageAsset = 'assets/images/car_fallback.png';
const carLoadTimeout = Duration(seconds: 20);
const _viewHeight = 240.0;
const _channelName = 'CarViewer';
const _loadedMessage = 'loaded';
const _reportEventsScript = '''
const viewer = document.querySelector('model-viewer');
viewer.addEventListener('load', () => $_channelName.postMessage('$_loadedMessage'));
viewer.addEventListener('error', () => $_channelName.postMessage('error'));
''';

typedef CarViewerBuilder = Widget Function({required VoidCallback onLoaded, required VoidCallback onError});

Widget buildModelViewer({required VoidCallback onLoaded, required VoidCallback onError}) {
  return ModelViewer(
    src: carModelAsset,
    alt: 'Monoplaza en 3D',
    autoRotate: true,
    autoRotateDelay: 0,
    disableZoom: true,
    relatedJs: _reportEventsScript,
    debugLogging: false,
    javascriptChannels: {
      JavascriptChannel(
        _channelName,
        onMessageReceived: (message) => message.message == _loadedMessage ? onLoaded() : onError(),
      ),
    },
  );
}

enum _CarModelStatus { checking, loading, ready, unavailable }

class CarModelView extends StatefulWidget {
  const CarModelView({super.key, this.viewerBuilder = buildModelViewer});

  final CarViewerBuilder viewerBuilder;

  @override
  State<CarModelView> createState() => _CarModelViewState();
}

class _CarModelViewState extends State<CarModelView> {
  _CarModelStatus _status = _CarModelStatus.checking;
  Timer? _timeout;
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_started) {
      _started = true;
      unawaited(_checkModel(DefaultAssetBundle.of(context)));
    }
  }

  Future<void> _checkModel(AssetBundle bundle) async {
    try {
      await bundle.load(carModelAsset);
    } on Object catch (error) {
      debugPrint('Falta el modelo 3D: $error');
      _changeStatus(_CarModelStatus.unavailable);
      return;
    }
    if (!mounted) {
      return;
    }
    _timeout = Timer(carLoadTimeout, _showImageOnly);
    _changeStatus(_CarModelStatus.loading);
  }

  void _showViewer() {
    if (_status == _CarModelStatus.loading) {
      _timeout?.cancel();
      _changeStatus(_CarModelStatus.ready);
    }
  }

  void _showImageOnly() {
    _timeout?.cancel();
    _changeStatus(_CarModelStatus.unavailable);
  }

  void _changeStatus(_CarModelStatus status) {
    if (mounted) {
      setState(() => _status = status);
    }
  }

  @override
  void dispose() {
    _timeout?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hasViewer = _status == _CarModelStatus.loading || _status == _CarModelStatus.ready;
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: Container(
        height: _viewHeight,
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (hasViewer) widget.viewerBuilder(onLoaded: _showViewer, onError: _showImageOnly),
            if (_status != _CarModelStatus.ready)
              IgnorePointer(
                child: Image.asset(
                  carFallbackImageAsset,
                  key: const Key('car-fallback-image'),
                  fit: BoxFit.contain,
                  semanticLabel: 'Monoplaza',
                ),
              ),
          ],
        ),
      ),
    );
  }
}
