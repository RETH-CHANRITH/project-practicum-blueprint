import 'package:flutter/material.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/theme/app_theme_colors.dart';
import '../../../shared/widgets/press_scale.dart';
import '../../../shared/widgets/snow_cap_overlay.dart';

/// Clean Saved Jobs header with subtle swipe hint and dynamic source filter chips.
class SavedJobsHeader extends StatelessWidget {
  final List<String> sources;
  final String selectedSource;
  final ValueChanged<String> onSourceSelected;

  const SavedJobsHeader({
    super.key,
    required this.sources,
    required this.selectedSource,
    required this.onSourceSelected,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 6),
          child: Row(
            children: [
              Icon(
                Icons.swipe_left_rounded,
                size: 15,
                color: p.textMuted,
              ),
              const SizedBox(width: 6),
              Text(
                context.l10n.t(
                  'Swipe left on any card to remove',
                  'អូសទៅឆ្វេងលើកាតណាមួយ ដើម្បីលុបចេញ',
                ),
                style: AppTextStyles.bodySmall.copyWith(
                  fontSize: 12.5,
                  color: p.textMuted,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
        if (sources.length > 2)
          Padding(
            padding: const EdgeInsets.only(top: 6, bottom: 8),
            child: SizedBox(
              height: 38,
              child: ListView.separated(
                clipBehavior: Clip.none,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                itemCount: sources.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final source = sources[index];
                  final isSelected = selectedSource == source;
                  return PressScale(
                    onTap: () => onSourceSelected(source),
                    pressedScale: 0.95,
                    child: SnowCapOverlay(
                      borderRadius: 19,
                      thickness: 3.4,
                      horizontalInset: 10,
                      seed: 127 + index * 7,
                      child: AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      curve: Curves.easeOutCubic,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: isSelected ? p.accent : p.surface,
                        borderRadius: BorderRadius.circular(19),
                        border: Border.all(
                          color: isSelected ? p.accent : p.border,
                        ),
                      ),
                      child: AnimatedDefaultTextStyle(
                        duration: const Duration(milliseconds: 220),
                        style: AppTextStyles.bodyMedium.copyWith(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: isSelected ? Colors.white : p.textSecondary,
                        ),
                        child: Text(
                          source == 'All'
                              ? context.l10n.t('All Saved', 'រក្សាទុកទាំងអស់')
                              : source,
                        ),
                      ),
                    ),
                    ),
                  );
                },
              ),
            ),
          ),
      ],
    );
  }
}
