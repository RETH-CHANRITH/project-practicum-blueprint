import 'package:flutter/foundation.dart';
import '../../../data/models/apply_history_item.dart';
import '../../../data/models/job_model.dart';
import '../../../data/services/apply_history_storage.dart';

/// State management for the candidate's Apply History (persisted per user ID).
class ApplyHistoryProvider extends ChangeNotifier {
  final ApplyHistoryStorage _storage;

  List<ApplyHistoryItem> _items = [];
  int? _loadedUserId;
  bool _isLoading = false;

  ApplyHistoryProvider({ApplyHistoryStorage? storage})
      : _storage = storage ?? ApplyHistoryStorage();

  List<ApplyHistoryItem> get items => List.unmodifiable(_items);
  bool get isLoading => _isLoading;

  bool hasApplied(int jobId) => _items.any((e) => e.job.id == jobId);

  /// Loads persisted apply history for [userId]. Safe to call repeatedly.
  Future<void> loadForUser(int userId) async {
    if (_loadedUserId == userId && !_isLoading) return;
    _loadedUserId = userId;
    _isLoading = true;
    notifyListeners();

    try {
      _items = await _storage.load(userId);
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Records a new application click with the exact current date, year & time.
  Future<void> recordApplication(JobModel job, {int? userId}) async {
    final targetUserId = userId ?? _loadedUserId;
    final entry = ApplyHistoryItem(
      job: job,
      appliedAt: DateTime.now(),
    );

    _items = [
      entry,
      ..._items.where((existing) => existing.job.id != job.id),
    ];
    notifyListeners();

    if (targetUserId != null) {
      _loadedUserId = targetUserId;
      await _storage.save(targetUserId, _items);
    }
  }

  /// Removes a single entry from the user's apply history.
  Future<void> removeEntry(int jobId) async {
    _items = _items.where((e) => e.job.id != jobId).toList();
    notifyListeners();
    if (_loadedUserId != null) {
      await _storage.save(_loadedUserId!, _items);
    }
  }

  /// Clears in-memory state when signing out (stored per-user data remains safe).
  void clearMemory() {
    _items = [];
    _loadedUserId = null;
    notifyListeners();
  }
}
