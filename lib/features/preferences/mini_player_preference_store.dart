import 'mini_player_preferences.dart';

abstract interface class MiniPlayerPreferenceStore {
  Future<MiniPlayerPreferences> load();

  Future<void> save(MiniPlayerPreferences preferences);
}
