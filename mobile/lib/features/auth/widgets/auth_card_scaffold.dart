import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import 'auth_wave_header.dart';

/// Shared layout shell for Login and Register screens: flowing concentric-wave
/// brand header overlaid by an animated rounded white form sheet.
class AuthCardScaffold extends StatefulWidget {
  final String eyebrow;
  final String title;
  final String subtitle;
  final Widget formContent;
  final Widget? socialSection;
  final bool showSwitchRow;
  final String switchPrompt;
  final String switchActionLabel;
  final VoidCallback onSwitchAction;
  final VoidCallback onBack;

  const AuthCardScaffold({
    super.key,
    required this.eyebrow,
    required this.title,
    required this.subtitle,
    required this.formContent,
    this.socialSection,
    this.showSwitchRow = true,
    required this.switchPrompt,
    required this.switchActionLabel,
    required this.onSwitchAction,
    required this.onBack,
  });

  @override
  State<AuthCardScaffold> createState() => _AuthCardScaffoldState();
}

class _AuthCardScaffoldState extends State<AuthCardScaffold>
    with SingleTickerProviderStateMixin {
  late final AnimationController _enterController;

  static const double _headerHeight = 198;
  static const double _cardOverlap = 32;

  @override
  void initState() {
    super.initState();
    _enterController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 520),
    )..forward();
  }

  @override
  void dispose() {
    _enterController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;
    final minCardHeight =
        (screenHeight - (_headerHeight - _cardOverlap)).clamp(420.0, 1400.0);

    final cardSlide = CurvedAnimation(
      parent: _enterController,
      curve: Curves.easeOutCubic,
    );
    final headerContentFade = CurvedAnimation(
      parent: _enterController,
      curve: const Interval(0.08, 0.72, curve: Curves.easeOutCubic),
    );
    final bodyFade = CurvedAnimation(
      parent: _enterController,
      curve: const Interval(0.24, 0.92, curve: Curves.easeOutCubic),
    );

    return Scaffold(
      backgroundColor: AppColors.surface,
      body: SingleChildScrollView(
        physics: const ClampingScrollPhysics(),
        child: Stack(
          children: [
            AuthWaveHeader(height: _headerHeight, onBack: widget.onBack),
            Padding(
              padding: const EdgeInsets.only(top: _headerHeight - _cardOverlap),
              child: AnimatedBuilder(
                animation: cardSlide,
                builder: (context, child) {
                  return Transform.translate(
                    offset: Offset(0, 26 * (1.0 - cardSlide.value)),
                    child: child,
                  );
                },
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: minCardHeight),
                  child: Container(
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(32),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF041D3D).withValues(alpha: 0.14),
                          blurRadius: 24,
                          offset: const Offset(0, -6),
                        ),
                      ],
                    ),
                    child: SafeArea(
                      top: false,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(26, 16, 26, 22),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Center(
                              child: Container(
                                width: 38,
                                height: 4,
                                decoration: BoxDecoration(
                                  color: AppColors.border,
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                            ),
                            const SizedBox(height: 18),
                            FadeTransition(
                              opacity: headerContentFade,
                              child: Column(
                                children: [
                                  AnimatedSwitcher(
                                    duration: const Duration(milliseconds: 260),
                                    switchInCurve: Curves.easeOutCubic,
                                    switchOutCurve: Curves.easeInCubic,
                                    transitionBuilder: (child, anim) {
                                      return FadeTransition(
                                        opacity: anim,
                                        child: SlideTransition(
                                          position: Tween<Offset>(
                                            begin: const Offset(0, 0.08),
                                            end: Offset.zero,
                                          ).animate(anim),
                                          child: child,
                                        ),
                                      );
                                    },
                                    child: Column(
                                      key: ValueKey(
                                        '${widget.eyebrow}|${widget.title}|${widget.subtitle}',
                                      ),
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 12,
                                            vertical: 5,
                                          ),
                                          decoration: BoxDecoration(
                                            color: AppColors.primaryLight,
                                            borderRadius:
                                                BorderRadius.circular(16),
                                          ),
                                          child: Text(
                                            widget.eyebrow,
                                            style: AppTextStyles.badge.copyWith(
                                              color: AppColors.primary,
                                              letterSpacing: 0.9,
                                              fontSize: 10.5,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 12),
                                        Text(
                                          widget.title,
                                          textAlign: TextAlign.center,
                                          style: AppTextStyles.h1.copyWith(
                                            fontSize: 27,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.textPrimary,
                                          ),
                                        ),
                                        const SizedBox(height: 8),
                                        Text(
                                          widget.subtitle,
                                          textAlign: TextAlign.center,
                                          style:
                                              AppTextStyles.bodySmall.copyWith(
                                            fontSize: 13.5,
                                            height: 1.45,
                                            color: AppColors.textSecondary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 26),
                            FadeTransition(
                              opacity: bodyFade,
                              child: SlideTransition(
                                position: Tween<Offset>(
                                  begin: const Offset(0, 0.04),
                                  end: Offset.zero,
                                ).animate(bodyFade),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    widget.formContent,
                                    if (widget.socialSection != null) ...[
                                      const SizedBox(height: 22),
                                      widget.socialSection!,
                                    ],
                                    AnimatedSize(
                                      duration:
                                          const Duration(milliseconds: 240),
                                      curve: Curves.easeOutCubic,
                                      alignment: Alignment.topCenter,
                                      child: AnimatedOpacity(
                                        duration:
                                            const Duration(milliseconds: 200),
                                        opacity: widget.showSwitchRow ? 1.0 : 0.0,
                                        child: widget.showSwitchRow
                                            ? Padding(
                                                padding: const EdgeInsets.only(
                                                  top: 22,
                                                ),
                                                child: Wrap(
                                                  alignment:
                                                      WrapAlignment.center,
                                                  crossAxisAlignment:
                                                      WrapCrossAlignment.center,
                                                  children: [
                                                    Text(
                                                      widget.switchPrompt,
                                                      style: AppTextStyles
                                                          .bodySmall
                                                          .copyWith(
                                                        fontSize: 13.5,
                                                        color: AppColors
                                                            .textSecondary,
                                                      ),
                                                    ),
                                                    TextButton(
                                                      onPressed:
                                                          widget.onSwitchAction,
                                                      style: TextButton
                                                          .styleFrom(
                                                        foregroundColor:
                                                            AppColors.primary,
                                                        padding:
                                                            const EdgeInsets
                                                                .symmetric(
                                                          horizontal: 6,
                                                          vertical: 4,
                                                        ),
                                                        minimumSize: Size.zero,
                                                        tapTargetSize:
                                                            MaterialTapTargetSize
                                                                .shrinkWrap,
                                                      ),
                                                      child: Text(
                                                        widget
                                                            .switchActionLabel,
                                                        style: AppTextStyles
                                                            .bodyMedium
                                                            .copyWith(
                                                          fontSize: 13.5,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                          color:
                                                              AppColors.primary,
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              )
                                            : const SizedBox.shrink(),
                                      ),
                                    ),
                                    const SizedBox(height: 28),
                                    Wrap(
                                      alignment: WrapAlignment.center,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      spacing: 5,
                                      children: [
                                        Icon(
                                          Icons.verified_user_outlined,
                                          size: 13,
                                          color: AppColors.textMuted,
                                        ),
                                        Text(
                                          'JobMatch Cambodia • Encrypted Session',
                                          textAlign: TextAlign.center,
                                          style: AppTextStyles.caption.copyWith(
                                            fontSize: 11.5,
                                            color: AppColors.textMuted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
