import 'package:flutter/foundation.dart';
import '../../../core/network/api_exceptions.dart';
import '../../../data/models/match_recommendation.dart';
import '../../../data/repositories/matching_repository.dart';

/// State management for AI recommendations, match scoring, and skill gap analysis.
class MatchingProvider extends ChangeNotifier {
  final MatchingRepository _matchingRepository;

  List<MatchRecommendation> _recommendations = [];
  bool _isLoading = false;
  String? _errorMessage;

  // AI Weight Configuration (Teacher/Advisor Rubric: w_skill=0.7, w_semantic=0.3)
  double _wSkill = 0.7;
  double _wSemantic = 0.3;

  MatchingProvider({MatchingRepository? matchingRepository})
      : _matchingRepository = matchingRepository ?? MatchingRepository();

  // Getters
  List<MatchRecommendation> get recommendations => _recommendations;
  bool get isLoading => _isLoading;
  bool get isInitialLoading => _isLoading && _recommendations.isEmpty;
  bool get isRefreshing => _isLoading && _recommendations.isNotEmpty;
  String? get errorMessage => _errorMessage;
  double get wSkill => _wSkill;
  double get wSemantic => _wSemantic;

  /// Fetches personalized AI recommendation rankings from FastAPI backend.
  /// Keeps already-loaded cards visible during background refresh so the UI
  /// never flashes blank.
  Future<void> fetchRecommendations({
    double? wSkill,
    double? wSemantic,
    bool force = false,
  }) async {
    if (_isLoading && !force) return;
    if (wSkill != null) _wSkill = wSkill;
    if (wSemantic != null) _wSemantic = wSemantic;

    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final fetched = await _matchingRepository.getRecommendations(
        wSkill: _wSkill,
        wSemantic: _wSemantic,
        limit: 60,
      );
      _recommendations = fetched;
    } on UnauthorizedException {
      _errorMessage = 'Please sign in to view your personalized AI recommendations.';
    } on ApiException catch (e) {
      if (_recommendations.isEmpty) {
        _errorMessage = e.message;
      }
    } catch (e) {
      if (_recommendations.isEmpty) {
        _errorMessage = 'Failed to generate recommendations. Please try again.';
      }
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Updates weight balances and re-queries recommendations.
  Future<void> updateWeights(double wSkill, double wSemantic) async {
    _wSkill = wSkill;
    _wSemantic = wSemantic;
    await fetchRecommendations(force: true);
  }

  /// Clears cached recommendations upon sign-out so the next account starts fresh.
  void clear() {
    _recommendations = [];
    _errorMessage = null;
    _isLoading = false;
    notifyListeners();
  }
}
