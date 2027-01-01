import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../app/app_router.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/theme/app_theme_colors.dart';
import '../../../data/models/user_model.dart';
import '../../../data/services/secure_storage_service.dart';
import '../../../shared/models/season_atmosphere_mode.dart';
import '../../../shared/widgets/empty_state_view.dart';
import '../../../shared/widgets/season_atmosphere_overlay.dart';
import '../../../shared/widgets/staggered_entrance.dart';
import '../../auth/providers/auth_provider.dart';
import '../../bookmarks/providers/bookmarks_provider.dart';
import '../../home/widgets/home_top_status_veil.dart';
import '../../matching/providers/ai_chat_provider.dart';
import '../../matching/providers/matching_provider.dart';
import '../../notifications/providers/notifications_provider.dart';
import '../models/profile_setup_options.dart';
import '../providers/apply_history_provider.dart';
import '../providers/preferences_provider.dart';
import '../widgets/country_flag_circle.dart';
import '../widgets/logout_confirm_dialog.dart';
import '../widgets/profile_accent_color_sheet.dart';
import '../widgets/profile_account_sheet.dart';
import '../widgets/profile_apply_history_sheet.dart';
import '../widgets/profile_avatar_sheet.dart';
import '../widgets/profile_banner_sheet.dart';
import '../widgets/profile_banner_templates.dart';
import '../widgets/profile_font_size_sheet.dart';
import '../widgets/profile_help_sheet.dart';
import '../widgets/profile_hero_header.dart';
import '../widgets/profile_language_sheet.dart';
import '../widgets/profile_menu_tile.dart';
import '../widgets/profile_season_sheet.dart';
import '../widgets/profile_security_sheet.dart';
import '../widgets/profile_skills_sheet.dart';
import '../widgets/profile_stats_bar.dart';
import '../widgets/profile_theme_sheet.dart';
import '../widgets/profile_themes_sheet.dart';

/// SCR-07: Thin screen coordinator for Candidate Profile & Skill Management.
/// Combines a dynamic curved JobMatch Blue hero header, floating live stats
/// bar (Skills, AI Matches, Saved), pull-to-refresh, and staggered menu cards.
class ProfileScreen extends StatefulWidget {
  final VoidCallback? onOpenMatches;
  final VoidCallback? onOpenSaved;
  final ValueListenable<int>? visitListenable;

