import 'package:material_ui/material_ui.dart';

import 'app_dependencies.dart';
import 'home_shell.dart';

const _racingRed = Color(0xFFD32F2F);

class FormulaUnoApp extends StatelessWidget {
  const FormulaUnoApp({super.key, required this.dependencies});

  final AppDependencies dependencies;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Formula Uno',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: _racingRed)),
      darkTheme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: _racingRed, brightness: Brightness.dark),
      ),
      home: HomeShell(dependencies: dependencies),
    );
  }
}
