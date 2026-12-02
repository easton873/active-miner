import 'package:shared_preferences/shared_preferences.dart';

import '../game/save_data.dart';

/// Stores the save as one JSON string (localStorage on web, NSUserDefaults on iOS).
class SaveStore {
  SaveStore._(this._prefs);

  static const _key = 'active_miner_save_v1';
  final SharedPreferences _prefs;

  static Future<SaveStore> open() async =>
      SaveStore._(await SharedPreferences.getInstance());

  SaveData? load() => SaveData.decode(_prefs.getString(_key));

  Future<void> save(SaveData data) => _prefs.setString(_key, data.encode());

  Future<void> clear() => _prefs.remove(_key);
}
