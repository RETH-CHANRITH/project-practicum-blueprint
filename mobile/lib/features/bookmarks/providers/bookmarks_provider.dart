import 'package:flutter/foundation.dart';
import '../../../core/network/api_exceptions.dart';
import '../../../data/models/job_model.dart';
import '../../../data/repositories/bookmarks_repository.dart';

/// State management for candidate's saved / bookmarked vacancies.
class BookmarksProvider extends ChangeNotifier {
  final BookmarksRepository _bookmarksRepository;

  List<JobModel> _bookmarks = [];
  final Set<int> _bookmarkedIds = {};
  bool _isLoading = false;
  String? _errorMessage;

  BookmarksProvider({BookmarksRepository? bookmarksRepository})
      : _bookmarksRepository = bookmarksRepository ?? BookmarksRepository();

  // Getters
  List<JobModel> get bookmarks => _bookmarks;
  bool get isLoading => _isLoading;
  String? get errorMessage => _errorMessage;

  /// Checks in O(1) time if a given job ID is saved.
  bool isBookmarked(int jobId) => _bookmarkedIds.contains(jobId);

  /// Synchronizes bookmarked vacancies from backend.
  Future<void> fetchBookmarks() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      _bookmarks = await _bookmarksRepository.getBookmarks();
      _bookmarkedIds.clear();
      for (final job in _bookmarks) {
        _bookmarkedIds.add(job.id);
      }
    } on UnauthorizedException {
      _bookmarks.clear();
      _bookmarkedIds.clear();
    } on ApiException catch (e) {
      _errorMessage = e.message;
    } catch (e) {
      _errorMessage = 'Failed to load saved jobs.';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Toggles saved state for a given vacancy.
  Future<bool> toggleBookmark(JobModel job) async {
    final isSaved = _bookmarkedIds.contains(job.id);

    // Optimistic UI update
    if (isSaved) {
      _bookmarkedIds.remove(job.id);
      _bookmarks.removeWhere((item) => item.id == job.id);
    } else {
      _bookmarkedIds.add(job.id);
      _bookmarks.insert(0, job);
    }
    notifyListeners();

    try {
      if (isSaved) {
        await _bookmarksRepository.removeJob(job.id);
      } else {
        await _bookmarksRepository.saveJob(job.id);
      }
      return true;
    } catch (e) {
      // Rollback on failure
      if (isSaved) {
        _bookmarkedIds.add(job.id);
        _bookmarks.insert(0, job);
      } else {
        _bookmarkedIds.remove(job.id);
        _bookmarks.removeWhere((item) => item.id == job.id);
      }
      notifyListeners();
      return false;
    }
  }

  /// Clears in-memory bookmark state upon sign-out.
  void clear() {
    _bookmarks.clear();
    _bookmarkedIds.clear();
    _errorMessage = null;
    notifyListeners();
  }
}
