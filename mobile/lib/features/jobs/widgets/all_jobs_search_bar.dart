import 'package:flutter/material.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/theme/app_theme_colors.dart';
import '../../../shared/widgets/snow_cap_overlay.dart';

/// Modern rounded search bar matching HomeSearchBar with live animated clear button.
class AllJobsSearchBar extends StatelessWidget {
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;
  final VoidCallback onClear;

  const AllJobsSearchBar({
    super.key,
    required this.controller,
    required this.onChanged,
    required this.onSubmitted,
    required this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
      child: SnowCapOverlay(
        borderRadius: 18,
        thickness: 5.0,
        horizontalInset: 12,
        seed: 139,
        child: Container(
        height: 52,
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: p.border),
          boxShadow: [
            BoxShadow(
              color: p.shadowColor,
              blurRadius: 14,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: ValueListenableBuilder<TextEditingValue>(
          valueListenable: controller,
          builder: (context, value, _) {
            return TextField(
              controller: controller,
              onChanged: onChanged,
              onSubmitted: onSubmitted,
              textInputAction: TextInputAction.search,
              style: AppTextStyles.body.copyWith(
                fontSize: 14.5,
                color: p.textPrimary,
              ),
              decoration: InputDecoration(
                hintText: context.l10n.searchJobsOrCompanies,
                hintStyle: AppTextStyles.body.copyWith(
                  color: p.textMuted,
                  fontSize: 14.5,
                ),
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(vertical: 15),
                prefixIcon: Icon(
                  Icons.search_rounded,
                  color: p.textMuted,
                  size: 22,
                ),
                suffixIcon: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 180),
                  child: value.text.isNotEmpty
                      ? IconButton(
                          key: const ValueKey('clear'),
                          icon: Icon(
                            Icons.close_rounded,
                            size: 20,
                            color: p.textMuted,
                          ),
                          onPressed: onClear,
                        )
                      : const SizedBox.shrink(key: ValueKey('empty')),
                ),
              ),
            );
          },
        ),
      ),
      ),
    );
  }
}
