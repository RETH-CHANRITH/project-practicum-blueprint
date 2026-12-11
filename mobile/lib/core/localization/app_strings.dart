import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../features/profile/providers/preferences_provider.dart';

/// Clean, idiomatic English (`en`) and Khmer (`km`) localization strings
/// shared dynamically across every screen of JobMatch Cambodia.
class AppStrings {
  final bool isKhmer;

  const AppStrings({required this.isKhmer});

  String t(String en, String km) => isKhmer ? km : en;

  // ── Navigation Bar ──────────────────────────────────────────────────────
  String get navHome => t('Home', 'ទំព័រដើម');
  String get navSearch => t('Search', 'ស្វែងរក');
  String get navMatches => t('Matches', 'សមស្រប');
  String get navSaved => t('Saved', 'បានរក្សា');
  String get navProfile => t('Profile', 'ប្រវត្តិរូប');

  // ── Home Screen ─────────────────────────────────────────────────────────
  String get greetingMorning => t('Good morning', 'អរុណសួស្តី');
  String get greetingAfternoon => t('Good afternoon', 'ទិវាសួស្តី');
  String get greetingEvening => t('Good evening', 'សាយ័ណ្ហសួស្តី');
  String get searchJobsHint =>
      t('Search jobs, companies, skills...', 'ស្វែងរកការងារ ក្រុមហ៊ុន ជំនាញ...');
  String get suggestedJobs => t('Suggested Jobs', 'ការងារណែនាំ');
  String get recentJobs => t('Recent Jobs', 'ការងារថ្មីៗ');
  String get seeAll => t('See All', 'មើលទាំងអស់');
  String get viewJob => t('View Job', 'មើលការងារ');
  String get salaryNegotiable => t('Salary Negotiable', 'ប្រាក់ខែចរចា');
  String get noJobsFound => t('No Jobs Found', 'រកមិនឃើញការងារ');
  String get tryAdjustingSearch => t(
        'Try adjusting your search query or filters.',
        'សូមសាកល្បងកែប្រែពាក្យស្វែងរក ឬតម្រងរបស់អ្នក។',
      );
  String get clearFilters => t('Clear Filters', 'សម្អាតតម្រង');
  String get filterJobs => t('Filter Jobs', 'តម្រងការងារ');
  String get location => t('Location', 'ទីតាំង');
  String get jobCategory => t('Job Category', 'ប្រភេទការងារ');
  String get experienceLevel => t('Experience Level', 'កម្រិតបទពិសោធន៍');
  String get reset => t('Reset', 'កំណត់ឡើងវិញ');
  String get applyFilters => t('Apply Filters', 'អនុវត្តតម្រង');
  String get more => t('More', 'បន្ថែម');

  // ── Search Screen ───────────────────────────────────────────────────────
  String get exploreJobs => t('Explore Jobs', 'ស្វែងរកការងារ');
  String get searchSubtitle =>
      t('Search in English or Khmer', 'ស្វែងរកជាភាសាខ្មែរ ឬអង់គ្លេស');
  String get recentSearches => t('Recent Searches', 'ការស្វែងរកថ្មីៗ');
  String get clear => t('Clear', 'សម្អាត');
  String get popularSearches => t('Popular Searches', 'ពាក្យស្វែងរកពេញនិយម');
  String get browseByCategory => t('Browse by Category', 'ស្វែងរកតាមប្រភេទ');
  String get allCambodia => t('All', 'ទាំងអស់');
  String get noMatchingJobs => t('No Matching Jobs', 'គ្មានការងារសមស្រប');
  String get tryAnotherKeyword => t(
        'Try another keyword (English or Khmer), location, or category.',
        'សូមសាកល្បងពាក្យផ្សេង ទីតាំង ឬប្រភេទការងារផ្សេង។',
      );
  String get clearSearch => t('Clear Search', 'សម្អាតការស្វែងរក');
  String jobsFoundCount(int count) => isKhmer
      ? 'រកឃើញ $count ការងារ'
      : '$count ${count == 1 ? 'job' : 'jobs'} found';

