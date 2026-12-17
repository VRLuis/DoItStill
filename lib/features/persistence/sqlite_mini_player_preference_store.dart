import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../preferences/mini_player_preference_store.dart';
import '../preferences/mini_player_preferences.dart';
import 'local_database.dart';

class SqliteMiniPlayerPreferenceStore implements MiniPlayerPreferenceStore {
  SqliteMiniPlayerPreferenceStore({
    required this._localDatabase,
    required this._database,
  });

  final LocalDatabase _localDatabase;
  final Database _database;

  @override
  Future<MiniPlayerPreferences> load() =>
      _localDatabase.read(_database, (executor) async {
        final rows = await executor.query(
          'app_settings',
          columns: [
            'mini_player_left',
            'mini_player_top',
            'mini_player_width',
            'mini_player_height',
            'mini_player_opacity',
          ],
          where: 'id = 1',
          limit: 1,
        );
        if (rows.isEmpty) {
          throw const FormatException(
            'Application preferences are missing from the database.',
          );
        }
        final row = rows.single;
        return MiniPlayerPreferences(
          left: (row['mini_player_left'] as num?)?.toDouble(),
          top: (row['mini_player_top'] as num?)?.toDouble(),
          width: (row['mini_player_width'] as num).toDouble(),
          height: (row['mini_player_height'] as num).toDouble(),
          opacity: (row['mini_player_opacity'] as num).toDouble(),
        );
      });

  @override
  Future<void> save(MiniPlayerPreferences preferences) =>
      _localDatabase.write(_database, (transaction) async {
        final updated = await transaction.update('app_settings', {
          'mini_player_left': preferences.left,
          'mini_player_top': preferences.top,
          'mini_player_width': preferences.width,
          'mini_player_height': preferences.height,
          'mini_player_opacity': preferences.opacity,
        }, where: 'id = 1');
        if (updated == 0) {
          throw const FormatException(
            'Application preferences are missing from the database.',
          );
        }
      });
}
