import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../models/apply_history_item.dart';

/// Persists per-user Apply History locally on the device so applied jobs and
/// their exact timestamps survive app restarts.
class ApplyHistoryStorage {
  final FlutterSecureStorage _storage;

  ApplyHistoryStorage({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  String _keyForUser(int userId) => 'apply_history_user_$userId';

  Future<List<ApplyHistoryItem>> load(int userId) async {
    try {
      final raw = await _storage.read(key: _keyForUser(userId));
      if (raw == null || raw.isEmpty) return [];
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(ApplyHistoryItem.fromJson)
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> save(int userId, List<ApplyHistoryItem> items) async {
    try {
      final capped = items.take(100).map((e) => e.toJson()).toList();
      await _storage.write(
        key: _keyForUser(userId),
        value: jsonEncode(capped),
      );
    } catch (_) {
      // Ignore storage write errors in isolated test environments.
    }
  }
}
