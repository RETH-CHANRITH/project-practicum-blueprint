import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/theme/app_theme_colors.dart';
import '../../../data/models/chat_session_model.dart';
import '../../../shared/widgets/press_scale.dart';

/// Smooth, dynamic in-sheet Chat History panel for JobMatch AI Agent.
/// Lets users browse saved conversations, resume any past thread, delete old
/// threads, or start a brand-new chat.
class AiChatHistoryPanel extends StatelessWidget {
  final List<ChatSession> sessions;
  final String activeSessionId;
  final ValueChanged<String> onSelectSession;
  final ValueChanged<String> onDeleteSession;
  final VoidCallback onStartNewChat;
  final VoidCallback onBackToChat;

  const AiChatHistoryPanel({
    super.key,
    required this.sessions,
    required this.activeSessionId,
    required this.onSelectSession,
    required this.onDeleteSession,
    required this.onStartNewChat,
    required this.onBackToChat,
  });

  String _formatWhen(DateTime dt) {
    final now = DateTime.now();
    final diff = now.difference(dt);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24 && now.day == dt.day) {
      return DateFormat('h:mm a').format(dt.toLocal());
    }
    if (diff.inDays < 7) return DateFormat('EEE • h:mm a').format(dt.toLocal());
    return DateFormat('MMM d, yyyy').format(dt.toLocal());
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final l10n = context.l10n;

    return Column(
      children: [
        // Top bar inside history view
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
          child: Row(
            children: [
              PressScale(
                onTap: () {
                  HapticFeedback.selectionClick();
                  onBackToChat();
                },
                pressedScale: 0.94,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: p.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: p.border),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.arrow_back_ios_new_rounded,
                        size: 13,
                        color: p.textPrimary,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        l10n.t('Back', 'ត្រឡប់'),
                        style: AppTextStyles.bodySmall.copyWith(
                          fontSize: 12.2,
                          fontWeight: FontWeight.w700,
                          color: p.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  l10n.t(
                    'Chat History (${sessions.length})',
                    'ប្រវត្តិជជែក (${sessions.length})',
                  ),
                  style: AppTextStyles.bodyMedium.copyWith(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: p.textPrimary,
                  ),
                ),
              ),
              PressScale(
                onTap: () {
                  HapticFeedback.lightImpact();
                  onStartNewChat();
                },
                pressedScale: 0.94,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 6.5,
                  ),
                  decoration: BoxDecoration(
                    color: p.accent,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.add_rounded,
                        size: 15,
                        color: Colors.white,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        l10n.t('New Chat', 'ជជែកថ្មី'),
                        style: AppTextStyles.bodySmall.copyWith(
                          fontSize: 12.2,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: sessions.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 56,
                          height: 56,
                          decoration: BoxDecoration(
                            color: p.accentSoft,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.history_rounded,
                            size: 28,
                            color: p.accent,
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          l10n.t('No Chat History Yet', 'មិនទាន់មានប្រវត្តិជជែកទេ'),
                          style: AppTextStyles.h3.copyWith(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800,
                            color: p.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          l10n.t(
                            'Your conversations with JobMatch AI will be saved here automatically.',
                            'ការជជែករបស់អ្នកជាមួយ JobMatch AI នឹងត្រូវរក្សាទុកទីនេះដោយស្វ័យប្រវត្តិ។',
                          ),
                          textAlign: TextAlign.center,
                          style: AppTextStyles.bodySmall.copyWith(
                            fontSize: 13,
                            height: 1.45,
                            color: p.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.separated(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
                  itemCount: sessions.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final session = sessions[index];
                    final isCurrent = session.id == activeSessionId;
                    return TweenAnimationBuilder<double>(
                      key: ValueKey<String>('hist_${session.id}'),
                      tween: Tween<double>(begin: 0.0, end: 1.0),
                      duration: Duration(milliseconds: 220 + (index.clamp(0, 6) * 45)),
                      curve: Curves.easeOutCubic,
                      builder: (context, t, child) => Opacity(
                        opacity: t,
                        child: Transform.translate(
                          offset: Offset((1 - t) * 18, 0),
                          child: child,
                        ),
                      ),
                      child: PressScale(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          onSelectSession(session.id);
                        },
                        pressedScale: 0.98,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
                          decoration: BoxDecoration(
                            color: isCurrent
                                ? p.accent.withValues(alpha: p.isDark ? 0.16 : 0.08)
                                : p.surface,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: isCurrent
                                  ? p.accent.withValues(alpha: 0.45)
                                  : p.border,
                              width: isCurrent ? 1.3 : 1,
                            ),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                width: 34,
                                height: 34,
                                margin: const EdgeInsets.only(top: 2),
                                decoration: BoxDecoration(
                                  color: isCurrent
                                      ? p.accent
                                      : p.surfaceSubtle,
                                  borderRadius: BorderRadius.circular(11),
                                ),
                                child: Icon(
                                  Icons.chat_bubble_outline_rounded,
                                  size: 16,
                                  color: isCurrent
                                      ? Colors.white
                                      : p.textSecondary,
                                ),
                              ),
                              const SizedBox(width: 11),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            session.title,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: AppTextStyles.bodyMedium.copyWith(
                                              fontSize: 13.8,
                                              fontWeight: FontWeight.w700,
                                              color: p.textPrimary,
                                            ),
                                          ),
                                        ),
                                        if (isCurrent) ...[
                                          const SizedBox(width: 6),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 7,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: p.accent,
                                              borderRadius: BorderRadius.circular(999),
                                            ),
                                            child: Text(
                                              l10n.t('Active', 'កំពុងប្រើ'),
                                              style: AppTextStyles.caption.copyWith(
                                                fontSize: 10,
                                                fontWeight: FontWeight.w700,
                                                color: Colors.white,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      session.lastPreview,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTextStyles.bodySmall.copyWith(
                                        fontSize: 12.2,
                                        height: 1.38,
                                        color: p.textSecondary,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      '${_formatWhen(session.updatedAt)} · ${session.userMessageCount} ${session.userMessageCount == 1 ? 'prompt' : 'prompts'}',
                                      style: AppTextStyles.caption.copyWith(
                                        fontSize: 11,
                                        color: p.textMuted,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                tooltip: l10n.t('Delete chat', 'លុបការជជែក'),
                                icon: Icon(
                                  Icons.delete_outline_rounded,
                                  size: 18,
                                  color: p.textMuted,
                                ),
                                onPressed: () {
                                  HapticFeedback.lightImpact();
                                  onDeleteSession(session.id);
                                },
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
