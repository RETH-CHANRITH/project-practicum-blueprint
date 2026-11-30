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
  String? get errorMessage => _errorMessage;
  double get wSkill => _wSkill;
  double get wSemantic => _wSemantic;

  /// Fetches personalized AI recommendation rankings from FastAPI backend.
  Future<void> fetchRecommendations({
    double? wSkill,
    double? wSemantic,
  }) async {
    if (wSkill != null) _wSkill = wSkill;
    if (wSemantic != null) _wSemantic = wSemantic;

    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      _recommendations = await _matchingRepository.getRecommendations(
        wSkill: _wSkill,
        wSemantic: _wSemantic,
        limit: 20,
      );
    } on UnauthorizedException {
      _errorMessage = 'Please sign in to view your personalized AI recommendations.';
    } on ApiException catch (e) {
      _errorMessage = e.message;
    } catch (e) {
      _errorMessage = 'Failed to generate recommendations. Please try again.';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Updates weight balances and re-queries recommendations.
  Future<void> updateWeights(double wSkill, double wSemantic) async {
    _wSkill = wSkill;
    _wSemantic = wSemantic;
    await fetchRecommendations();
  }
}
