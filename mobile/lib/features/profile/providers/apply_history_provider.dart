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

  final Future<JobModel?> Function(int jobId)? _jobResolver;
  bool _isEnriching = false;

  ApplyHistoryProvider({ApplyHistoryStorage? storage, this._jobResolver})
    : _storage = storage ?? ApplyHistoryStorage();

  List<ApplyHistoryItem> get items => List.unmodifiable(_items);
  bool get isLoading => _isLoading;

  bool hasApplied(int jobId) => _items.any((e) => e.job.id == jobId);

  /// Loads persisted apply history for [userId]. Safe against account switches
  /// and concurrent calls so items never leak across accounts.
  Future<void> loadForUser(int userId) async {
    if (_loadedUserId == userId && !_isLoading) return;
    final switchedAccount = _loadedUserId != userId;
    _loadedUserId = userId;
    if (switchedAccount) {
      _items = [];
    }
    _isLoading = true;
    notifyListeners();

    try {
      final loaded = await _storage.load(userId);
      if (_loadedUserId != userId) return;
      _items = loaded;
    } finally {
      if (_loadedUserId == userId) {
        _isLoading = false;
        notifyListeners();
      }
    }
    if (_loadedUserId == userId) {
      _enrichMissingLogos(userId);
    }
  }

  /// Silently fetches the real company logo for entries saved before logos
  /// were persisted, then stores them back for the same [userId] only.
  Future<void> _enrichMissingLogos(int userId) async {
    final resolver = _jobResolver;
    if (resolver == null || _isEnriching) return;
    final missing = _items
        .where((e) => (e.job.companyLogoUrl ?? '').trim().isEmpty)
        .take(20)
        .toList();
    if (missing.isEmpty) return;

    _isEnriching = true;
    try {
      var changed = false;
      for (final entry in missing) {
        if (_loadedUserId != userId) return;
        JobModel? fresh;
        try {
          fresh = await resolver(entry.job.id);
        } catch (_) {
          fresh = null;
        }
        final logo = fresh?.companyLogoUrl?.trim();
        if (fresh == null || logo == null || logo.isEmpty) continue;
        if (_loadedUserId != userId) return;
        final merged = JobModel.fromJson({
          ...entry.job.toJson(),
          'company_logo_url': logo,
          'company_id': fresh.companyId ?? entry.job.companyId,
          'company_url': fresh.companyUrl ?? entry.job.companyUrl,
        });
        _items = [
          for (final e in _items)
            if (e.job.id == entry.job.id)
              ApplyHistoryItem(job: merged, appliedAt: e.appliedAt)
            else
              e,
        ];
        changed = true;
      }
      if (changed && _loadedUserId == userId) {
        notifyListeners();
        await _storage.save(userId, _items);
      }
    } finally {
      _isEnriching = false;
    }
  }

  /// Records a new confirmed application with the exact current date, year & time,
  /// strictly scoped to [userId].
  Future<void> recordApplication(JobModel job, {int? userId}) async {
    final targetUserId = userId ?? _loadedUserId;
    if (targetUserId != null && _loadedUserId != targetUserId) {
      await loadForUser(targetUserId);
    }

    final entry = ApplyHistoryItem(job: job, appliedAt: DateTime.now());

    _items = [entry, ..._items.where((existing) => existing.job.id != job.id)];
    notifyListeners();

    if (targetUserId != null) {
      _loadedUserId = targetUserId;
      await _storage.save(targetUserId, _items);
    }
  }

  /// Clears in-memory state when signing out (stored per-user data remains safe).
  void clearMemory() {
    _items = [];
    _loadedUserId = null;
    notifyListeners();
  }
}
