import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../data/models/job_model.dart';
import '../../../shared/widgets/job_card.dart';
import '../../../shared/widgets/staggered_entrance.dart';

/// Swipe-to-delete wrapper around JobCard with smooth reveal and haptic feedback.
class SwipeableSavedJobCard extends StatelessWidget {
  final JobModel job;
  final int index;
  final int? matchScore;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  const SwipeableSavedJobCard({
    super.key,
    required this.job,
    required this.index,
    this.matchScore,
    required this.onTap,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    return StaggeredEntrance(
      key: ValueKey('saved_${job.id}'),
      index: index,
      child: Dismissible(
        key: ValueKey('dismiss_saved_${job.id}'),
        direction: DismissDirection.endToStart,
        movementDuration: const Duration(milliseconds: 260),
        resizeDuration: const Duration(milliseconds: 260),
        onDismissed: (_) {
          HapticFeedback.lightImpact();
          onRemove();
        },
        background: Container(
          margin: const EdgeInsets.only(bottom: 14),
          padding: const EdgeInsets.symmetric(horizontal: 24),
          decoration: BoxDecoration(
            color: const Color(0xFFEF4444),
            borderRadius: BorderRadius.circular(20),
          ),
          alignment: Alignment.centerRight,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Remove',
                style: AppTextStyles.bodyMedium.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                ),
              ),
              const SizedBox(width: 8),
              const Icon(
                Icons.delete_outline_rounded,
                color: Colors.white,
                size: 22,
              ),
            ],
          ),
        ),
        child: JobCard(
          job: job,
          matchScore: matchScore,
          isBookmarked: true,
          onTap: onTap,
          onBookmarkToggle: () {
            HapticFeedback.selectionClick();
            onRemove();
          },
        ),
      ),
    );
  }
}
