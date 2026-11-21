
import 'dart:io';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class LocalDatabase {
  LocalDatabase._();

  static final LocalDatabase instance = LocalDatabase._();

  Database? _database;

  Future<Database> get database async {
    if (_database != null) return _database!;

    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    }

    final directory = await getApplicationSupportDirectory();
    final dbPath = p.join(directory.path, 'dukaandesk.db');

    _database = await openDatabase(
      dbPath,
      version: 1,

      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE IF NOT EXISTS app_state (
            id INTEGER PRIMARY KEY,
            data TEXT NOT NULL,
            updated_at TEXT NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE IF NOT EXISTS shop_state (
            shop_id TEXT PRIMARY KEY,
            data TEXT NOT NULL,
            updated_at TEXT NOT NULL
          )
        ''');
      },

      onOpen: (db) async {
        await db.execute('''
          CREATE TABLE IF NOT EXISTS app_state (
            id INTEGER PRIMARY KEY,
            data TEXT NOT NULL,
            updated_at TEXT NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE IF NOT EXISTS shop_state (
            shop_id TEXT PRIMARY KEY,
            data TEXT NOT NULL,
            updated_at TEXT NOT NULL
          )
        ''');
      },
    );

    return _database!;
  }

  Future<void> save(Map<String, dynamic> data) async {
    final db = await database;

    await db.insert(
      'app_state',
      {
        'id': 1,
        'data': jsonEncode(data),
        'updated_at': DateTime.now().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );

    debugPrint('DukaanDesk data saved successfully.');
  }

  Future<Map<String, dynamic>?> load() async {
    final db = await database;

    final result = await db.query(
      'app_state',
      where: 'id = ?',
      whereArgs: [1],
      limit: 1,
    );

    if (result.isEmpty) {
      debugPrint('No saved DukaanDesk data found.');
      return null;
    }

    final decoded = jsonDecode(result.first['data'] as String);

    debugPrint('DukaanDesk data loaded successfully.');

    return Map<String, dynamic>.from(decoded as Map);
  }

  Future<void> saveForShop(String shopId, Map<String, dynamic> data) async {
    final db = await database;
    await db.insert(
      'shop_state',
      {
        'shop_id': shopId,
        'data': jsonEncode(data),
        'updated_at': DateTime.now().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<Map<String, dynamic>?> loadForShop(String shopId) async {
    final db = await database;
    final result = await db.query(
      'shop_state',
      where: 'shop_id = ?',
      whereArgs: [shopId],
      limit: 1,
    );
    if (result.isEmpty) return null;
    final decoded = jsonDecode(result.first['data'] as String);
    return Map<String, dynamic>.from(decoded as Map);
  }
}
