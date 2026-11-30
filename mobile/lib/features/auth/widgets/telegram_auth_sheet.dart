import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_text_styles.dart';
import '../providers/auth_provider.dart';
import 'social_brand_icons.dart';

/// Modal bottom sheet guiding the user through Telegram Bot deep-link verification.
class TelegramAuthSheet extends StatefulWidget {
  const TelegramAuthSheet({super.key});

  /// Launches the Telegram auth flow and returns `true` when authenticated.
  static Future<bool> show(BuildContext context) async {
    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const TelegramAuthSheet(),
    );
    return result == true;
  }

  @override
  State<TelegramAuthSheet> createState() => _TelegramAuthSheetState();
}

class _TelegramAuthSheetState extends State<TelegramAuthSheet> {
  Timer? _pollTimer;
  String? _stateToken;
  String? _botUrl;
  String? _botUsername;
  String? _errorText;
  bool _launching = true;
  int _secondsLeft = 300;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _initTelegramFlow());
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _initTelegramFlow() async {
    final auth = context.read<AuthProvider>();
    final session = await auth.startTelegramLogin();
    if (!mounted) return;

    if (session == null) {
      setState(() {
        _launching = false;
        _errorText =
            auth.errorMessage ?? 'Unable to connect to Telegram bot right now.';
      });
      return;
    }

    setState(() {
      _launching = false;
      _stateToken = session.state;
      _botUrl = session.botUrl;
      _botUsername = session.botUsername;
    });

    await _launchTelegramBot();
    _startPolling();
  }

  Future<void> _launchTelegramBot() async {
    final url = _botUrl;
    if (url == null) return;
    final uri = Uri.parse(url);
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  void _startPolling() {
    _pollTimer?.cancel();
    var ticks = 0;
    _pollTimer = Timer.periodic(const Duration(milliseconds: 1500), (timer) async {
      if (!mounted || _stateToken == null) {
        timer.cancel();
        return;
      }

      ticks++;
      if (ticks % 2 == 0 && _secondsLeft > 0) {
        setState(() => _secondsLeft = (_secondsLeft - 3).clamp(0, 300));
      }

      final status =
          await context.read<AuthProvider>().pollTelegramLogin(_stateToken!);
      if (!mounted) return;

      if (status == 'verified') {
        timer.cancel();
        Navigator.of(context).pop(true);
      } else if (status == 'expired') {
        timer.cancel();
        setState(() {
          _errorText = 'Telegram login session expired. Please try again.';
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: EdgeInsets.fromLTRB(
        24,
        14,
        24,
        MediaQuery.of(context).padding.bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 42,
            height: 4,
            decoration: BoxDecoration(
              color: const Color(0xFFDCE3EE),
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          const SizedBox(height: 20),
          const TelegramBrandIcon(size: 56),
          const SizedBox(height: 16),
          Text(
            'Continue with Telegram',
            style: AppTextStyles.h3.copyWith(
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            _errorText ??
                (_launching
                    ? 'Preparing your secure Telegram sign-in link...'
                    : 'Tap Start in @${_botUsername ?? 'jobmatch_cambodia_bot'} inside Telegram. This screen signs you in automatically once confirmed.'),
            textAlign: TextAlign.center,
            style: AppTextStyles.bodySmall.copyWith(
              color: _errorText != null
                  ? AppColors.error
                  : AppColors.textSecondary,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 18),
          if (_errorText == null) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Color(0xFF24A1DE),
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  'Waiting for confirmation (${_secondsLeft}s)',
                  style: AppTextStyles.caption.copyWith(
                    color: const Color(0xFF1E96C8),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton.icon(
                onPressed: _botUrl == null ? null : _launchTelegramBot,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF24A1DE),
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: const Icon(Icons.open_in_new_rounded, size: 18),
                label: const Text('Open Telegram Bot'),
              ),
            ),
          ] else ...[
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                onPressed: () {
                  setState(() {
                    _errorText = null;
                    _launching = true;
                    _secondsLeft = 300;
                  });
                  _initTelegramFlow();
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: const Text('Try Again'),
              ),
            ),
          ],
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(
              'Cancel',
              style: AppTextStyles.bodySmall.copyWith(
                color: AppColors.textMuted,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
