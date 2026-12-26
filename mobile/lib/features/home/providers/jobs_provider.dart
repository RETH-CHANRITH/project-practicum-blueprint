import 'package:flutter/foundation.dart';
import '../../../core/network/api_exceptions.dart';
import '../../../data/models/job_model.dart';
import '../../../data/repositories/jobs_repository.dart';
import '../../../data/utils/job_feed_rotator.dart';

/// State management for the job feed, search queries, pagination, and multi-source filtering.
class JobsProvider extends ChangeNotifier {
  final JobsRepository _jobsRepository;

  List<JobModel> _jobs = [];
  int _totalJobs = 0;
  bool _isLoading = false;
  bool _isLoadingMore = false;
  String? _errorMessage;

  // Filter state
  String? _keyword;
  String? _location;
  String? _category;
  String? _level;
  String? _type;
  String? _workArrangement;
  String? _selectedSource; // 'All' or specific source code

  // Pagination
  int _currentPage = 1;
  int _refreshCount = 0;
  static const int _pageSize = 20;

  JobsProvider({JobsRepository? jobsRepository})
      : _jobsRepository = jobsRepository ?? JobsRepository();

  // Getters
  List<JobModel> get jobs => _filteredBySourceJobs;
  int get totalJobs => _totalJobs;
  bool get isLoading => _isLoading;
  bool get isLoadingMore => _isLoadingMore;
  String? get errorMessage => _errorMessage;
  bool get hasMore => _jobs.length < _totalJobs;

  String? get keyword => _keyword;
  String? get location => _location;
  String? get category => _category;
  String? get level => _level;
  String? get type => _type;
  String? get workArrangement => _workArrangement;
  String? get selectedSource => _selectedSource;

  bool get hasActiveFilters =>
      (_keyword != null && _keyword!.isNotEmpty) ||
      (_location != null && _location != 'All') ||
      (_category != null && _category != 'All') ||
      (_level != null && _level != 'All') ||
      (_type != null && _type != 'All') ||
      (_workArrangement != null && _workArrangement != 'All') ||
      (_selectedSource != null && _selectedSource != 'All');

  /// Client-side filtering by source platform when selected from chips.
  List<JobModel> get _filteredBySourceJobs {
    if (_selectedSource == null || _selectedSource == 'All' || _selectedSource!.isEmpty) {
      return _jobs;
    }
    final target = _selectedSource!.toLowerCase();
    return _jobs.where((job) {
      final s = job.source.toLowerCase();
      if (target == 'telegram') {
        return s.contains('telegram') ||
            s.startsWith('@') ||
            job.sourceUrl.toLowerCase().contains('t.me/');
      }
      return s.contains(target) || target.contains(s);
    }).toList();
  }

