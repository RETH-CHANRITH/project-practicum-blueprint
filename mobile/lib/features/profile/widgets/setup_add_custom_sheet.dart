import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import 'setup_action_button.dart';

/// Unified `+ Add` pill chip displayed alongside selectable options in every setup step.
class SetupAddChip extends StatefulWidget {
  final String label;
  final VoidCallback onTap;

  const SetupAddChip({
    super.key,
    this.label = 'Add',
    required this.onTap,
  });

  @override
  State<SetupAddChip> createState() => _SetupAddChipState();
}

class _SetupAddChipState extends State<SetupAddChip> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return AnimatedScale(
      scale: _pressed ? 0.96 : 1.0,
      duration: const Duration(milliseconds: 100),
      curve: Curves.easeOut,
      child: GestureDetector(
        onTapDown: (_) => setState(() => _pressed = true),
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: () {
          HapticFeedback.selectionClick();
          widget.onTap();
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: AppColors.primaryLight.withValues(alpha: 0.72),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: AppColors.primary.withValues(alpha: 0.35),
              width: 1.2,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.add_rounded,
                size: 16,
                color: AppColors.primary,
              ),
              const SizedBox(width: 5),
              Text(
                widget.label,
                style: AppTextStyles.bodySmall.copyWith(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<T?> _showFloatingSetupDialog<T>(
  BuildContext context, {
  required Widget child,
}) {
  return showGeneralDialog<T>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Dismiss',
    barrierColor: const Color(0xFF0F172A).withValues(alpha: 0.42),
    transitionDuration: const Duration(milliseconds: 240),
    pageBuilder: (ctx, anim, secondaryAnim) => child,
    transitionBuilder: (ctx, anim, secondaryAnim, modalChild) {
      final curved = CurvedAnimation(
        parent: anim,
        curve: Curves.easeOutBack,
        reverseCurve: Curves.easeInCubic,
      );
      return BackdropFilter(
        filter: ImageFilter.blur(
          sigmaX: 4 * anim.value,
          sigmaY: 4 * anim.value,
        ),
        child: FadeTransition(
          opacity: anim,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.90, end: 1.0).animate(curved),
            child: modalChild,
          ),
        ),
      );
    },
  );
}

/// Opens a centered floating card dialog allowing the candidate to add a custom
/// job title, education, location, or skill on any setup step.
Future<String?> showSetupAddSheet(
  BuildContext context, {
  required String title,
  required String subtitle,
  required String hintText,
  required IconData icon,
  TextInputType keyboardType = TextInputType.text,
  String? prefixText,
}) {
  return _showFloatingSetupDialog<String>(
    context,
    child: _SetupAddCardDialog(
      title: title,
      subtitle: subtitle,
      hintText: hintText,
      icon: icon,
      keyboardType: keyboardType,
      prefixText: prefixText,
    ),
  );
}

/// Opens a centered floating card dialog allowing the candidate to enter an
/// expected monthly USD salary range (e.g. `150` - `250`).
Future<({double min, double? max})?> showSetupSalaryRangeDialog(
  BuildContext context, {
  double? initialMin,
  double? initialMax,
}) {
  return _showFloatingSetupDialog<({double min, double? max})>(
    context,
    child: _SetupSalaryRangeDialog(
      initialMin: initialMin,
      initialMax: initialMax,
    ),
  );
}

class _SetupAddCardDialog extends StatefulWidget {
  final String title;
  final String subtitle;
  final String hintText;
  final IconData icon;
  final TextInputType keyboardType;
  final String? prefixText;

  const _SetupAddCardDialog({
    required this.title,
    required this.subtitle,
    required this.hintText,
    required this.icon,
    required this.keyboardType,
    this.prefixText,
  });

  @override
  State<_SetupAddCardDialog> createState() => _SetupAddCardDialogState();
}

class _SetupAddCardDialogState extends State<_SetupAddCardDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final value = _controller.text.trim();
    if (value.isEmpty) return;
    Navigator.of(context).pop(value);
  }

  @override
  Widget build(BuildContext context) {
    final canAdd = _controller.text.trim().isNotEmpty;

    return _SetupCardDialogShell(
      title: widget.title,
      subtitle: widget.subtitle,
      icon: widget.icon,
      canSubmit: canAdd,
      submitLabel: 'Add',
      onSubmit: _submit,
      body: TextField(
        controller: _controller,
        autofocus: true,
        keyboardType: widget.keyboardType,
        textInputAction: TextInputAction.done,
        textCapitalization: widget.keyboardType == TextInputType.number
            ? TextCapitalization.none
            : TextCapitalization.words,
        onChanged: (_) => setState(() {}),
        onSubmitted: (_) => _submit(),
        style: AppTextStyles.body.copyWith(fontSize: 15),
        decoration: _setupDialogInputDecoration(
          hintText: widget.hintText,
          prefixText: widget.prefixText,
        ),
      ),
    );
  }
}

class _SetupSalaryRangeDialog extends StatefulWidget {
  final double? initialMin;
  final double? initialMax;

  const _SetupSalaryRangeDialog({
    this.initialMin,
    this.initialMax,
  });

  @override
  State<_SetupSalaryRangeDialog> createState() =>
      _SetupSalaryRangeDialogState();
}

class _SetupSalaryRangeDialogState extends State<_SetupSalaryRangeDialog> {
  late final TextEditingController _minController;
  late final TextEditingController _maxController;

