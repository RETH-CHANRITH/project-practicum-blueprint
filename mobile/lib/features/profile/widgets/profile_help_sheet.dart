import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_text_styles.dart';
import 'profile_floating_card.dart';

/// Refined iOS-native Help Center sheet with smooth expandable FAQ rows.
class ProfileHelpSheet extends StatefulWidget {
  const ProfileHelpSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showProfileFloatingCard<void>(
      context: context,
      barrierLabel: 'Help Center',
      builder: (_) => const ProfileHelpSheet(),
    );
  }

  @override
  State<ProfileHelpSheet> createState() => _ProfileHelpSheetState();
}

class _ProfileHelpSheetState extends State<ProfileHelpSheet> {
  int _expandedIndex = 0;

  static const List<({String q, String a, String qKm, String aKm})> _faqs = [
    (
      q: 'How is my AI Match Score calculated?',
      a: 'JobMatch combines 70% verified Required Skill Coverage with 30% multilingual MiniLM semantic similarity. Only jobs that genuinely match your skills appear in AI Recommendations.',
      qKm: 'តើពិន្ទុសមស្រប AI គណនាដោយរបៀបណា?',
      aKm: 'JobMatch រួមបញ្ចូលជំនាញពិតប្រាកដ 70% និងការវិភាគភាសា MiniLM 30% ដើម្បីបង្ហាញតែការងារដែលសមស្របនឹងជំនាញរបស់អ្នកពិតប្រាកដ។',
    ),
    (
      q: 'Where do the job listings come from?',
      a: 'Vacancies are aggregated, cleaned, and deduplicated automatically from Cambodian Telegram job channels, BongThom, JobNet, Khmer24, and LinkedIn.',
      qKm: 'តើការងារទាំងអស់បានមកពីប្រភពណាខ្លះ?',
      aKm: 'ការងារត្រូវបានប្រមូល សម្អាត និងលុបការស្ទួនដោយស្វ័យប្រវត្តិពី Telegram, BongThom, JobNet, Khmer24 និង LinkedIn។',
    ),
    (
      q: 'How do I get better recommendations?',
      a: 'Keep your skills, preferred role, and experience level updated in My Skills & Role. Every update refreshes your AI Matches and Career Agent in real time.',
      qKm: 'តើធ្វើដូចម្តេចដើម្បីទទួលបានការណែនាំកាន់តែប្រសើរ?',
      aKm: 'សូមធ្វើបច្ចុប្បន្នភាពជំនាញ តួនាទី និងកម្រិតបទពិសោធន៍ក្នុង «ជំនាញ និងតួនាទី» ដើម្បីឱ្យ AI ធ្វើបច្ចុប្បន្នភាពភ្លាមៗ។',
    ),
    (
      q: 'How does Apply History work?',
      a: 'After opening an external job link with Apply Now, JobMatch asks if you actually applied when you return. Only confirmed applications are saved with date & time.',
      qKm: 'តើប្រវត្តិការដាក់ពាក្យដំណើរការយ៉ាងដូចម្តេច?',
      aKm: 'ក្រោយបើកតំណដាក់ពាក្យខាងក្រៅ រួចត្រឡប់ចូល App វិញ ប្រព័ន្ធនឹងសួរបញ្ជាក់ថាអ្នកបានដាក់ពាក្យឬគ្រាន់តែមើល ដើម្បីកត់ត្រាតែការងារដែលបានដាក់ពាក្យពិត។',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final sheetBg = isDark ? const Color(0xFF0E1626) : const Color(0xFFF3F5F9);
    final cardBg = isDark ? const Color(0xFF172236) : Colors.white;
    final primaryText = isDark
        ? const Color(0xFFF1F5F9)
        : const Color(0xFF0F172A);
    final secondaryText = isDark
        ? const Color(0xFF94A3B8)
        : const Color(0xFF64748B);
    final dividerColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : Colors.black.withValues(alpha: 0.06);
    final accent = Theme.of(context).colorScheme.primary;
    final bottomInset = MediaQuery.of(context).padding.bottom;

    return Container(
      decoration: BoxDecoration(
        color: sheetBg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
      ),
      padding: EdgeInsets.fromLTRB(20, 10, 20, bottomInset + 22),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 36,
            height: 4.5,
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.20)
                  : Colors.black.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 36,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Text(
                  context.l10n.helpCenter,
                  style: AppTextStyles.bodyMedium.copyWith(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                    color: primaryText,
                  ),
                ),
                Positioned(
                  right: 0,
                  child: GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 6,
                      ),
                      child: Text(
                        context.l10n.t('Done', 'រួចរាល់'),
                        style: AppTextStyles.bodyMedium.copyWith(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: accent,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: Container(
              color: cardBg,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: List.generate(_faqs.length, (i) {
                  final item = _faqs[i];
                  final expanded = _expandedIndex == i;
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Material(
                        color: Colors.transparent,
                        child: InkWell(
                          onTap: () {
                            HapticFeedback.selectionClick();
                            setState(() {
                              _expandedIndex = expanded ? -1 : i;
                            });
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 14,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        context.l10n.isKhmer
                                            ? item.qKm
                                            : item.q,
                                        style: AppTextStyles.bodyMedium
                                            .copyWith(
                                              fontSize: 14.5,
                                              fontWeight: FontWeight.w600,
                                              color: primaryText,
                                            ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    AnimatedRotation(
                                      turns: expanded ? 0.5 : 0.0,
                                      duration: const Duration(
                                        milliseconds: 220,
                                      ),
                                      child: Icon(
                                        Icons.keyboard_arrow_down_rounded,
                                        size: 20,
                                        color: expanded
                                            ? accent
                                            : secondaryText,
                                      ),
                                    ),
                                  ],
                                ),
                                AnimatedCrossFade(
                                  firstChild: const SizedBox.shrink(),
                                  secondChild: Padding(
                                    padding: const EdgeInsets.only(top: 8),
                                    child: Text(
                                      context.l10n.isKhmer ? item.aKm : item.a,
                                      style: AppTextStyles.caption.copyWith(
                                        fontSize: 13,
                                        color: secondaryText,
                                        height: 1.45,
                                      ),
                                    ),
                                  ),
                                  crossFadeState: expanded
                                      ? CrossFadeState.showSecond
                                      : CrossFadeState.showFirst,
                                  duration: const Duration(milliseconds: 220),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      if (i < _faqs.length - 1)
                        Padding(
                          padding: const EdgeInsets.only(left: 16),
                          child: Divider(height: 0.8, color: dividerColor),
                        ),
                    ],
                  );
                }),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'JobMatch Cambodia • v1.0',
            style: AppTextStyles.caption.copyWith(
              fontSize: 11.5,
              color: secondaryText.withValues(alpha: 0.75),
            ),
          ),
        ],
      ),
    );
  }
}