  /// Initial or pull-to-refresh fetch.
  /// When [refresh] is true and jobs already exist, pins any brand-new jobs to
  /// the very top and rotates in fresh vacancies so pull-to-refresh never feels frozen.
  Future<void> fetchJobs({bool refresh = false}) async {
    final isPullRefresh = refresh && _jobs.isNotEmpty;
    final previousJobs = List<JobModel>.from(_jobs);

    if (refresh) {
      _currentPage = 1;
    }
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final result = await _jobsRepository.getJobs(
        keyword: _keyword,
        source: _selectedSource,
        location: _location,
        category: _category,
        level: _level,
        type: _type,
        workArrangement: _workArrangement,
        page: 1,
        pageSize: _pageSize,
      );

      _totalJobs = result.total;

      if (isPullRefresh && result.jobs.isNotEmpty) {
        _refreshCount++;
        final rotatedPage = JobFeedRotator.nextRotatedPage(
          refreshCount: _refreshCount,
          totalJobs: result.total,
          pageSize: _pageSize,
        );
        List<JobModel> rotatedJobs = const [];
        if (rotatedPage > 1) {
          try {
            final extra = await _jobsRepository.getJobs(
              keyword: _keyword,
              source: _selectedSource,
              location: _location,
              category: _category,
              level: _level,
              type: _type,
              workArrangement: _workArrangement,
              page: rotatedPage,
              pageSize: _pageSize,
            );
            rotatedJobs = extra.jobs;
          } catch (_) {}
        }
        _jobs = JobFeedRotator.buildRefreshedFeed(
          previousJobs: previousJobs,
          latestPageJobs: result.jobs,
          rotatedPageJobs: rotatedJobs,
        );
      } else {
        _jobs = result.jobs;
      }
    } on ApiException catch (e) {
      _errorMessage = e.message;
    } catch (e) {
      _errorMessage = 'Failed to load jobs. Please check your internet connection.';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Silent background refresh triggered by real-time SSE `jobs_updated`
  /// events: prepends brand-new jobs without flashing a loading spinner or
  /// disrupting the user's current scroll position.
  Future<void> refreshSilently() async {
    if (_isLoading || _isLoadingMore) return;
    try {
      final result = await _jobsRepository.getJobs(
        keyword: _keyword,
        source: _selectedSource,
        location: _location,
        category: _category,
        level: _level,
        type: _type,
        workArrangement: _workArrangement,
        page: 1,
        pageSize: _pageSize,
      );
      if (result.jobs.isEmpty) return;

      if (_currentPage <= 1) {
        // On page 1: cleanly sync new, edited, and removed jobs without spinner.
        _totalJobs = result.total;
        _jobs = result.jobs;
        notifyListeners();
        return;
      }

      // User has paginated deeper: prepend brand-new jobs & update existing ones in place.
      final latestById = {for (final j in result.jobs) j.id: j};
      final existingIds = _jobs.map((j) => j.id).toSet();
      final newlyArrived =
          result.jobs.where((j) => !existingIds.contains(j.id)).toList();
      final updatedExisting =
          _jobs.map((j) => latestById[j.id] ?? j).toList();

      _totalJobs = result.total;
      _jobs = [...newlyArrived, ...updatedExisting];
      notifyListeners();
    } catch (_) {
      // Silent no-op on transient background error.
    }
  }

  /// Incremental infinite scroll pagination.
  Future<void> loadMoreJobs() async {
    if (_isLoadingMore || !hasMore || _isLoading) return;

    _isLoadingMore = true;
    notifyListeners();

    try {
      final nextPage = _currentPage + 1;
      final result = await _jobsRepository.getJobs(
        keyword: _keyword,
        source: _selectedSource,
        location: _location,
        category: _category,
        level: _level,
        type: _type,
        workArrangement: _workArrangement,
        page: nextPage,
        pageSize: _pageSize,
      );

      final existingIds = _jobs.map((j) => j.id).toSet();
      _jobs.addAll(result.jobs.where((j) => existingIds.add(j.id)));
      _totalJobs = result.total;
      _currentPage = nextPage;
    } catch (e) {
      if (kDebugMode) print('Failed to load more jobs: $e');
    } finally {
      _isLoadingMore = false;
      notifyListeners();
    }
  }

  /// Real-time search keyword update.
  void setKeyword(String? query) {
    _keyword = query;
    _currentPage = 1;
    fetchJobs();
  }

  /// Changes active multi-source filter chip and reloads from backend API.
  void setSourceFilter(String? source) {
    final normalized = (source == null || source.isEmpty) ? 'All' : source;
    if (_selectedSource == normalized && _jobs.isNotEmpty) return;
    _selectedSource = normalized;
    _currentPage = 1;
    fetchJobs();
  }

  /// Applies advanced filters from bottom sheet modal.
  void applyFilters({
    String? location,
    String? category,
    String? level,
    String? type,
    String? workArrangement,
  }) {
    _location = location;
    _category = category;
    _level = level;
    _type = type;
    _workArrangement = workArrangement;
    _currentPage = 1;
    fetchJobs();
  }

  /// Resets all search and filtering criteria to defaults.
  void clearFilters() {
    _keyword = null;
    _location = null;
    _category = null;
    _level = null;
    _type = null;
    _workArrangement = null;
    _selectedSource = 'All';
    _currentPage = 1;
    fetchJobs();
  }

  /// Fetches single job detail for the detail screen.
  Future<JobModel?> getJobDetail(int id) async {
    try {
      return await _jobsRepository.getJobDetail(id);
    } catch (e) {
      if (kDebugMode) print('Error fetching job detail: $e');
      return null;
    }
  }
}
