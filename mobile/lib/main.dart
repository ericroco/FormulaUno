import 'package:material_ui/material_ui.dart';

import 'app/app_dependencies.dart';
import 'app/formula_uno_app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final dependencies = await AppDependencies.create();
  runApp(FormulaUnoApp(dependencies: dependencies));
}
