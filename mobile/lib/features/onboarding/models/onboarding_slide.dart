/// Immutable slide content model driving the dynamic onboarding carousel.
class OnboardingSlide {
  final String tag;
  final String titlePrefix;
  final String titleAccent;
  final String description;
  final String assetPath;

  const OnboardingSlide({
    required this.tag,
    required this.titlePrefix,
    required this.titleAccent,
    required this.description,
    required this.assetPath,
  });

  /// Default JobMatch Cambodia 3-step onboarding sequence.
  static const List<OnboardingSlide> slides = [
    OnboardingSlide(
      tag: 'UNIFIED JOB FEED',
      titlePrefix: 'Browse All ',
      titleAccent: 'Cambodia Jobs',
      description:
          'Explore curated vacancies across Cambodia with JobMatch in one clean, unified feed.',
      assetPath: 'assets/images/onboarding_jobs.png',
    ),
    OnboardingSlide(
      tag: 'AI SKILL MATCHING',
      titlePrefix: 'Match Your Skills with ',
      titleAccent: 'AI',
      description:
          'View your instant Match Score, skill coverage, and missing skills before you apply.',
      assetPath: 'assets/images/onboarding_matching.png',
    ),
    OnboardingSlide(
      tag: 'SMART TRACKING',
      titlePrefix: 'Save & Apply ',
      titleAccent: 'on Time',
      description:
          'Bookmark top roles, compare USD salaries, and apply directly before deadlines close.',
      assetPath: 'assets/images/onboarding_apply.png',
    ),
  ];
}
