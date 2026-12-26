import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../app/app_router.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/theme/app_theme_colors.dart';
import '../../../data/models/app_notification.dart';
import '../../../shared/widgets/press_scale.dart';
import '../../../shared/widgets/season_atmosphere_overlay.dart';
import '../../../shared/widgets/staggered_entrance.dart';
import '../../matching/providers/matching_provider.dart';
import '../../profile/providers/preferences_provider.dart';
import '../providers/notifications_provider.dart';
import '../widgets/notification_feed_item.dart';
import '../widgets/notification_segmented_tabs.dart';

/// Clean, editorial full-screen Notifications page with:
/// - Minimal top bar with live-alerts toggle dot & mark-all-read action
/// - Full-width gliding segmented tabs (All / Matches / Applied)
/// - Smooth directional slide + fade transition between tabs
/// - Smart Recent (24h) / Earlier grouping & staggered card entrance
/// - Pull-to-refresh to re-check high-score AI matches in real time
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  final _scrollController = ScrollController();
  int _tabIndex = 0;
  int _previousTabIndex = 0;
  bool _isScrolled = false;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final next = _scrollController.offset > 6;
    if (next != _isScrolled) {
      setState(() => _isScrolled = next);
    }
  }

  String _relativeTime(DateTime dt, bool isKhmer) {
    final diff = DateTime.now().difference(dt);
    if (diff.inSeconds < 60) return isKhmer ? 'ឥឡូវ' : 'Just now';
    if (diff.inMinutes < 60) {
      return isKhmer ? '${diff.inMinutes} នាទី' : '${diff.inMinutes}m ago';
    }
    if (diff.inHours < 24) {
      return isKhmer ? '${diff.inHours} ម៉ោង' : '${diff.inHours}h ago';
    }
    return isKhmer ? '${diff.inDays} ថ្ងៃ' : '${diff.inDays}d ago';
  }

  bool _isRecent(DateTime dt) => DateTime.now().difference(dt).inHours < 24;

  Future<void> _onRefresh() async {
    try {
      await context.read<NotificationsProvider>().mergeNativeNotifiedJobIds();
      if (!mounted) return;
      await context.read<MatchingProvider>().fetchRecommendations(force: true);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l10n = context.l10n;
    final notifProvider = context.watch<NotificationsProvider>();
    PreferencesProvider? prefs;
    try {
      prefs = context.watch<PreferencesProvider>();
    } catch (_) {}
    final alertsEnabled = prefs?.jobNotificationsEnabled ?? true;

    final allItems = notifProvider.items;
    final matchItems = allItems
        .where((n) => n.type == AppNotificationType.highMatchJob)
        .toList();
    final applyItems = allItems
        .where((n) => n.type == AppNotificationType.applicationSubmitted)
        .toList();

    final filtered = switch (_tabIndex) {
      1 => matchItems,
      2 => applyItems,
      _ => allItems,
    };

    final recentItems = filtered.where((n) => _isRecent(n.createdAt)).toList();
    final earlierItems =
        filtered.where((n) => !_isRecent(n.createdAt)).toList();
    final slideDirection = _tabIndex >= _previousTabIndex ? 1.0 : -1.0;

    return Scaffold(
      backgroundColor: p.background,
      body: Stack(
        fit: StackFit.expand,
        children: [
          const SeasonAtmosphereBackdrop(),
          SafeArea(
            bottom: false,
            child: Column(
              children: [
                // Clean Sticky Header with scroll-aware hairline divider
                AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  decoration: BoxDecoration(
                    color: _isScrolled
                        ? p.background.withValues(alpha: 0.92)
                        : SeasonAtmosphereOverlay.scaffoldColor(
                            context,
                            p.background,
                          ),
                    border: Border(
                      bottom: BorderSide(
                        color: _isScrolled ? p.divider : Colors.transparent,
                        width: 1,
                      ),
                    ),
                  ),
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
              child: Column(
                children: [
                  SizedBox(
                    height: 44,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        // Left: Circular Back Button
                        Align(
                          alignment: Alignment.centerLeft,
                          child: PressScale(
                            onTap: () {
                              HapticFeedback.lightImpact();
                              Navigator.of(context).maybePop();
                            },
                            child: Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: p.surface,
                                shape: BoxShape.circle,
                                border: Border.all(color: p.border),
                              ),
                              alignment: Alignment.center,
                              child: Icon(
                                Icons.arrow_back_ios_new_rounded,
                                size: 16,
                                color: p.textPrimary,
                              ),
                            ),
                          ),
                        ),

                        // Center: Title + subtle unread subtitle
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 96),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                l10n.t('Notifications', 'ការជូនដំណឹង'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: AppTextStyles.h2.copyWith(
                                  fontSize: 19,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.35,
                                  color: p.textPrimary,
                                ),
                              ),
                              AnimatedSwitcher(
                                duration: const Duration(milliseconds: 200),
                                child: Text(
                                  notifProvider.unreadCount > 0
                                      ? l10n.t(
                                          '${notifProvider.unreadCount} unread updates',
                                          '${notifProvider.unreadCount} មិនទាន់អាន',
                                        )
                                      : l10n.t('All caught up', 'បានអានទាំងអស់'),
                                  key: ValueKey(
                                    '${notifProvider.unreadCount}_${l10n.isKhmer}',
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: AppTextStyles.caption.copyWith(
                                    fontSize: 11.5,
                                    color: p.textSecondary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                        // Right: Live Alerts Toggle + Mark-All-Read
                        Align(
                          alignment: Alignment.centerRight,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              PressScale(
                                onTap: () {
                                  HapticFeedback.selectionClick();
                                  final next = !alertsEnabled;
                                  prefs?.setJobNotifications(next);
                                  if (next) {
                                    notifProvider.showLiveAlertsEnabledBanner(
                                      isKhmer: l10n.isKhmer,
                                    );
                                  }
                                },
                                child: Tooltip(
                                  message: alertsEnabled
                                      ? l10n.t(
                                          'Mute live alerts',
                                          'ផ្អាកការជូនដំណឹង',
                                        )
                                      : l10n.t(
                                          'Enable live alerts',
                                          'បើកការជូនដំណឹង',
                                        ),
                                  child: Container(
                                    width: 40,
                                    height: 40,
                                    decoration: BoxDecoration(
                                      color: p.surface,
                                      shape: BoxShape.circle,
                                      border: Border.all(color: p.border),
                                    ),
                                    child: Stack(
                                      alignment: Alignment.center,
                                      children: [
                                        Icon(
                                          alertsEnabled
                                              ? Icons
                                                  .notifications_active_outlined
                                              : Icons
                                                  .notifications_off_outlined,
                                          size: 19,
                                          color: alertsEnabled
                                              ? p.accent
                                              : p.textMuted,
                                        ),
                                        Positioned(
                                          top: 9,
                                          right: 9,
                                          child: AnimatedContainer(
                                            duration: const Duration(
                                              milliseconds: 220,
                                            ),
                                            width: 7,
                                            height: 7,
                                            decoration: BoxDecoration(
                                              color: alertsEnabled
                                                  ? AppColors.success
                                                  : p.textMuted
                                                      .withValues(alpha: 0.4),
                                              shape: BoxShape.circle,
                                              border: Border.all(
                                                color: p.surface,
                                                width: 1.2,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              if (notifProvider.hasUnread) ...[
                                const SizedBox(width: 8),
                                PressScale(
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    notifProvider.markAllAsRead();
                                  },
                                  child: Tooltip(
                                    message:
                                        l10n.t('Mark all read', 'អានទាំងអស់'),
                                    child: Container(
                                      width: 40,
                                      height: 40,
                                      decoration: BoxDecoration(
                                        color: p.accentSoft,
                                        shape: BoxShape.circle,
                                      ),
                                      alignment: Alignment.center,
                                      child: Icon(
                                        Icons.done_all_rounded,
                                        size: 19,
                                        color: p.accent,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Full-Width Gliding Segmented Tab Bar
                  NotificationSegmentedTabs(
                    selectedIndex: _tabIndex,
                    tabs: [
                      (label: l10n.t('All', 'ទាំងអស់'), count: allItems.length),
                      (
                        label: l10n.t('Matches', 'សមស្រប'),
                        count: matchItems.length,
                      ),
                      (
                        label: l10n.t('Applied', 'បានដាក់ពាក្យ'),
                        count: applyItems.length,
                      ),
                    ],
                    onChanged: (next) {
                      setState(() {
                        _previousTabIndex = _tabIndex;
                        _tabIndex = next;
                      });
                    },
                  ),
                ],
              ),
            ),

            // Dynamic Directional Feed with Pull-to-Refresh
            Expanded(
              child: RefreshIndicator(
                color: p.accent,
                onRefresh: _onRefresh,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 260),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  transitionBuilder: (child, anim) {
                    return FadeTransition(
                      opacity: anim,
                      child: SlideTransition(
                        position: Tween<Offset>(
                          begin: Offset(0.06 * slideDirection, 0),
                          end: Offset.zero,
                        ).animate(anim),
                        child: child,
                      ),
                    );
                  },
                  child: filtered.isEmpty
                      ? ListView(
                          key: ValueKey('empty_$_tabIndex'),
                          controller: _scrollController,
                          physics: const AlwaysScrollableScrollPhysics(
                            parent: BouncingScrollPhysics(),
                          ),
                          children: [
                            SizedBox(
                              height: MediaQuery.of(context).size.height * 0.56,
                              child: _EmptyNotificationsView(
                                isKhmer: l10n.isKhmer,
                                tabIndex: _tabIndex,
                              ),
                            ),
                          ],
                        )
                      : ListView(
                          key: ValueKey('list_${_tabIndex}_${filtered.length}'),
                          controller: _scrollController,
                          physics: const AlwaysScrollableScrollPhysics(
                            parent: BouncingScrollPhysics(),
                          ),
                          padding: EdgeInsets.fromLTRB(
                            16,
                            6,
                            16,
                            MediaQuery.of(context).padding.bottom + 28,
                          ),
                          children: [
                            if (recentItems.isNotEmpty) ...[
                              _SectionHeader(
                                label: l10n.t('RECENT', 'ថ្មីៗនេះ'),
                              ),
                              ...recentItems.asMap().entries.map((entry) {
                                final item = entry.value;
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: StaggeredEntrance(
                                    index: entry.key,
                                    step: const Duration(milliseconds: 40),
                                    child: NotificationFeedItem(
                                      item: item,
                                      timeLabel: _relativeTime(
                                        item.createdAt,
                                        l10n.isKhmer,
                                      ),
                                      onDelete: () => _handleDelete(
                                        notifProvider,
                                        item,
                                        l10n,
                                      ),
                                      onTap: () => _openNotification(
                                        notifProvider,
                                        item,
                                      ),
                                    ),
                                  ),
                                );
                              }),
                            ],
                            if (earlierItems.isNotEmpty) ...[
                              if (recentItems.isNotEmpty)
                                const SizedBox(height: 8),
                              _SectionHeader(
                                label: l10n.t('EARLIER', 'មុននេះ'),
                              ),
                              ...earlierItems.asMap().entries.map((entry) {
                                final item = entry.value;
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: StaggeredEntrance(
                                    index: recentItems.length + entry.key,
                                    step: const Duration(milliseconds: 40),
                                    child: NotificationFeedItem(
                                      item: item,
                                      timeLabel: _relativeTime(
                                        item.createdAt,
                                        l10n.isKhmer,
                                      ),
                                      onDelete: () => _handleDelete(
                                        notifProvider,
                                        item,
                                        l10n,
                                      ),
                                      onTap: () => _openNotification(
                                        notifProvider,
                                        item,
                                      ),
                                    ),
                                  ),
                                );
                              }),
                            ],
                          ],
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
        ],
      ),
    );
  }

  void _handleDelete(
    NotificationsProvider provider,
    AppNotification item,
    AppStrings l10n,
  ) {
    final originalIndex = provider.items.indexWhere((n) => n.id == item.id);
    provider.deleteNotification(item.id);
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          l10n.t('Notification removed', 'បានលុបការជូនដំណឹង'),
        ),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 3),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        action: SnackBarAction(
          label: l10n.undo,
          onPressed: () => provider.restoreNotification(
            item,
            index: originalIndex < 0 ? 0 : originalIndex,
          ),
        ),
      ),
    );
  }

  void _openNotification(
    NotificationsProvider provider,
    AppNotification item,
  ) {
    HapticFeedback.lightImpact();
    provider.markAsRead(item.id);
    if (item.job != null) {
      Navigator.pushNamed(
        context,
        AppRouter.jobDetail,
        arguments: item.job,
      );
    }
  }
}

class _SectionHeader extends StatelessWidget {
  final String label;

  const _SectionHeader({required this.label});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 10),
      child: Text(
        label,
        style: AppTextStyles.caption.copyWith(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          letterSpacing: 1.0,
          color: p.textMuted,
        ),
      ),
    );
  }
}

class _EmptyNotificationsView extends StatelessWidget {
  final bool isKhmer;
  final int tabIndex;

  const _EmptyNotificationsView({
    required this.isKhmer,
    required this.tabIndex,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final (IconData icon, String title, String subtitle) = switch (tabIndex) {
      1 => (
          Icons.auto_awesome_outlined,
          isKhmer ? 'មិនទាន់មានការងារសមស្របថ្មី' : 'No Match Alerts Yet',
          isKhmer
              ? 'ពេលមានការងារថ្មីដែលសមស្របខ្ពស់នឹងជំនាញអ្នក វានឹងបង្ហាញនៅទីនេះភ្លាមៗ។'
              : 'New high-scoring jobs matching your profile will appear here automatically.',
        ),
      2 => (
          Icons.work_outline_rounded,
          isKhmer ? 'មិនទាន់មានការដាក់ពាក្យទេ' : 'No Applications Yet',
          isKhmer
              ? 'ពេលអ្នកដាក់ពាក្យការងារ ឈ្មោះក្រុមហ៊ុន និងតួនាទីនឹងបង្ហាញនៅទីនេះ។'
              : 'Every job you apply to will appear here with the company name and timestamp.',
        ),
      _ => (
          Icons.notifications_none_rounded,
          isKhmer ? 'មិនទាន់មានការជូនដំណឹងទេ' : 'You’re All Caught Up',
          isKhmer
              ? 'អ្នកនឹងទទួលបានការជូនដំណឹងផ្ទាល់ពេលដាក់ពាក្យ និងពេលមានការងារសមស្របខ្ពស់។'
              : 'Live updates for your job applications and top AI matches will appear here.',
        ),
    };

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 38),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 68,
              height: 68,
              decoration: BoxDecoration(
                color: p.accentSoft,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Icon(icon, size: 30, color: p.accent),
            ),
            const SizedBox(height: 16),
            Text(
              title,
              style: AppTextStyles.h3.copyWith(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: p.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              style: AppTextStyles.caption.copyWith(
                fontSize: 13,
                height: 1.48,
                color: p.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
