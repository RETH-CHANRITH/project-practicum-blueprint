import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';

/// Interactive 6-digit OTP verification pin input with animated digit boxes,
/// native autofill/paste support, tactile haptics, and FormField validation.
class OtpPinInput extends StatefulWidget {
  final TextEditingController controller;
  final String? Function(String?)? validator;
  final ValueChanged<String>? onCompleted;

  const OtpPinInput({
    super.key,
    required this.controller,
    this.validator,
    this.onCompleted,
  });

  @override
  State<OtpPinInput> createState() => _OtpPinInputState();
}

class _OtpPinInputState extends State<OtpPinInput> {
  final FocusNode _focusNode = FocusNode();
  bool _hasFocus = false;

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_onFocusChanged);
    widget.controller.addListener(_onTextChanged);
  }

  @override
  void dispose() {
    _focusNode.removeListener(_onFocusChanged);
    widget.controller.removeListener(_onTextChanged);
    _focusNode.dispose();
    super.dispose();
  }

  void _onFocusChanged() {
    if (mounted) {
      setState(() => _hasFocus = _focusNode.hasFocus);
    }
  }

  void _onTextChanged() {
    if (mounted) setState(() {});
  }

  void _focusInput() {
    _focusNode.requestFocus();
    final len = widget.controller.text.length;
    widget.controller.selection = TextSelection.collapsed(offset: len);
  }

  @override
  Widget build(BuildContext context) {
    return FormField<String>(
      initialValue: widget.controller.text,
      validator: (_) => widget.validator?.call(widget.controller.text),
      builder: (field) {
        final code = widget.controller.text;
        final hasError = field.hasError;
        final isComplete = code.length == 6;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            GestureDetector(
              onTap: _focusInput,
              behavior: HitTestBehavior.opaque,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: List.generate(6, (index) {
                      final char = index < code.length ? code[index] : '';
                      final isFilled = char.isNotEmpty;
                      final isActiveSlot = _hasFocus &&
                          (index == code.length ||
                              (code.length == 6 && index == 5));

                      final Color borderColor;
                      final Color bgColor;
                      if (hasError) {
                        borderColor = AppColors.error;
                        bgColor = AppColors.error.withValues(alpha: 0.04);
                      } else if (isActiveSlot) {
                        borderColor = AppColors.primary;
                        bgColor = AppColors.surface;
                      } else if (isComplete) {
                        borderColor = AppColors.secondary.withValues(alpha: 0.7);
                        bgColor = AppColors.secondaryLight.withValues(alpha: 0.55);
                      } else if (isFilled) {
                        borderColor = AppColors.primary.withValues(alpha: 0.45);
                        bgColor = AppColors.primaryLight.withValues(alpha: 0.35);
                      } else {
                        borderColor = AppColors.border;
                        bgColor = const Color(0xFFF8FAFC);
                      }

                      return Expanded(
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                            horizontal: index == 0 || index == 5 ? 2 : 3.5,
                          ),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            curve: Curves.easeOutCubic,
                            height: 54,
                            decoration: BoxDecoration(
                              color: bgColor,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: borderColor,
                                width: isActiveSlot ? 1.8 : 1.25,
                              ),
                              boxShadow: isActiveSlot
                                  ? [
                                      BoxShadow(
                                        color: (hasError
                                                ? AppColors.error
                                                : AppColors.primary)
                                            .withValues(alpha: 0.16),
                                        blurRadius: 10,
                                        offset: const Offset(0, 3),
                                      ),
                                    ]
                                  : null,
                            ),
                            child: Center(
                              child: AnimatedScale(
                                scale: isFilled ? 1.0 : 0.7,
                                duration: const Duration(milliseconds: 140),
                                curve: Curves.easeOutBack,
                                child: Text(
                                  isFilled ? char : '•',
                                  style: AppTextStyles.h2.copyWith(
                                    fontSize: isFilled ? 20 : 18,
                                    fontWeight: FontWeight.w700,
                                    color: isFilled
                                        ? AppColors.textPrimary
                                        : AppColors.textMuted
                                            .withValues(alpha: 0.5),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                  ),
                  Positioned.fill(
                    child: Opacity(
                      opacity: 0.0,
                      child: TextField(
                        key: const ValueKey('otp_hidden_input'),
                        controller: widget.controller,
                        focusNode: _focusNode,
                        keyboardType: TextInputType.number,
                        textInputAction: TextInputAction.next,
                        autofillHints: const [AutofillHints.oneTimeCode],
                        enableInteractiveSelection: false,
                        showCursor: false,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(6),
                        ],
                        onChanged: (value) {
                          field.didChange(value);
                          HapticFeedback.selectionClick();
                          if (value.length == 6) {
                            HapticFeedback.mediumImpact();
                            widget.onCompleted?.call(value);
                          }
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topLeft,
              child: hasError
                  ? Padding(
                      padding: const EdgeInsets.only(top: 7, left: 6),
                      child: Text(
                        field.errorText!,
                        style: AppTextStyles.caption.copyWith(
                          color: AppColors.error,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ],
        );
      },
    );
  }
}