  // ── Matches & AI Chat ───────────────────────────────────────────────────
  String get aiRecommendations => t('AI Recommendations', 'ការណែនាំដោយ AI');
  String get matchedToProfile =>
      t('Ranked by your skills & profile', 'រៀបចំតាមជំនាញ និងប្រវត្តិរូបអ្នក');
  String get allMatches => t('All Matches', 'សមស្របទាំងអស់');
  String get strongFit => t('Strong Fit', 'សមស្របខ្ពស់');
  String get goodFit => t('Good Fit', 'សមស្របល្អ');
  String get strongMatch => t('Strong Match', 'សមស្របខ្ពស់');
  String get goodMatch => t('Good Match', 'សមស្របល្អ');
  String get aiSuggested => t('AI Suggested', 'ណែនាំដោយ AI');
  String get aiSemantic => t('AI Semantic', 'AI វិភាគ');
  String get skillMatch => t('Skill Match', 'ជំនាញសមស្រប');
  String get askAi => t('Ask AI', 'សួរ AI');
  String get aiCareerAssistant =>
      t('AI Career Assistant', 'ជំនួយការការងារ AI');
  String get askAiHint => t(
        'Ask AI about jobs, skills, CV...',
        'សួរ AI អំពីការងារ ជំនាញ ឬ CV...',
      );
  String get aiThinking => t('AI Agent is thinking...', 'AI កំពុងគិត...');

  // ── Saved Jobs ──────────────────────────────────────────────────────────
  String get savedJobs => t('Saved Jobs', 'ការងារបានរក្សាទុក');
  String get savedSubtitle =>
      t('Jobs you bookmarked for later', 'ការងារដែលអ្នកបានរក្សាទុក');
  String get allSaved => t('All', 'ទាំងអស់');
  String get noSavedJobs => t('No Saved Jobs Yet', 'មិនទាន់មានការងាររក្សាទុក');
  String get noSavedJobsMsg => t(
        'Tap the heart icon on any job to save it here for quick access.',
        'ចុចរូបបេះដូងលើការងារណាមួយ ដើម្បីរក្សាទុកនៅទីនេះ។',
      );
  String get browseJobs => t('Browse Jobs', 'ស្វែងរកការងារ');
  String get undo => t('Undo', 'ត្រឡប់វិញ');

  // ── All Jobs / Job List ─────────────────────────────────────────────────
  String get allJobs => t('All Jobs', 'ការងារទាំងអស់');
  String get searchJobsOrCompanies =>
      t('Search jobs or companies...', 'ស្វែងរកការងារ ឬក្រុមហ៊ុន...');
  String get allCompanies => t('All Companies', 'គ្រប់ក្រុមហ៊ុន');

  // ── Job Detail ──────────────────────────────────────────────────────────
  String get jobDetails => t('Job Details', 'ព័ត៌មានលម្អិតការងារ');
  String get applyNow => t('Apply Now', 'ដាក់ពាក្យឥឡូវ');
  String get salary => t('SALARY', 'ប្រាក់ខែ');
  String get jobType => t('JOB TYPE', 'ប្រភេទការងារ');
  String get jobLevel => t('JOB LEVEL', 'កម្រិតការងារ');
  String get workMode => t('WORK MODE', 'របៀបធ្វើការ');
  String get source => t('SOURCE', 'ប្រភព');
  String get openings => t('OPENINGS', 'ចំនួនជ្រើសរើស');
  String get deadline => t('DEADLINE', 'ផុតកំណត់');
  String get posted => t('POSTED', 'បានបង្ហោះ');
  String get negotiable => t('Negotiable', 'ចរចា');
  String get requiredSkills => t('Required Skills', 'ជំនាញត្រូវការ');
  String get missingSkills => t('Skills to Improve', 'ជំនាញគួរបន្ថែម');
  String get jobDescription => t('Job Description', 'ពិពណ៌នាការងារ');
  String get aboutCompany => t('About Company', 'អំពីក្រុមហ៊ុន');
  String get website => t('Website', 'គេហទំព័រ');
  String get openMap => t('Open Map', 'បើកផែនទី');
  String get openDirections =>
      t('Open directions in Google Maps', 'បើកទិសដៅក្នុង Google Maps');
  String get applicationContact =>
      t('Application & Contact', 'ការដាក់ពាក្យ និងទំនាក់ទំនង');
  String get active => t('Active', 'កំពុងជ្រើសរើស');

