import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../app/app_router.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/theme/app_theme_colors.dart';
import '../../../data/models/apply_history_item.dart';
import '../../../data/models/chat_message_model.dart';
import '../../../data/models/job_model.dart';
import '../../../data/services/secure_storage_service.dart';
import '../../../shared/widgets/job_card.dart';
import '../../../shared/widgets/press_scale.dart';
import '../../../shared/widgets/season_atmosphere_overlay.dart';
import '../../../shared/widgets/snow_cap_overlay.dart';
import '../../auth/providers/auth_provider.dart';
import '../../bookmarks/providers/bookmarks_provider.dart';
import '../../jobs/screens/job_detail_screen.dart';
import '../../profile/providers/apply_history_provider.dart';
import '../providers/ai_chat_provider.dart';
import '../providers/matching_provider.dart';
import 'ai_chat_history_panel.dart';
import 'ai_robot_avatar.dart';
import 'ai_typing_bubble.dart';
import 'streaming_ai_message.dart';

/// Interactive bilingual AI Career Agent modal sheet powered by EP-21 POST /api/v1/chat.
class AiCareerChatSheet extends StatefulWidget {
  final JobModel? focusJob;
  final String? initialPrompt;

  const AiCareerChatSheet({
    super.key,
    this.focusJob,
    this.initialPrompt,
  });

