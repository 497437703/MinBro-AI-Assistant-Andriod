import 'package:shared_preferences/shared_preferences.dart';

abstract class JsonStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
}

class MemoryJsonStore implements JsonStore {
  MemoryJsonStore([Map<String, String>? seed]) : data = Map.of(seed ?? {});

  final Map<String, String> data;

  @override
  Future<String?> read(String key) async => data[key];

  @override
  Future<void> write(String key, String value) async {
    data[key] = value;
  }
}

class PrefsJsonStore implements JsonStore {
  PrefsJsonStore(this._prefs);

  final SharedPreferences _prefs;

  @override
  Future<String?> read(String key) async => _prefs.getString(key);

  @override
  Future<void> write(String key, String value) async {
    await _prefs.setString(key, value);
  }
}