  @override
  void initState() {
    super.initState();
    _minController = TextEditingController(
      text: widget.initialMin != null ? widget.initialMin!.toInt().toString() : '',
    );
    _maxController = TextEditingController(
      text: widget.initialMax != null ? widget.initialMax!.toInt().toString() : '',
    );
  }

  @override
  void dispose() {
    _minController.dispose();
    _maxController.dispose();
    super.dispose();
  }

  double? _parseUsd(String raw) {
    final cleaned = raw.replaceAll(RegExp(r'[^0-9.]'), '');
    if (cleaned.isEmpty) return null;
    return double.tryParse(cleaned);
  }

  bool get _hasInvalidRange {
    final min = _parseUsd(_minController.text);
    final max = _parseUsd(_maxController.text);
    return min != null && max != null && max < min;
  }

  bool get _canAdd {
    final min = _parseUsd(_minController.text);
    if (min == null || min <= 0) return false;
    final hasMaxText = _maxController.text.trim().isNotEmpty;
    if (hasMaxText) {
      final max = _parseUsd(_maxController.text);
      if (max == null || max < min) return false;
    }
    return true;
  }

  void _submit() {
    if (!_canAdd) return;
    final min = _parseUsd(_minController.text)!;
    final max = _parseUsd(_maxController.text);
    Navigator.of(context).pop((min: min, max: max));
  }

  @override
  Widget build(BuildContext context) {
    return _SetupCardDialogShell(
      title: 'Expected Monthly Salary',
      subtitle: 'Set your expected monthly USD range (e.g. 150 - 250).',
      icon: Icons.payments_outlined,
      canSubmit: _canAdd,
      submitLabel: 'Apply',
      onSubmit: _submit,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'From',
                      style: AppTextStyles.caption.copyWith(
                        fontWeight: FontWeight.w600,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _minController,
                      autofocus: true,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      textInputAction: TextInputAction.next,
                      onChanged: (_) => setState(() {}),
                      style: AppTextStyles.body.copyWith(fontSize: 15),
                      decoration: _setupDialogInputDecoration(
                        hintText: '150',
                        prefixText: '\$ ',
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 22, left: 10, right: 10),
                child: Text(
                  '-',
                  style: AppTextStyles.h3.copyWith(
                    color: AppColors.textMuted,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'To (optional)',
                      style: AppTextStyles.caption.copyWith(
                        fontWeight: FontWeight.w600,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: _maxController,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      textInputAction: TextInputAction.done,
                      onChanged: (_) => setState(() {}),
                      onSubmitted: (_) => _submit(),
                      style: AppTextStyles.body.copyWith(fontSize: 15),
                      decoration: _setupDialogInputDecoration(
                        hintText: '250',
                        prefixText: '\$ ',
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (_hasInvalidRange) ...[
            const SizedBox(height: 8),
            Text(
              'Maximum salary should be at least minimum.',
              style: AppTextStyles.caption.copyWith(
                fontSize: 11.5,
                color: AppColors.error,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

InputDecoration _setupDialogInputDecoration({
  required String hintText,
  String? prefixText,
}) {
  return InputDecoration(
    hintText: hintText,
    prefixText: prefixText,
    prefixStyle: AppTextStyles.bodyMedium.copyWith(
      fontSize: 15,
      fontWeight: FontWeight.w700,
      color: AppColors.textPrimary,
    ),
    filled: true,
    fillColor: AppColors.background,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: AppColors.border),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: AppColors.border),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: const BorderSide(color: AppColors.primary, width: 1.6),
    ),
  );
}

class _SetupCardDialogShell extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final Widget body;
  final bool canSubmit;
  final String submitLabel;
  final VoidCallback onSubmit;

  const _SetupCardDialogShell({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.body,
    required this.canSubmit,
    required this.submitLabel,
    required this.onSubmit,
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: AnimatedPadding(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        padding: EdgeInsets.only(
          left: 22,
          right: 22,
          bottom: MediaQuery.of(context).viewInsets.bottom,
        ),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Material(
              color: Colors.transparent,
              child: Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: const Color(0xFFE5ECF6),
                    width: 1.1,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF0F172A).withValues(alpha: 0.16),
                      blurRadius: 32,
                      offset: const Offset(0, 14),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: AppColors.primaryLight,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Icon(
                            icon,
                            color: AppColors.primary,
                            size: 22,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                style: AppTextStyles.h3.copyWith(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                subtitle,
                                style: AppTextStyles.caption.copyWith(
                                  fontSize: 12.5,
                                  height: 1.35,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        InkWell(
                          onTap: () => Navigator.of(context).pop(),
                          borderRadius: BorderRadius.circular(20),
                          child: const Padding(
                            padding: EdgeInsets.all(4),
                            child: Icon(
                              Icons.close_rounded,
                              size: 20,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    body,
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        Expanded(
                          flex: 2,
                          child: SizedBox(
                            height: 50,
                            child: OutlinedButton(
                              onPressed: () => Navigator.of(context).pop(),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.textSecondary,
                                side: const BorderSide(
                                  color: Color(0xFFE5ECF6),
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(25),
                                ),
                              ),
                              child: Text(
                                'Cancel',
                                style: AppTextStyles.bodyMedium.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 3,
                          child: SetupActionButton(
                            label: submitLabel,
                            onPressed: canSubmit ? onSubmit : null,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
