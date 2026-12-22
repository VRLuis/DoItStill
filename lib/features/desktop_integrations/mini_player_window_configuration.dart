import 'dart:convert';

import '../sessions/session_coordinator.dart';
import '../sessions/session_repository.dart';
import '../preferences/mini_player_preferences.dart';

class MiniPlayerWindowConfiguration {
  const MiniPlayerWindowConfiguration({
    required this.session,
    required this.preferences,
    required this.isDarkTheme,
  });

  static const windowKind = 'mini_player';

  final SessionStateSnapshot? session;
  final MiniPlayerPreferences preferences;
  final bool isDarkTheme;

  String toArguments() => jsonEncode({
    'kind': windowKind,
    'session': _sessionToJson(session),
    'preferences': preferences.toJson(),
    'isDarkTheme': isDarkTheme,
  });

  static MiniPlayerWindowConfiguration? tryParse(String arguments) {
    try {
      final json = jsonDecode(arguments);
      if (json is! Map<Object?, Object?> || json['kind'] != windowKind) {
        return null;
      }
      final session = json['session'];
      final preferences = json['preferences'];
      return MiniPlayerWindowConfiguration(
        session: session is Map<Object?, Object?>
            ? _sessionFromJson(session)
            : null,
        preferences: preferences is Map<Object?, Object?>
            ? MiniPlayerPreferences.fromJson(preferences)
            : MiniPlayerPreferences.defaults,
        isDarkTheme: json['isDarkTheme'] as bool? ?? false,
      );
    } on Object {
      return null;
    }
  }

  static Map<String, Object?>? _sessionToJson(SessionStateSnapshot? snapshot) {
    if (snapshot == null) {
      return null;
    }
    final activeSession = snapshot.activeSession;
    return {
      'sampledAt': snapshot.sampledAt.toIso8601String(),
      'recommendedNextMode': snapshot.recommendedNextMode?.databaseValue,
      'activeSession': activeSession == null
          ? null
          : {
              'id': activeSession.id,
              'taskId': activeSession.taskId,
              'taskTitle': activeSession.taskTitle,
              'mode': activeSession.mode.databaseValue,
              'status': activeSession.status.name,
              'startedAt': activeSession.startedAt.toIso8601String(),
              'activeSince': activeSession.activeSince?.toIso8601String(),
              'endedAt': activeSession.endedAt?.toIso8601String(),
              'targetSeconds': activeSession.targetSeconds,
              'elapsedSeconds': activeSession.elapsedSeconds,
            },
    };
  }

  static SessionStateSnapshot _sessionFromJson(Map<Object?, Object?> json) {
    final activeSession = json['activeSession'];
    final recommendedNextMode = json['recommendedNextMode'];
    return SessionStateSnapshot(
      activeSession: activeSession is Map<Object?, Object?>
          ? _activeSessionFromJson(activeSession)
          : null,
      sampledAt: DateTime.parse(json['sampledAt']! as String).toUtc(),
      recommendedNextMode: recommendedNextMode is String
          ? SessionMode.fromDatabaseValue(recommendedNextMode)
          : null,
    );
  }

  static SessionRecord _activeSessionFromJson(Map<Object?, Object?> json) =>
      SessionRecord(
        id: json['id']! as int,
        taskId: json['taskId'] as String?,
        taskTitle: json['taskTitle']! as String,
        mode: SessionMode.fromDatabaseValue(json['mode']! as String),
        status: SessionStatus.values.byName(json['status']! as String),
        startedAt: DateTime.parse(json['startedAt']! as String).toUtc(),
        activeSince: (json['activeSince'] as String?) == null
            ? null
            : DateTime.parse(json['activeSince']! as String).toUtc(),
        endedAt: (json['endedAt'] as String?) == null
            ? null
            : DateTime.parse(json['endedAt']! as String).toUtc(),
        targetSeconds: json['targetSeconds'] as int?,
        elapsedSeconds: json['elapsedSeconds']! as int,
      );
}
