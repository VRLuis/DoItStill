abstract interface class NotificationPreferenceStore {
  Future<bool> loadNotificationsEnabled();

  Future<void> saveNotificationsEnabled(bool enabled);
}
