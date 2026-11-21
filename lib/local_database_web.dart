import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

class LocalDatabase {
  LocalDatabase._();
  static final LocalDatabase instance = LocalDatabase._();

  static const String _storageKey = 'dukaandesk_app_state';

  Future<void> get database async {
    await SharedPreferences.getInstance();
  }

  Future<void> save(Map<String, dynamic> data) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_storageKey, jsonEncode(data));
  }

  Future<Map<String, dynamic>?> load() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_storageKey);
    if (saved == null) return null;
    final decoded = jsonDecode(saved);
    return Map<String, dynamic>.from(decoded as Map);
  }

  Future<void> saveForShop(String shopId, Map<String, dynamic> data) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('dukaandesk_app_state_$shopId', jsonEncode(data));
  }

  Future<Map<String, dynamic>?> loadForShop(String shopId) async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString('dukaandesk_app_state_$shopId');
    if (saved == null) return null;
    final decoded = jsonDecode(saved);
    return Map<String, dynamic>.from(decoded as Map);
  }
}