  // ── Profile & Settings ──────────────────────────────────────────────────
  String get profile => t('Profile', 'ប្រវត្តិរូប');
  String get skills => t('Skills', 'ជំនាញ');
  String get aiMatches => t('AI Matches', 'សមស្រប AI');
  String get saved => t('Saved', 'បានរក្សា');
  String get accountSection => t('ACCOUNT', 'គណនី');
  String get preferencesSection => t('PREFERENCES', 'ការកំណត់');
  String get supportSection => t('SUPPORT', 'ជំនួយ');
  String get myAccount => t('My Account', 'គណនីរបស់ខ្ញុំ');
  String get myAccountSub =>
      t('Name, education, salary & location', 'ឈ្មោះ ការសិក្សា ប្រាក់ខែ និងទីតាំង');
  String get mySkillsRole => t('My Skills & Role', 'ជំនាញ និងតួនាទី');
  String get applyHistory => t('Apply History', 'ប្រវត្តិការដាក់ពាក្យ');
  String get securityLogin => t('Security & Login', 'សុវត្ថិភាព និងការចូល');
  String get securityLoginSub =>
      t('Change password, email & phone', 'ប្តូរពាក្យសម្ងាត់ អ៊ីមែល និងទូរស័ព្ទ');
  String get jobNotifications => t('Job Notifications', 'ការជូនដំណឹងការងារ');
  String get jobNotificationsSub =>
      t('Alerts for new matching jobs', 'ជូនដំណឹងពេលមានការងារថ្មីសមស្រប');
  String get appearance => t('Appearance', 'រូបរាងកម្មវិធី');
  String get darkThemeActive => t('Dark theme active', 'កំពុងប្រើផ្ទៃងងឹត');
  String get lightThemeActive => t('Light theme active', 'កំពុងប្រើផ្ទៃភ្លឺ');
  String get dark => t('Dark', 'ងងឹត');
  String get light => t('Light', 'ភ្លឺ');
  String get accentColor => t('Accent Color', 'ពណ៌សំខាន់');
  String get accentColorSub =>
      t('Personalize buttons & highlights', 'ប្តូរពណ៌ប៊ូតុង និងចំណុចសំខាន់');
  String get fontSize => t('Font Size', 'ទំហំអក្សរ');
  String get fontSizeSub =>
      t('Adjust text scale across app', 'កែសម្រួលទំហំអក្សរទូទាំងកម្មវិធី');
  String get language => t('Language', 'ភាសា');
  String get languageSub => t('Khmer & English', 'ភាសាខ្មែរ និងអង់គ្លេស');
  String get helpCenter => t('Help & Support', 'ជំនួយ និងការគាំទ្រ');
  String get helpCenterSub =>
      t('FAQs, tips & contact support', 'សំណួរញឹកញាប់ និងទំនាក់ទំនង');
  String get logOut => t('Log Out', 'ចាកចេញ');
  String get logOutConfirm => t(
        'Are you sure you want to log out of your JobMatch account?',
        'តើអ្នកពិតជាចង់ចាកចេញពីគណនី JobMatch មែនទេ?',
      );
  String get logOutSyncedHint => t(
        'Your profile & saved jobs stay safely synced.',
        'ប្រវត្តិរូប និងការងាររក្សាទុករបស់អ្នកនៅតែរក្សាសុវត្ថិភាព។',
      );
  String get cancel => t('Cancel', 'បោះបង់');
  String get saveChanges => t('Save Changes', 'រក្សាទុកការផ្លាស់ប្តូរ');
  String get livePreview => t('LIVE PREVIEW', 'មើលជាមុន');
  String get chooseTheme => t('Choose Appearance', 'ជ្រើសរើសរូបរាង');
  String get applyLightMode => t('Apply Light Mode', 'អនុវត្តផ្ទៃភ្លឺ');
  String get applyDarkMode => t('Apply Dark Mode', 'អនុវត្តផ្ទៃងងឹត');
  String get small => t('Small', 'តូច');
  String get defaultLabel => t('Default', 'ធម្មតា');
  String get large => t('Large', 'ធំ');
  String get xl => t('XL', 'ធំខ្លាំង');
}

extension AppStringsContext on BuildContext {
  /// Subscribes to [PreferencesProvider] so any widget calling `context.l10n`
  /// rebuilds smoothly whenever the user switches between English and Khmer.
  AppStrings get l10n {
    try {
      final isKhmer = watch<PreferencesProvider>().isKhmer;
      return AppStrings(isKhmer: isKhmer);
    } catch (_) {
      return const AppStrings(isKhmer: false);
    }
  }
}
