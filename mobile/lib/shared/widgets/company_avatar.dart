import 'package:flutter/material.dart';

/// Displays only a real company logo provided by the backend API.
/// Renders nothing (collapses cleanly without fake letter placeholders) when
/// no logo URL exists or if loading the network image fails.
class CompanyAvatar extends StatefulWidget {
  final String company;
  final String? logoUrl;
  final double size;
  final bool onDark;
  final double trailingSpacing;

  const CompanyAvatar({
    super.key,
    required this.company,
    this.logoUrl,
    this.size = 48,
    this.onDark = false,
    this.trailingSpacing = 12,
  });

  @override
  State<CompanyAvatar> createState() => _CompanyAvatarState();
}

class _CompanyAvatarState extends State<CompanyAvatar> {
  bool _hasError = false;

  @override
  void didUpdateWidget(covariant CompanyAvatar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.logoUrl != widget.logoUrl) {
      _hasError = false;
    }
  }

  void _markError() {
    if (_hasError || !mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_hasError) {
        setState(() => _hasError = true);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final url = widget.logoUrl?.trim();
    if (url == null || url.isEmpty || _hasError) {
      return const SizedBox.shrink();
    }

    return Padding(
      padding: EdgeInsets.only(right: widget.trailingSpacing),
      child: Container(
        width: widget.size,
        height: widget.size,
        padding: const EdgeInsets.all(5),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(widget.size * 0.30),
          border: widget.onDark
              ? null
              : Border.all(color: const Color(0xFFE6EEF8)),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(widget.size * 0.20),
          child: Image.network(
            url,
            fit: BoxFit.contain,
            cacheWidth: (widget.size * 3).round(),
            errorBuilder: (context, error, stack) {
              _markError();
              return const SizedBox.shrink();
            },
            loadingBuilder: (context, child, progress) {
              if (progress == null) return child;
              return DecoratedBox(
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(widget.size * 0.20),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
