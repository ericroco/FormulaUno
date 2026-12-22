import 'dart:async';

import 'package:flutter_3d_controller/flutter_3d_controller.dart';
import 'package:material_ui/material_ui.dart';

import 'race_scene_controller.dart';

const _sceneHeight = 240.0;

class RaceSceneView extends StatefulWidget {
  const RaceSceneView({super.key, required this.sceneController});

  final ModelViewerRaceSceneController sceneController;

  @override
  State<RaceSceneView> createState() => _RaceSceneViewState();
}

class _RaceSceneViewState extends State<RaceSceneView> {
  String? _loadError;

  void _showLoadError(String error) {
    debugPrint('Falló la escena 3D: $error');
    if (mounted) {
      setState(() => _loadError = error);
    }
  }

  void _reload() {
    widget.sceneController.prepareReload();
    setState(() => _loadError = null);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: Container(
        height: _sceneHeight,
        color: colors.surfaceContainerHighest,
        child: _loadError == null
            ? Flutter3DViewer(
                src: raceSceneAsset,
                controller: widget.sceneController.viewerController,
                progressBarColor: colors.primary,
                onLoad: (_) => unawaited(widget.sceneController.onSceneLoaded()),
                onError: (error) => _showLoadError(error),
              )
            : SceneUnavailable(onRetry: _reload),
      ),
    );
  }
}

class SceneUnavailable extends StatelessWidget {
  const SceneUnavailable({super.key, required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.view_in_ar_outlined, size: 40),
            const SizedBox(height: 8),
            const Text('No se pudo cargar la escena 3D', textAlign: TextAlign.center),
            TextButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Reintentar'),
            ),
          ],
        ),
      ),
    );
  }
}
