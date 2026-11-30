import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Official Meta Facebook SVG circular brand button.
class FacebookBrandIcon extends StatelessWidget {
  final double size;

  const FacebookBrandIcon({super.key, this.size = 46});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: Color(0x260866FF),
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: ClipOval(
        child: SvgPicture.asset(
          'assets/icons/facebook.svg',
          width: size,
          height: size,
          fit: BoxFit.cover,
        ),
      ),
    );
  }
}

/// Official Google 4-color 'G' SVG inside a crisp elevated circular disc.
class GoogleBrandIcon extends StatelessWidget {
  final double size;

  const GoogleBrandIcon({super.key, this.size = 46});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        border: Border.all(color: const Color(0xFFE2E8F0), width: 1.0),
        boxShadow: const [
          BoxShadow(
            color: Color(0x160F172A),
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      alignment: Alignment.center,
      child: SvgPicture.asset(
        'assets/icons/google.svg',
        width: size * 0.50,
        height: size * 0.50,
      ),
    );
  }
}

/// Official Telegram gradient paper-plane SVG circular brand button.
class TelegramBrandIcon extends StatelessWidget {
  final double size;

  const TelegramBrandIcon({super.key, this.size = 46});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: Color(0x2624A1DE),
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: ClipOval(
        child: SvgPicture.asset(
          'assets/icons/telegram.svg',
          width: size,
          height: size,
          fit: BoxFit.cover,
        ),
      ),
    );
  }
}