  const ProfileScreen({
    super.key,
    this.onOpenMatches,
    this.onOpenSaved,
    this.visitListenable,
  });

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen>
    with AutomaticKeepAliveClientMixin {
  final _storage = SecureStorageService();
  final _scrollController = ScrollController();
  String? _bio;
  String? _gender;
  int? _expectedSalaryMax;
  bool _hasLocalGenderOverride = false;
  int? _loadedExtrasUserId;
  int _statsAnimTrigger = 0;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    widget.visitListenable?.addListener(_onTabRevisited);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final auth = context.read<AuthProvider>();
      if (auth.isAuthenticated && auth.availableSkills.isEmpty) {
        auth.fetchAvailableSkills();
      }
      final uid = auth.currentProfile?.userId ?? auth.currentUser?.id;
      if (uid != null && uid > 0) {
        _loadUserExtras(uid);
      }
    });
  }

  @override
  void didUpdateWidget(covariant ProfileScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.visitListenable != widget.visitListenable) {
      oldWidget.visitListenable?.removeListener(_onTabRevisited);
      widget.visitListenable?.addListener(_onTabRevisited);
    }
  }

  @override
  void dispose() {
    widget.visitListenable?.removeListener(_onTabRevisited);
    _scrollController.dispose();
    super.dispose();
  }

  void _onTabRevisited() {
    if (!mounted) return;
    setState(() => _statsAnimTrigger++);
    // Silently keep Profile, Saved & AI Matches fresh whenever returning to Profile
    final auth = context.read<AuthProvider>();
    if (auth.isAuthenticated) {
      tryRefresh(() => auth.fetchProfile());
      final uid = auth.currentProfile?.userId ?? auth.currentUser?.id;
      if (uid != null && uid > 0) {
        _loadUserExtras(uid);
      }
    }
    tryRefresh(() => context.read<BookmarksProvider>().fetchBookmarks());
    tryRefresh(() => context.read<MatchingProvider>().fetchRecommendations());
  }

  Future<void> _loadUserExtras(int userId) async {
    final switchingUser =
        _loadedExtrasUserId != null && _loadedExtrasUserId != userId;
    _loadedExtrasUserId = userId;
    if (switchingUser && mounted) {
      setState(() {
        _bio = null;
        _gender = null;
        _expectedSalaryMax = null;
        _hasLocalGenderOverride = false;
      });
    }
    try {
      final results = await Future.wait<dynamic>([
        _storage.getBio(userId),
        _storage.getGender(userId),
        _storage.getExpectedSalaryMax(userId),
      ]);
      final savedBio = results[0] as String?;
      final savedGender = results[1] as String?;
      final savedSalaryMax = results[2] as int?;
      if (mounted &&
          _loadedExtrasUserId == userId &&
          (_bio != savedBio ||
              _gender != savedGender ||
              _expectedSalaryMax != savedSalaryMax)) {
        setState(() {
          _bio = savedBio;
          _gender = savedGender;
          _expectedSalaryMax = savedSalaryMax;
        });
      }
    } catch (_) {}
  }

  String _formatLevel(String raw) {
    return ProfileSetupOptions.labelForExperience(raw);
  }

  String _buildAccountSummary(ProfileModel profile, AppStrings l10n) {
    final parts = <String>[];
    if (profile.education?.trim().isNotEmpty == true) {
      parts.add(profile.education!.trim());
    }
    if (profile.preferredLocation.trim().isNotEmpty) {
      parts.add(profile.preferredLocation.trim());
    }
    if (profile.expectedSalary != null) {
      final minVal = profile.expectedSalary!;
      final validMax =
          _expectedSalaryMax != null && _expectedSalaryMax! >= minVal.round()
          ? _expectedSalaryMax!.toDouble()
          : null;
      parts.add(
        '${ProfileSetupOptions.formatSalaryRange(minVal, validMax)}/mo',
      );
    }
    return parts.isNotEmpty ? parts.join(' • ') : l10n.myAccountSub;
  }

  double _computeCompleteness(ProfileModel p) {
    int filled = 0;
    const total = 5;
    if (p.fullName.trim().isNotEmpty) filled++;
    if (p.preferredRole.trim().isNotEmpty) filled++;
    if (p.skills.isNotEmpty) filled++;
    if (p.preferredLocation.trim().isNotEmpty) filled++;
    if ((p.education?.trim().isNotEmpty ?? false) || p.expectedSalary != null) {
      filled++;
    }
    return filled / total;
  }

  int _safeMatchesCount(BuildContext context) {
    try {
      return context.watch<MatchingProvider>().recommendations.length;
    } catch (_) {
      return 0;
    }
  }

  int _safeSavedCount(BuildContext context) {
    try {
      return context.watch<BookmarksProvider>().bookmarks.length;
    } catch (_) {
      return 0;
    }
  }

  Future<void> _onRefresh() async {
    final auth = context.read<AuthProvider>();
    final uid = auth.currentProfile?.userId ?? auth.currentUser?.id;
    await Future.wait([
      tryRefresh(() => auth.fetchProfile()),
      auth.fetchAvailableSkills(),
      if (uid != null && uid > 0) _loadUserExtras(uid),
      tryRefresh(
        () =>
            context.read<MatchingProvider>().fetchRecommendations(force: true),
      ),
      tryRefresh(() => context.read<BookmarksProvider>().fetchBookmarks()),
    ]);
  }

  Future<void> tryRefresh(Future<void> Function() action) async {
    try {
      await action();
    } catch (_) {}
  }

  void _showSuccessToast(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: AppColors.success,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }

  Future<void> _openAccountSheet(
    ProfileModel profile, {
    bool focusPreferences = false,
  }) async {
    final saved = await ProfileAccountSheet.show(
      context,
      profile: profile,
      focusPreferences: focusPreferences,
      onGenderChanged: (nextGender) {
        if (mounted) {
          setState(() {
            _gender = nextGender;
            _hasLocalGenderOverride = true;
          });
        }
      },
    );
    if (saved == true && mounted) {
      _hasLocalGenderOverride = false;
      final auth = context.read<AuthProvider>();
      final uid = (auth.currentProfile?.userId ?? 0) > 0
          ? auth.currentProfile!.userId
          : (profile.userId > 0 ? profile.userId : (auth.currentUser?.id ?? 0));
      if (uid > 0) {
        await _loadUserExtras(uid);
      }
      _showSuccessToast('Profile updated successfully!');
    }
  }

  Future<void> _openSkillsSheet(
    ProfileModel profile,
    List<String> availableSkills,
  ) async {
    final saved = await ProfileSkillsSheet.show(
      context,
      profile: profile,
      availableSkills: availableSkills,
    );
    if (saved == true) {
      _showSuccessToast('Skills saved — AI Recommendations refreshed!');
    }
  }

  Future<void> _confirmLogout() async {
    final auth = context.read<AuthProvider>();
    final user = auth.currentUser;
    final profile = auth.currentProfile;
    final emailOrPhone = (user?.email.isNotEmpty ?? false)
        ? user!.email
        : (user?.phoneNumber ?? '');
    final displayName = (profile?.fullName.trim().isNotEmpty ?? false)
        ? profile!.fullName.trim()
        : (user?.email.split('@').first ?? '');

    final confirmed = await LogoutConfirmDialog.show(
      context,
      displayName: displayName,
      accountSubtitle: emailOrPhone,
    );

    if (!confirmed || !mounted) return;
    await context.read<AuthProvider>().logout();
    if (!mounted) return;
    try {
      context.read<BookmarksProvider>().clear();
    } catch (_) {}
    try {
      context.read<MatchingProvider>().clear();
    } catch (_) {}
    try {
      context.read<ApplyHistoryProvider>().clearMemory();
    } catch (_) {}
    try {
      context.read<AiChatProvider>().clearMemory();
    } catch (_) {}
    try {
      context.read<NotificationsProvider>().clearMemory();
    } catch (_) {}
    _bio = null;
    _gender = null;
    _expectedSalaryMax = null;
    _hasLocalGenderOverride = false;
    _loadedExtrasUserId = null;
    try {
      context.read<PreferencesProvider>().clearBannerMemory();
    } catch (_) {}
    Navigator.pushNamedAndRemoveUntil(
      context,
      AppRouter.login,
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final auth = context.watch<AuthProvider>();

    if (!auth.isAuthenticated) {
      final p = context.palette;
      final bg = SeasonAtmosphereOverlay.scaffoldColor(context, p.background);
      return Scaffold(
        backgroundColor: bg,
        appBar: AppBar(
          backgroundColor: bg,
          elevation: 0,
          centerTitle: true,
          title: Text(
            'Profile',
            style: AppTextStyles.h2.copyWith(color: p.textPrimary),
          ),
        ),
        body: EmptyStateView(
          icon: Icons.person_outline_rounded,
          title: 'Sign In Required',
          message: 'Sign in to manage your profile and skills for AI job recommendations.',
          actionText: 'Sign In',
          onAction: () => Navigator.pushNamed(context, AppRouter.login),
        ),
      );
    }

    final user = auth.currentUser;
    final profile =
        auth.currentProfile ??
        ProfileModel(
          id: 0,
          userId: user?.id ?? 0,
          fullName: user?.email.split('@').first ?? 'Candidate',
          preferredRole: '',
        );

    final activeUserId = profile.userId > 0 ? profile.userId : (user?.id ?? 0);
    if (activeUserId > 0 && _loadedExtrasUserId != activeUserId) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _loadUserExtras(activeUserId);
        try {
          final prefsProvider = context.read<PreferencesProvider>();
          prefsProvider.loadBannerForUser(activeUserId).then((_) {
            if (!mounted) return;
            final remoteBanner = profile.bannerTemplate?.trim();
            if (remoteBanner != null &&
                remoteBanner.isNotEmpty &&
                !prefsProvider.hasCustomBanner &&
                prefsProvider.profileBannerKey == 'aurora' &&
                remoteBanner != 'aurora') {
              prefsProvider.setProfileBanner(remoteBanner);
            }
          });
        } catch (_) {}
      });
    }

    final roleSummary = [
      if (profile.preferredRole.trim().isNotEmpty) profile.preferredRole.trim(),
      _formatLevel(profile.experienceLevel),
    ].join(' • ');

    final matchesCount = _safeMatchesCount(context);
    final savedCount = _safeSavedCount(context);
    List<dynamic> applyItems = const [];
    try {
      applyItems = context.watch<ApplyHistoryProvider>().items;
    } catch (_) {}

    PreferencesProvider? prefs;
    try {
      prefs = context.watch<PreferencesProvider>();
    } catch (_) {}
    final notifEnabled = prefs?.jobNotificationsEnabled ?? true;
    final themeMode = prefs?.themeMode ?? ThemeMode.light;
    final seasonMode = prefs?.seasonMode ?? SeasonAtmosphereMode.off;
    final languageLabel = prefs?.languageLabel ?? 'English';
    final fontSizeLabel = prefs?.fontSizeLabel ?? 'Default';
    final accentOpt =
        prefs?.accentOption ?? PreferencesProvider.accentOptions.first;
    final customBannerBytes = prefs?.profileBannerKey == 'custom'
        ? prefs?.customBannerBytes
        : null;
    final remoteBannerUrl =
        (prefs?.profileBannerKey == 'custom' ||
            (prefs?.profileBannerKey == 'aurora' &&
                profile.bannerTemplate == 'custom'))
        ? profile.bannerUrl
        : null;
    final activeThemePack = prefs?.activeThemePack;
    final bannerTpl = ProfileBannerTemplates.byKey(
      prefs?.profileBannerKey ?? 'aurora',
    );
    final heroGradient = (customBannerBytes != null || remoteBannerUrl != null)
        ? const [Color(0xFF0F172A), Color(0xFF1E293B), Color(0xFF0F172A)]
        : bannerTpl.resolveColors([
            accentOpt.deepColor,
            accentOpt.color,
            accentOpt.lightColor,
          ]);
    final l10n = context.l10n;
    final localizedFontSize = switch (fontSizeLabel) {
      'Small' => l10n.small,
      'Large' => l10n.large,
      'XL' => l10n.xl,
      _ => l10n.defaultLabel,
    };
    final activeAccent = accentOpt.color;
    final isDarkTheme = Theme.of(context).brightness == Brightness.dark;
    final chevronBg = isDarkTheme
        ? const Color(0xFF1B273E)
        : const Color(0xFFF3F6FB);

    return Scaffold(
      backgroundColor: SeasonAtmosphereOverlay.scaffoldColor(
        context,
        Theme.of(context).scaffoldBackgroundColor,
      ),
      body: Stack(
        children: [
          RefreshIndicator(
            color: Colors.white,
            backgroundColor: heroGradient.first,
            onRefresh: _onRefresh,
            child: CustomScrollView(
              controller: _scrollController,
              physics: const BouncingScrollPhysics(
                parent: AlwaysScrollableScrollPhysics(),
              ),
              slivers: [
                // Dynamic Curved Hero + Clean Stat Cards Below
                SliverToBoxAdapter(
                  child: Column(
                    children: [
                      Stack(
                        clipBehavior: Clip.none,
                        children: [
                          // Seamless overscroll backdrop above the hero so pulling
                          // down to refresh never reveals a white cut-off gap.
                          Positioned(
                            top: -420,
                            left: 0,
                            right: 0,
                            height: 450,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [heroGradient.first, heroGradient[1]],
                                ),
                              ),
                            ),
                          ),
                          ProfileHeroHeader(
                            fullName: profile.fullName,
                            subtitle: (profile.bio?.trim().isNotEmpty == true)
                                ? profile.bio!.trim()
                                : (_bio ?? ''),
                            roleSummary: roleSummary,
                            completeness: _computeCompleteness(profile),
                            accentColor: activeAccent,
                            bannerTemplateKey: bannerTpl.key,
                            customBannerBytes: customBannerBytes,
                            customBannerUrl: remoteBannerUrl,
                            gender: _hasLocalGenderOverride
                                ? _gender
                                : (profile.gender ?? _gender),
                            gradientColors: heroGradient,
                            avatarUrl: profile.avatarUrl,
                            email: user?.email,
                            onEditTap: () => _openAccountSheet(profile),
                            onBannerTap: () => ProfileBannerSheet.show(context),
                            onAvatarTap: () async {
                              final changed = await ProfileAvatarSheet.show(
                                context,
                                hasCustomAvatar:
                                    profile.avatarUrl != null &&
                                    profile.avatarUrl!.trim().isNotEmpty,
                              );
                              if (changed == true && mounted) {
                                _showSuccessToast(
                                  l10n.t(
                                    'Profile photo updated!',
                                    'បានធ្វើបច្ចុប្បន្នភាពរូបភាពប្រវត្តិរូប!',
                                  ),
                                );
                              }
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      ProfileStatsBar(
                        skillsCount: profile.skills.length,
                        matchesCount: matchesCount,
                        savedCount: savedCount,
                        animationTrigger: _statsAnimTrigger,
                        onSkillsTap: () =>
                            _openSkillsSheet(profile, auth.availableSkills),
                        onMatchesTap: widget.onOpenMatches,
                        onSavedTap: widget.onOpenSaved,
                      ),
                      const SizedBox(height: 8),
                    ],
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 4, 20, 112),
                  sliver: SliverList(
                    delegate: SliverChildListDelegate([
                      _ProfileSectionLabel(l10n.accountSection),
                      StaggeredEntrance(
                        index: 0,
                        step: const Duration(milliseconds: 40),
                        child: ProfileMenuTile(
                          icon: Icons.person_outline_rounded,
                          title: l10n.myAccount,
                          subtitle: _buildAccountSummary(profile, l10n),
                          onTap: () => _openAccountSheet(profile),
                        ),
                      ),
                      StaggeredEntrance(
                        index: 1,
                        step: const Duration(milliseconds: 40),
                        child: ProfileMenuTile(
                          icon: Icons.auto_awesome_outlined,
                          title: l10n.mySkillsRole,
                          badgeText: l10n.isKhmer
                              ? '${profile.skills.length} ជំនាញ'
                              : '${profile.skills.length} skills',
                          subtitle: profile.skills.isNotEmpty
                              ? profile.skills.take(4).join(', ')
                              : l10n.t(
                                  'Add skills to power AI matching',
                                  'បន្ថែមជំនាញដើម្បីឱ្យ AI ស្វែងរកការងារ',
                                ),
                          onTap: () =>
                              _openSkillsSheet(profile, auth.availableSkills),
                        ),
                      ),
                      _ProfileSectionLabel(l10n.t('HISTORY', 'ប្រវត្តិ')),
                      StaggeredEntrance(
                        index: 2,
                        step: const Duration(milliseconds: 40),
                        child: ProfileMenuTile(
                          icon: Icons.history_rounded,
                          title: l10n.applyHistory,
                          badgeText: applyItems.isNotEmpty
                              ? (l10n.isKhmer
                                    ? '${applyItems.length} ដង'
                                    : '${applyItems.length} applied')
                              : null,
                          subtitle: applyItems.isNotEmpty
                              ? '${applyItems.first.job.title} • ${applyItems.first.formattedDateTime}'
                              : l10n.t(
                                  'Jobs you applied to with date & time',
                                  'ការងារដែលអ្នកបានដាក់ពាក្យ មានថ្ងៃ និងម៉ោង',
                                ),
                          onTap: () => ProfileApplyHistorySheet.show(context),
                        ),
                      ),
                      _ProfileSectionLabel(l10n.t('SECURITY', 'សុវត្ថិភាព')),
                      StaggeredEntrance(
                        index: 3,
                        step: const Duration(milliseconds: 40),
                        child: ProfileMenuTile(
                          icon: Icons.shield_outlined,
                          title: l10n.securityLogin,
                          subtitle: l10n.securityLoginSub,
                          onTap: () async {
                            final msg = await ProfileSecuritySheet.show(
                              context,
                            );
                            if (msg != null && msg.isNotEmpty) {
                              _showSuccessToast(msg);
                            }
                          },
                        ),
                      ),
                      _ProfileSectionLabel(l10n.preferencesSection),
                      StaggeredEntrance(
                        index: 4,
                        step: const Duration(milliseconds: 40),
                        child: Builder(
                          builder: (context) {
                            int unread = 0;
                            try {
                              unread = context
                                  .watch<NotificationsProvider>()
                                  .unreadCount;
                            } catch (_) {}
                            return ProfileMenuTile(
                              icon: Icons.notifications_none_rounded,
                              title: l10n.jobNotifications,
                              badgeText: unread > 0
                                  ? (l10n.isKhmer
                                        ? '$unread ថ្មី'
                                        : '$unread new')
                                  : null,
                              subtitle: notifEnabled
                                  ? l10n.jobNotificationsSub
                                  : l10n.t(
                                      'Notifications paused',
                                      'បានផ្អាកការជូនដំណឹង',
                                    ),
                              onTap: () => Navigator.pushNamed(
                                context,
                                AppRouter.notifications,
                              ),
                              trailing: Switch.adaptive(
                                value: notifEnabled,
                                activeTrackColor: activeAccent,
                                onChanged: (val) {
                                  HapticFeedback.selectionClick();
                                  prefs?.setJobNotifications(val);
                                  if (val) {
                                    try {
                                      context
                                          .read<NotificationsProvider>()
                                          .showLiveAlertsEnabledBanner(
                                            isKhmer: l10n.isKhmer,
                                          );
                                    } catch (_) {}
                                  }
                                },
                              ),
                            );
                          },
                        ),
                      ),
                      StaggeredEntrance(
                        index: 3,
                        step: const Duration(milliseconds: 40),
                        child: ProfileMenuTile(
                          icon: switch (themeMode) {
                            ThemeMode.dark => Icons.dark_mode_outlined,
                            ThemeMode.system => Icons.brightness_auto_rounded,
                            ThemeMode.light => Icons.light_mode_outlined,
                          },
                          title: l10n.appearance,
                          subtitle: l10n.chooseTheme,
                          onTap: () => ProfileThemeSheet.show(context),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              AnimatedSwitcher(
                                duration: const Duration(milliseconds: 220),
                                child: Text(
                                  switch (themeMode) {
                                    ThemeMode.dark => l10n.dark,
                                    ThemeMode.system => l10n.t(
                                      'Auto',
                                      'ស្វ័យប្រវត្តិ',
                                    ),
                                    ThemeMode.light => l10n.light,
                                  },
                                  key: ValueKey(
                                    '${themeMode.name}_${l10n.isKhmer}',
                                  ),
                                  style: AppTextStyles.caption.copyWith(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: activeAccent,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                width: 30,
                                height: 30,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: chevronBg,
                                ),
                                child: const Icon(
                                  Icons.chevron_right_rounded,
                                  color: AppColors.textSecondary,
                                  size: 19,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      StaggeredEntrance(
                        index: 3,
                        step: const Duration(milliseconds: 40),
                        child: ProfileMenuTile(
                          icon: switch (activeThemePack?.id) {
                            'khmer_heritage' => Icons.temple_buddhist_outlined,
                            'bon_om_touk' => Icons.sailing_outlined,
                            'pchum_ben' => Icons.spa_outlined,
                            'golden_land' => Icons.auto_awesome_outlined,
                            'khmer_new_year' => Icons.celebration_outlined,
                            'retro' => Icons.photo_camera_outlined,
                            'dots' => Icons.grain_rounded,
                            _ => Icons.auto_awesome_mosaic_outlined,
                          },
                          title: l10n.t('Themes', 'ផ្ទៃកម្មវិធី'),
                          subtitle: l10n.t(
                            'Cambodian cultural & festival themes',
                            'ផ្ទៃវប្បធម៌ និងពិធីបុណ្យខ្មែរ',
                          ),
                          onTap: () => ProfileThemesSheet.show(context),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              AnimatedSwitcher(
                                duration: const Duration(milliseconds: 240),
                                child: (activeThemePack?.hasLocalAsset ?? false)
                                    ? Container(
                                        key: ValueKey(
                                          'thumb_${activeThemePack!.id}',
                                        ),
                                        width: 22,
                                        height: 22,
                                        padding: const EdgeInsets.all(1.4),
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          border: Border.all(
                                            color: activeThemePack.accentColor
                                                .withValues(alpha: 0.75),
                                            width: 1.4,
                                          ),
                                        ),
                                        child: ClipOval(
                                          child: Image.asset(
                                            activeThemePack.assetPath!,
                                            width: 19,
                                            height: 19,
                                            fit: BoxFit.cover,
                                            alignment:
                                                activeThemePack.id ==
                                                    'khmer_new_year'
                                                ? Alignment.bottomCenter
                                                : Alignment.topCenter,
                                            gaplessPlayback: true,
                                          ),
                                        ),
                                      )
                                    : Container(
                                        key: ValueKey(
                                          'icon_${activeThemePack?.id ?? 'classic'}',
                                        ),
                                        width: 22,
                                        height: 22,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: activeAccent.withValues(
                                            alpha: 0.14,
                                          ),
                                        ),
                                        child: Icon(
                                          activeThemePack?.id == 'dots'
                                              ? Icons.grain_rounded
                                              : Icons
                                                    .auto_awesome_mosaic_rounded,
                                          size: 13,
                                          color: activeAccent,
                                        ),
                                      ),
                              ),
                              const SizedBox(width: 7),
                              AnimatedSwitcher(
                                duration: const Duration(milliseconds: 220),
                                child: Text(
                                  activeThemePack?.localizedName(
                                        isKhmer: l10n.isKhmer,
                                      ) ??
                                      'JobMatch',
                                  key: ValueKey(
                                    '${activeThemePack?.id ?? 'classic'}_${l10n.isKhmer}',
                                  ),
                                  style: AppTextStyles.caption.copyWith(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: activeAccent,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                width: 30,
                                height: 30,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: chevronBg,
                                ),
                                child: const Icon(
                                  Icons.chevron_right_rounded,
                                  color: AppColors.textSecondary,
                                  size: 19,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      StaggeredEntrance(
                        index: 4,
                        step: const Duration(milliseconds: 40),
                        child: ProfileMenuTile(
                          icon: switch (seasonMode) {
                            SeasonAtmosphereMode.auto => Icons.public_rounded,
                            SeasonAtmosphereMode.rainy =>
                              Icons.thunderstorm_outlined,
                            SeasonAtmosphereMode.dry => Icons.wb_sunny_outlined,
                            SeasonAtmosphereMode.snow => Icons.ac_unit_rounded,
                            SeasonAtmosphereMode.off =>
                              Icons.cloud_off_outlined,
                          },
                          title: l10n.t(
                            'Season & Weather',
                            'រដូវកាល និងអាកាសធាតុ',
                          ),
                          subtitle: l10n.t(
                            'Cambodia Rainy, Dry, or Snow wallpaper',
                            'ផ្ទៃអាកាសធាតុ រដូវវស្សា ប្រាំង ឬព្រិល',
                          ),
                          onTap: () => ProfileSeasonSheet.show(context),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              AnimatedSwitcher(
                                duration: const Duration(milliseconds: 220),
                                child: Text(
                                  switch (seasonMode) {
                                    SeasonAtmosphereMode.auto => l10n.t(
                                      'Auto',
                                      'ស្វ័យប្រវត្តិ',
                                    ),
                                    SeasonAtmosphereMode.rainy => l10n.t(
                                      'Rainy',
                                      'វស្សា',
                                    ),
                                    SeasonAtmosphereMode.dry => l10n.t(
                                      'Dry',
                                      'ប្រាំង',
                                    ),
                                    SeasonAtmosphereMode.snow => l10n.t(
                                      'Snow',
                                      'ព្រិល',
                                    ),
                                    SeasonAtmosphereMode.off => l10n.t(
                                      'Off',
                                      'បិទ',
                                    ),
                                  },
                                  key: ValueKey(
                                    '${seasonMode.key}_${l10n.isKhmer}',
                                  ),
                                  style: AppTextStyles.caption.copyWith(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: activeAccent,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                width: 30,
                                height: 30,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: chevronBg,
                                ),
                                child: const Icon(
                                  Icons.chevron_right_rounded,
                                  color: AppColors.textSecondary,
                                  size: 19,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      StaggeredEntrance(
                        index: 4,
                        step: const Duration(milliseconds: 40),
                        child: ProfileMenuTile(
                          icon: Icons.palette_outlined,
                          title: l10n.accentColor,
                          subtitle: l10n.accentColorSub,
                          onTap: () => ProfileAccentColorSheet.show(context),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 220),
                                width: 14,
                                height: 14,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: activeAccent,
                                  boxShadow: [
                                    BoxShadow(
                                      color: activeAccent.withValues(
                                        alpha: 0.35,
                                      ),
                                      blurRadius: 6,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 7),
                              AnimatedSwitcher(
                                duration: const Duration(milliseconds: 220),
                                child: Text(
                                  accentOpt.label,
                                  key: ValueKey(accentOpt.label),
                                  style: AppTextStyles.caption.copyWith(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: activeAccent,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                width: 30,
                                height: 30,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: chevronBg,
                                ),
                                child: const Icon(
                                  Icons.chevron_right_rounded,
                                  color: AppColors.textSecondary,
                                  size: 19,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      StaggeredEntrance(
                        index: 5,
                        step: const Duration(milliseconds: 40),
                        child: ProfileMenuTile(
                          icon: Icons.text_fields_rounded,
                          title: l10n.fontSize,
                          subtitle: l10n.fontSizeSub,
                          onTap: () => ProfileFontSizeSheet.show(context),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              AnimatedSwitcher(
                                duration: const Duration(milliseconds: 220),
                                child: Text(
                                  localizedFontSize,
                                  key: ValueKey(localizedFontSize),
                                  style: AppTextStyles.caption.copyWith(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: activeAccent,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                width: 30,
                                height: 30,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: chevronBg,
                                ),
                                child: const Icon(
                                  Icons.chevron_right_rounded,
                                  color: AppColors.textSecondary,
                                  size: 19,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      StaggeredEntrance(
                        index: 6,
                        step: const Duration(milliseconds: 40),
                        child: ProfileMenuTile(
                          icon: Icons.language_rounded,
                          title: l10n.language,
                          subtitle: l10n.languageSub,
                          onTap: () => ProfileLanguageSheet.show(context),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              CountryFlagCircle(
                                languageCode: prefs?.languageCode ?? 'en',
                                size: 20,
                              ),
                              const SizedBox(width: 7),
                              AnimatedSwitcher(
                                duration: const Duration(milliseconds: 220),
                                child: Text(
                                  languageLabel,
                                  key: ValueKey(languageLabel),
                                  style: AppTextStyles.caption.copyWith(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: activeAccent,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                width: 30,
                                height: 30,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: chevronBg,
                                ),
                                child: const Icon(
                                  Icons.chevron_right_rounded,
                                  color: AppColors.textSecondary,
                                  size: 19,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      _ProfileSectionLabel(l10n.supportSection),
                      StaggeredEntrance(
                        index: 7,
                        step: const Duration(milliseconds: 40),
                        child: ProfileMenuTile(
                          icon: Icons.help_outline_rounded,
                          title: l10n.helpCenter,
                          subtitle: l10n.helpCenterSub,
                          onTap: () => ProfileHelpSheet.show(context),
                        ),
                      ),
                      StaggeredEntrance(
                        index: 8,
                        step: const Duration(milliseconds: 40),
                        child: ProfileMenuTile(
                          icon: Icons.logout_rounded,
                          title: l10n.logOut,
                          isDestructive: true,
                          onTap: _confirmLogout,
                        ),
                      ),
                    ]),
                  ),
                ),
              ],
            ),
          ),
          HomeTopStatusVeil(
            scrollController: _scrollController,
            fadeStartOffset: 220.0,
          ),
        ],
      ),
    );
  }
}

class _ProfileSectionLabel extends StatelessWidget {
  final String text;

  const _ProfileSectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final hasTheme = SeasonAtmosphereOverlay.hasCulturalTheme(context);

    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 6, 6, 6),
      child: Text(
        text,
        style: AppTextStyles.caption.copyWith(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.9,
          color: hasTheme
              ? (p.isDark ? const Color(0xFFCBD5E1) : const Color(0xFF475569))
              : AppColors.textSecondary,
        ),
      ),
    );
  }
}
