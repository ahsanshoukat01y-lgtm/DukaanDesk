class LocalDatabase {
  LocalDatabase._();
  static final LocalDatabase instance = LocalDatabase._();

  Future<void> get database async {}

  Future<void> save(Map<String, dynamic> data) async {}

  Future<Map<String, dynamic>?> load() async => null;

  Future<void> saveForShop(String shopId, Map<String, dynamic> data) async {}
  Future<Map<String, dynamic>?> loadForShop(String shopId) async => null;
}
