import 'app_database.dart';

Future<void> main() async {
  try {
    final db = await AppDatabase.instance.database;

    // Database successfully opened.
    final result = await db.rawQuery('SELECT 1');

    assert(result.isNotEmpty);

    await AppDatabase.instance.close();
  } catch (error) {
    rethrow;
  }
}