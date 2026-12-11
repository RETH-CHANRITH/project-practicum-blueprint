import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../models/app_notification.dart';

/// Persists per-user notifications and seen high-match job IDs locally so
/// alerts survive restarts and never duplicate the same job recommendation.
class NotificationStorage {
  final FlutterSecureStorage _storage;

  NotificationStorage({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  String _itemsKey(int userId) => 'notifications_items_u_$userId';
  String _seenMatchKey(int userId) => 'notifications_seen_matches_u_$userId';

  Future<List<AppNotification>> loadItems(int userId) async {
    try {
      final raw = await _storage.read(key: _itemsKey(userId));
      if (raw == null || raw.trim().isEmpty) return [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(AppNotification.fromJson)
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveItems(int userId, List<AppNotification> items) async {
    try {
      final capped = items.take(60).map((e) => e.toJson()).toList();
      await _storage.write(
        key: _itemsKey(userId),
        value: jsonEncode(capped),
      );
    } catch (_) {}
  }

  Future<Set<int>> loadSeenMatchJobIds(int userId) async {
    try {
      final raw = await _storage.read(key: _seenMatchKey(userId));
      if (raw == null || raw.trim().isEmpty) return {};
      final decoded = jsonDecode(raw);
      if (decoded is! List) return {};
      return decoded.map((e) => int.tryParse('$e')).whereType<int>().toSet();
    } catch (_) {
      return {};
    }
  }

  Future<void> saveSeenMatchJobIds(int userId, Set<int> ids) async {
    try {
      final capped = ids.toList();
      final trimmed = capped.length > 250
          ? capped.sublist(capped.length - 250)
          : capped;
      await _storage.write(
        key: _seenMatchKey(userId),
        value: jsonEncode(trimmed),
      );
    } catch (_) {}
  }
}