  static Future<void> show(
    BuildContext context, {
    JobModel? focusJob,
    String? initialPrompt,
    Offset? originGlobalCenter,
  }) {
    final screen = MediaQuery.of(context).size;
    final origin = originGlobalCenter ??
        Offset(screen.width - 45, screen.height - 150);

    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'AI Career Chat',
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 420),
      pageBuilder: (dialogContext, _, _) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 24, 12, 12),
            child: Material(
              color: Colors.transparent,
              child: AiCareerChatSheet(
                focusJob: focusJob,
                initialPrompt: initialPrompt,
              ),
            ),
          ),
        );
      },
      transitionBuilder: (context, animation, secondaryAnimation, child) {
        final t = CurvedAnimation(
          parent: animation,
          curve: const Cubic(0.20, 1.0, 0.32, 1.0),
          reverseCurve: const Cubic(0.42, 0.0, 0.20, 1.0),
        );

        final targetCenter = Offset(screen.width / 2, screen.height / 2 + 12);
        final startOffset = origin - targetCenter;

        return AnimatedBuilder(
          animation: t,
          child: RepaintBoundary(child: child),
          builder: (context, cachedChild) {
            final v = t.value.clamp(0.0, 1.0);
            final dx = startOffset.dx * (1.0 - v);
            final dy = startOffset.dy * (1.0 - v);
            final scale = 0.14 + (0.86 * v);
            final opacity = (v * 1.45).clamp(0.0, 1.0);
            final radius = lerpDouble(120.0, 28.0, v)!;

            return Stack(
              children: [
                Positioned.fill(
                  child: GestureDetector(
                    onTap: () => Navigator.of(context).maybePop(),
                    child: Container(
                      color: const Color(0xFF0F172A)
                          .withValues(alpha: 0.42 * v),
                    ),
                  ),
                ),
                Transform.translate(
                  offset: Offset(dx, dy),
                  child: Transform.scale(
                    scale: scale,
                    alignment: Alignment.center,
                    child: Opacity(
                      opacity: opacity,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(radius),
                        child: cachedChild,
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  State<AiCareerChatSheet> createState() => _AiCareerChatSheetState();
}

class _AiCareerChatSheetState extends State<AiCareerChatSheet> {
  final TextEditingController _inputController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final SecureStorageService _secureStorage = SecureStorageService();
  final Set<DateTime> _finishedMessages = <DateTime>{};
  bool _showHistory = false;

  int? _currentUserId() {
    try {
      final auth = context.read<AuthProvider>();
      final uid = auth.currentUser?.id;
      if (uid != null && uid > 0) return uid;
      final pid = auth.currentProfile?.userId;
      return (pid != null && pid > 0) ? pid : null;
    } catch (_) {
      return null;
    }
  }

  @override
  void initState() {
    super.initState();
    // Mark pre-existing conversation messages as already revealed so only
    // newly received AI replies stream dynamically.
    final chatProvider = context.read<AiChatProvider>();
    for (final m in chatProvider.messages) {
      _finishedMessages.add(m.timestamp);
    }
    final uid = _currentUserId();
    chatProvider.loadForUser(uid);
    if (uid != null) {
      try {
        context.read<ApplyHistoryProvider>().loadForUser(uid);
      } catch (_) {}
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _scrollToBottom(jump: true);
      if (widget.initialPrompt != null &&
          widget.initialPrompt!.trim().isNotEmpty) {
        _send(widget.initialPrompt!);
      }
    });
  }

  Future<void> _handleNewChat() async {
    final chatProvider = context.read<AiChatProvider>();
    if (chatProvider.isSending) return;
    HapticFeedback.lightImpact();
    await chatProvider.startNewChat(userId: _currentUserId());
    if (!mounted) return;
    for (final m in chatProvider.messages) {
      _finishedMessages.add(m.timestamp);
    }
    setState(() => _showHistory = false);
    _scrollToBottom(jump: true);
  }

  Future<void> _handleSelectSession(String sessionId) async {
    final chatProvider = context.read<AiChatProvider>();
    if (chatProvider.isSending) return;
    await chatProvider.openSession(sessionId, userId: _currentUserId());
    if (!mounted) return;
    for (final m in chatProvider.messages) {
      _finishedMessages.add(m.timestamp);
    }
    setState(() => _showHistory = false);
    _scrollToBottom(jump: true);
  }

  @override
  void dispose() {
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _send(String text) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return;

    final chatProvider = context.read<AiChatProvider>();
    if (chatProvider.isSending) return;

    HapticFeedback.lightImpact();
    final recs = context.read<MatchingProvider>().recommendations;
    final userId = _currentUserId();
    List<ApplyHistoryItem> appliedJobs = const [];
    try {
      appliedJobs = context.read<ApplyHistoryProvider>().items;
    } catch (_) {}
    String? bio;
    if (userId != null) {
      try {
        bio = await _secureStorage.getBio(userId);
      } catch (_) {}
    }
    _inputController.clear();
    _scrollToBottom();

    await chatProvider.sendMessage(
      text: trimmed,
      userId: userId,
      focusJob: widget.focusJob,
      availableRecommendations: recs,
      appliedJobs: appliedJobs,
      bio: bio,
    );
    if (mounted) {
      HapticFeedback.selectionClick();
      _scrollToBottom();
    }
  }

  void _scrollToBottom({bool jump = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      final maxExtent = _scrollController.position.maxScrollExtent;
      if (jump) {
        _scrollController.jumpTo(maxExtent);
      } else {
        _scrollController.animateTo(
          maxExtent,
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  void _followStreamScroll() {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    // Only auto-follow if the user is already near the bottom (don't fight manual scroll-up)
    if (pos.maxScrollExtent - pos.pixels < 180) {
      _scrollController.animateTo(
        pos.maxScrollExtent,
        duration: const Duration(milliseconds: 120),
        curve: Curves.easeOut,
      );
    }
  }

  List<String> get _suggestions {
    if (widget.focusJob != null) {
      return const [
        'Why does this job fit me?',
        'What skills am I missing?',
        'Interview tips for this role',
      ];
    }
    bool hasApplied = false;
    try {
      hasApplied = context.watch<ApplyHistoryProvider>().items.isNotEmpty;
    } catch (_) {}
    return [
      if (hasApplied) 'Prepare interview for my applied job',
      'Which job fits me best?',
      'What skills should I learn next?',
      'ជួយណែនាំការងារសមនឹងខ្ញុំ',
    ];
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final chatProvider = context.watch<AiChatProvider>();
    final bookmarks = context.watch<BookmarksProvider>();
    final messages = chatProvider.messages;
    final isSending = chatProvider.isSending;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Container(
        decoration: BoxDecoration(
          color: p.background,
          borderRadius: BorderRadius.circular(28),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: p.isDark ? 0.45 : 0.22),
              blurRadius: 30,
              offset: const Offset(0, 14),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: Stack(
            children: [
              const SeasonAtmosphereBackdrop(),
              Column(
          children: [
            // Drag handle + Header
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: p.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 12, 12),
              child: Row(
                children: [
                  Container(
                    width: 46,
                    height: 50,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: p.surfaceSubtle,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: p.border),
                    ),
                    child: AiRobotAvatar(
                      size: 38,
                      emotion: isSending
                          ? AiRobotEmotion.thinking
                          : AiRobotEmotion.happy,
                      showThinkingDots: true,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.l10n.t('JobMatch AI Agent', 'ជំនួយការការងារ AI'),
                          style: AppTextStyles.h3.copyWith(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w800,
                            color: p.textPrimary,
                          ),
                        ),
                        Text(
                          widget.focusJob != null
                              ? widget.focusJob!.title
                              : context.l10n.t(
                                  'Bilingual Khmer & English Career Coach',
                                  'ជំនួយការប្រឹក្សាការងារ ខ្មែរ និងអង់គ្លេស',
                                ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTextStyles.bodySmall.copyWith(
                            fontSize: 12,
                            color: p.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  // Chat History toggle button (clean icon, no count badge)
                  _HeaderActionButton(
                    icon: Icons.history_rounded,
                    tooltip: context.l10n.t('Chat History', 'ប្រវត្តិជជែក'),
                    isActive: _showHistory,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _showHistory = !_showHistory);
                    },
                  ),
                  const SizedBox(width: 6),
                  // New Chat button
                  _HeaderActionButton(
                    icon: Icons.edit_square,
                    tooltip: context.l10n.t('New Chat', 'ជជែកថ្មី'),
                    onTap: _handleNewChat,
                  ),
                  const SizedBox(width: 4),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: Icon(
                      Icons.close_rounded,
                      color: p.textSecondary,
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            Divider(height: 1, color: p.divider),

            // Smooth horizontal slide + fade between Active Chat & Chat History
            Expanded(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 280),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                transitionBuilder: (child, anim) {
                  final isHistoryChild =
                      child.key == const ValueKey('history_view');
                  final beginOffset = isHistoryChild
                      ? const Offset(0.10, 0)
                      : const Offset(-0.10, 0);
                  return FadeTransition(
                    opacity: anim,
                    child: SlideTransition(
                      position: Tween<Offset>(
                        begin: beginOffset,
                        end: Offset.zero,
                      ).animate(anim),
                      child: child,
                    ),
                  );
                },
                child: _showHistory
                    ? AiChatHistoryPanel(
                        key: const ValueKey('history_view'),
                        sessions: chatProvider.sessions,
                        activeSessionId: chatProvider.activeSessionId,
                        onSelectSession: _handleSelectSession,
                        onDeleteSession: (id) async {
                          await chatProvider.deleteSession(
                            id,
                            userId: _currentUserId(),
                          );
                          if (!mounted) return;
                          for (final m in chatProvider.messages) {
                            _finishedMessages.add(m.timestamp);
                          }
                        },
                        onStartNewChat: _handleNewChat,
                        onBackToChat: () => setState(() => _showHistory = false),
                      )
                    : Column(
                        key: ValueKey('chat_view_${chatProvider.activeSessionId}'),
                        children: [
                          // Messages list
                          Expanded(
                            child: ListView.builder(
                              controller: _scrollController,
                              physics: const BouncingScrollPhysics(),
                              padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                              itemCount: messages.length + (isSending ? 1 : 0),
                              itemBuilder: (context, index) {
                                if (index >= messages.length) {
                                  return const AiTypingBubble();
                                }
                                final msg = messages[index];
                                final shouldAnimate = !msg.isUser &&
                                    index == messages.length - 1 &&
                                    !_finishedMessages.contains(msg.timestamp);
                                final isRevealed = msg.isUser ||
                                    !shouldAnimate ||
                                    _finishedMessages.contains(msg.timestamp);
                                return _ChatBubble(
                                  key: ValueKey<String>(
                                    '${msg.role}_${msg.timestamp.microsecondsSinceEpoch}',
                                  ),
                                  message: msg,
                                  animateText: shouldAnimate,
                                  showJobCards: isRevealed,
                                  onStreamTick: _followStreamScroll,
                                  onStreamDone: () {
                                    if (!mounted) return;
                                    if (_finishedMessages.add(msg.timestamp)) {
                                      setState(() {});
                                      _scrollToBottom();
                                    }
                                  },
                                  isBookmarked: bookmarks.isBookmarked,
                                  onBookmarkToggle: bookmarks.toggleBookmark,
                                  onOpenJob: (job, missingSkills) {
                                    Navigator.of(context).pushNamed(
                                      AppRouter.jobDetail,
                                      arguments: JobDetailArgs(
                                        job: job,
                                        missingSkills: missingSkills,
                                      ),
                                    );
                                  },
                                );
                              },
                            ),
                          ),

                          // Quick suggestion chips (smooth expand/collapse)
                          AnimatedSize(
                            duration: const Duration(milliseconds: 220),
                            curve: Curves.easeOutCubic,
                            clipBehavior: Clip.none,
                            child: AnimatedOpacity(
                              opacity: isSending ? 0.0 : 1.0,
                              duration: const Duration(milliseconds: 180),
                              child: isSending
                                  ? const SizedBox.shrink()
                                  : Padding(
                                      padding: const EdgeInsets.only(top: 6),
                                      child: SizedBox(
                                        height: 36,
                                        child: ListView.separated(
                                          clipBehavior: Clip.none,
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 16,
                                          ),
                                        scrollDirection: Axis.horizontal,
                                        physics: const BouncingScrollPhysics(),
                                        itemCount: _suggestions.length,
                                        separatorBuilder: (_, _) =>
                                            const SizedBox(width: 8),
                                        itemBuilder: (context, index) {
                                          final s = _suggestions[index];
                                          return PressScale(
                                            onTap: () => _send(s),
                                            pressedScale: 0.95,
                                            child: SnowCapOverlay(
                                              borderRadius: 18,
                                              thickness: 3.2,
                                              horizontalInset: 10,
                                              seed: 113 + index * 5,
                                              child: Container(
                                              padding: const EdgeInsets.symmetric(
                                                horizontal: 13,
                                              ),
                                              alignment: Alignment.center,
                                              decoration: BoxDecoration(
                                                color: p.surface,
                                                borderRadius:
                                                    BorderRadius.circular(18),
                                                border:
                                                    Border.all(color: p.border),
                                              ),
                                              child: Text(
                                                s,
                                                style: AppTextStyles.bodySmall
                                                    .copyWith(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w600,
                                                  color: p.accent,
                                                ),
                                              ),
                                            ),
                                            ),
                                          );
                                        },
                                      ),
                                    ),
                                    ),
                            ),
                          ),

                          // Input bar
                          SafeArea(
                            top: false,
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: SnowCapOverlay(
                                      borderRadius: 22,
                                      thickness: 5.0,
                                      horizontalInset: 14,
                                      seed: 101,
                                      child: Container(
                                      decoration: BoxDecoration(
                                        color: p.surface,
                                        borderRadius: BorderRadius.circular(22),
                                        border: Border.all(color: p.border),
                                      ),
                                      child: TextField(
                                        controller: _inputController,
                                        textInputAction: TextInputAction.send,
                                        onSubmitted: _send,
                                        minLines: 1,
                                        maxLines: 3,
                                        style: AppTextStyles.body.copyWith(
                                          fontSize: 14,
                                          color: p.textPrimary,
                                        ),
                                        decoration: InputDecoration(
                                          hintText: context.l10n.askAiHint,
                                          hintStyle: AppTextStyles.body.copyWith(
                                            fontSize: 14,
                                            color: p.textMuted,
                                          ),
                                          filled: false,
                                          border: InputBorder.none,
                                          enabledBorder: InputBorder.none,
                                          focusedBorder: InputBorder.none,
                                          contentPadding:
                                              const EdgeInsets.symmetric(
                                            horizontal: 16,
                                            vertical: 11,
                                          ),
                                        ),
                                      ),
                                    ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  PressScale(
                                    onTap: () => _send(_inputController.text),
                                    pressedScale: 0.92,
                                    child: AnimatedContainer(
                                      duration:
                                          const Duration(milliseconds: 220),
                                      curve: Curves.easeOutCubic,
                                      width: 44,
                                      height: 44,
                                      decoration: BoxDecoration(
                                        color:
                                            isSending ? p.textMuted : p.accent,
                                        shape: BoxShape.circle,
                                      ),
                                      child: AnimatedSwitcher(
                                        duration:
                                            const Duration(milliseconds: 200),
                                        child: isSending
                                            ? const SizedBox(
                                                key: ValueKey('sending'),
                                                width: 18,
                                                height: 18,
                                                child:
                                                    CircularProgressIndicator(
                                                  strokeWidth: 2.2,
                                                  color: Colors.white,
                                                ),
                                              )
                                            : const Icon(
                                                Icons.send_rounded,
                                                key: ValueKey('idle'),
                                                color: Colors.white,
                                                size: 19,
                                              ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
              ),
            ),
          ],
        ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeaderActionButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final bool isActive;

  const _HeaderActionButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.isActive = false,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Tooltip(
      message: tooltip,
      child: PressScale(
        onTap: onTap,
        pressedScale: 0.90,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: isActive ? p.accent : p.surfaceSubtle,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(
              color: isActive ? p.accent : p.border,
            ),
          ),
          child: Icon(
            icon,
            size: 17,
            color: isActive ? Colors.white : p.textPrimary,
          ),
        ),
      ),
    );
  }
}

class _ChatBubble extends StatelessWidget {
  final ChatMessage message;
  final bool animateText;
  final bool showJobCards;
  final VoidCallback? onStreamTick;
  final VoidCallback? onStreamDone;
  final bool Function(int jobId) isBookmarked;
  final void Function(JobModel job) onBookmarkToggle;
  final void Function(JobModel job, List<String> missingSkills) onOpenJob;

  const _ChatBubble({
    super.key,
    required this.message,
    required this.animateText,
    required this.showJobCards,
    this.onStreamTick,
    this.onStreamDone,
    required this.isBookmarked,
    required this.onBookmarkToggle,
    required this.onOpenJob,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final isUser = message.isUser;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
      builder: (context, t, child) {
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(isUser ? (1 - t) * 18 : -(1 - t) * 18, (1 - t) * 8),
            child: child,
          ),
        );
      },
      child: Column(
        crossAxisAlignment:
            isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          Align(
            alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
            child: AnimatedSize(
              duration: const Duration(milliseconds: 140),
              curve: Curves.easeOut,
              alignment: Alignment.topLeft,
              child: Container(
                margin: const EdgeInsets.only(bottom: 10),
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.of(context).size.width * 0.82,
                ),
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                decoration: BoxDecoration(
                  color: isUser ? p.accent : p.surface,
                  borderRadius: BorderRadius.only(
                    topLeft: const Radius.circular(18),
                    topRight: const Radius.circular(18),
                    bottomLeft: Radius.circular(isUser ? 18 : 6),
                    bottomRight: Radius.circular(isUser ? 6 : 18),
                  ),
                  border: isUser ? null : Border.all(color: p.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (!isUser && message.source != null) ...[
                      _AiSourceBadge(
                        source: message.source!,
                        model: message.model,
                      ),
                      const SizedBox(height: 8),
                    ],
                    if (isUser)
                      Text(
                        message.text,
                        style: AppTextStyles.body.copyWith(
                          fontSize: 13.8,
                          height: 1.44,
                          color: Colors.white,
                        ),
                      )
                    else
                      StreamingAiMessage(
                        text: message.text,
                        animate: animateText,
                        onTick: onStreamTick,
                        onCompleted: onStreamDone,
                      ),
                  ],
                ),
              ),
            ),
          ),
          if (!isUser && showJobCards && message.recommendedJobs.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Column(
                children: message.recommendedJobs.asMap().entries.map((entry) {
                  final idx = entry.key;
                  final rec = entry.value;
                  return TweenAnimationBuilder<double>(
                    key: ValueKey<String>('card_${rec.job.id}_$idx'),
                    tween: Tween<double>(begin: 0.0, end: 1.0),
                    duration: Duration(milliseconds: 280 + idx * 90),
                    curve: Curves.easeOutCubic,
                    builder: (context, t, child) => Opacity(
                      opacity: t,
                      child: Transform.translate(
                        offset: Offset(0, (1 - t) * 14),
                        child: child,
                      ),
                    ),
                    child: JobCard(
                      job: rec.job,
                      matchScore: rec.matchScore,
                      matchedSkills: rec.matchedSkills,
                      missingSkills: rec.missingSkills,
                      isBookmarked: isBookmarked(rec.job.id),
                      onTap: () => onOpenJob(rec.job, rec.missingSkills),
                      onBookmarkToggle: () => onBookmarkToggle(rec.job),
                    ),
                  );
                }).toList(),
              ),
            ),
        ],
      ),
    );
  }
}

class _AiSourceBadge extends StatelessWidget {
  final String source;
  final String? model;

  const _AiSourceBadge({required this.source, this.model});

  String _resolveLabel() {
    final src = source.toLowerCase();
    final m = (model ?? '').toLowerCase();
    if (src == 'rag_llm') {
      if (m.contains('qwen3.8')) return 'Qwen 3.8 AI';
      if (m.contains('qwen')) return 'Qwen 3 AI';
      if (m.contains('gemma')) return 'Gemma AI';
      if (m.contains('gpt')) return 'GPT OSS AI';
      return 'JobMatch RAG AI';
    }
    if (src == 'gemini') return 'Gemini AI';
    return 'MiniLM AI (Offline)';
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final src = source.toLowerCase();
    final isCloudAi = src == 'gemini' || src == 'rag_llm';
    final bg = isCloudAi
        ? p.accentSoft
        : (p.isDark ? const Color(0xFF0E2A22) : const Color(0xFFECFDF5));
    final fg = isCloudAi
        ? p.accent
        : (p.isDark ? const Color(0xFF34D399) : const Color(0xFF059669));
    final label = _resolveLabel();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isCloudAi ? Icons.auto_awesome_rounded : Icons.memory_rounded,
            size: 12,
            color: fg,
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: AppTextStyles.bodySmall.copyWith(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}
