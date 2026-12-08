import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../app/app_router.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/theme/app_theme_colors.dart';
import '../../../data/models/chat_message_model.dart';
import '../../../data/models/job_model.dart';
import '../../../shared/widgets/job_card.dart';
import '../../../shared/widgets/press_scale.dart';
import '../../bookmarks/providers/bookmarks_provider.dart';
import '../../jobs/screens/job_detail_screen.dart';
import '../providers/ai_chat_provider.dart';
import '../providers/matching_provider.dart';
import 'ai_robot_avatar.dart';
import 'formatted_ai_message.dart';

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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _scrollToBottom(jump: true);
      if (widget.initialPrompt != null &&
          widget.initialPrompt!.trim().isNotEmpty) {
        _send(widget.initialPrompt!);
      }
    });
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

    final recs = context.read<MatchingProvider>().recommendations;
    _inputController.clear();
    _scrollToBottom();

    await chatProvider.sendMessage(
      text: trimmed,
      focusJob: widget.focusJob,
      availableRecommendations: recs,
    );
    if (mounted) _scrollToBottom();
  }

  void _scrollToBottom({bool jump = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      final target = _scrollController.position.maxScrollExtent + 160;
      if (jump) {
        _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
      } else {
        _scrollController.animateTo(
          target,
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  List<String> get _suggestions => widget.focusJob != null
      ? [
          'Why does this job fit me?',
          'What skills am I missing?',
          'Interview tips for this role',
        ]
      : [
          'Which job fits me best?',
          'What skills should I learn next?',
          'ជួយណែនាំការងារសមនឹងខ្ញុំ',
        ];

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
        child: Column(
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
                  IconButton(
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

            // Messages list
            Expanded(
              child: ListView.builder(
                controller: _scrollController,
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                itemCount: messages.length + (isSending ? 1 : 0),
                itemBuilder: (context, index) {
                  if (index >= messages.length) {
                    return const _TypingBubble();
                  }
                  final msg = messages[index];
                  return _ChatBubble(
                    message: msg,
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

            // Quick suggestion chips
            if (!isSending)
              SizedBox(
                height: 36,
                child: ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  itemCount: _suggestions.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (context, index) {
                    final s = _suggestions[index];
                    return PressScale(
                      onTap: () => _send(s),
                      pressedScale: 0.95,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 13),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: p.surface,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: p.border),
                        ),
                        child: Text(
                          s,
                          style: AppTextStyles.bodySmall.copyWith(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: p.accent,
                          ),
                        ),
                      ),
                    );
                  },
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
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 11,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    PressScale(
                      onTap: () => _send(_inputController.text),
                      pressedScale: 0.92,
                      child: Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: isSending ? p.textMuted : p.accent,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.send_rounded,
                          color: Colors.white,
                          size: 19,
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
    );
  }
}

class _ChatBubble extends StatelessWidget {
  final ChatMessage message;
  final bool Function(int jobId) isBookmarked;
  final void Function(JobModel job) onBookmarkToggle;
  final void Function(JobModel job, List<String> missingSkills) onOpenJob;

  const _ChatBubble({
    required this.message,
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
            child: Container(
              margin: const EdgeInsets.only(bottom: 10),
              constraints: BoxConstraints(
                maxWidth: MediaQuery.of(context).size.width * 0.80,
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
                    _AiSourceBadge(source: message.source!),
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
                    FormattedAiMessage(text: message.text),
                ],
              ),
            ),
          ),
          if (!isUser && message.recommendedJobs.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Column(
                children: message.recommendedJobs.map((rec) {
                  return JobCard(
                    job: rec.job,
                    matchScore: rec.matchScore,
                    matchedSkills: rec.matchedSkills,
                    missingSkills: rec.missingSkills,
                    isBookmarked: isBookmarked(rec.job.id),
                    onTap: () => onOpenJob(rec.job, rec.missingSkills),
                    onBookmarkToggle: () => onBookmarkToggle(rec.job),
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

  const _AiSourceBadge({required this.source});

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final isGemini = source == 'gemini';
    final bg = isGemini
        ? p.accentSoft
        : (p.isDark ? const Color(0xFF0E2A22) : const Color(0xFFECFDF5));
    final fg = isGemini
        ? p.accent
        : (p.isDark ? const Color(0xFF34D399) : const Color(0xFF059669));
    final label = isGemini ? 'Gemini AI' : 'MiniLM AI (Offline)';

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
            isGemini ? Icons.auto_awesome_rounded : Icons.memory_rounded,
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

class _TypingBubble extends StatelessWidget {
  const _TypingBubble();

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: p.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 14,
              height: 14,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: p.accent,
              ),
            ),
            const SizedBox(width: 10),
            Text(
              context.l10n.aiThinking,
              style: AppTextStyles.bodySmall.copyWith(
                fontSize: 12.5,
                color: p.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
