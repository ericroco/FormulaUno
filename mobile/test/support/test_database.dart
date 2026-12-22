import 'package:formula_uno/core/database/local_database.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Future<Database> openTestDatabase({String path = inMemoryDatabasePath}) {
  sqfliteFfiInit();
  return LocalDatabase.open(factory: databaseFactoryFfiNoIsolate, path: path, singleInstance: false);
}
