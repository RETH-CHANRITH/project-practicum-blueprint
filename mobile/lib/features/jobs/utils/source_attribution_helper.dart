/// Pure helper for dynamically extracting and formatting original source
/// attribution (e.g., Telegram channel handles like `@internshipscambodia`,
/// or job portal names like `CamHR`, `BongThom`, `LinkedIn`).
class SourceAttributionHelper {
  SourceAttributionHelper._();

  /// Extracts a Telegram `@channel` handle from a `t.me/...` URL if present.
  static String? extractTelegramChannelHandle(String? url) {
    if (url == null || url.trim().isEmpty) return null;
    final uri = Uri.tryParse(url.trim());
    if (uri == null) return null;
    final host = uri.host.toLowerCase();
    if (host != 't.me' && host != 'telegram.me' && !host.endsWith('.t.me')) {
      return null;
    }
    final segments = uri.pathSegments.where((s) => s.trim().isNotEmpty).toList();
    if (segments.isEmpty) return null;

    // Handle both `https://t.me/s/internshipscambodia/123` and `https://t.me/internshipscambodia/123`
    final channel = (segments.first.toLowerCase() == 's' && segments.length >= 2)
        ? segments[1]
        : segments.first;

    final cleaned = channel.trim().replaceFirst('@', '');
    if (cleaned.isEmpty ||
        cleaned.startsWith('+') ||
        cleaned.toLowerCase() == 'joinchat' ||
        cleaned.toLowerCase() == 'c') {
      return null;
    }
    return '@$cleaned';
  }

  /// Formats the header credit string dynamically, e.g.:
  /// - `Telegram (@internshipscambodia)`
  /// - `CamHR`, `BongThom`, `LinkedIn`, `JobNet`
  static String formatSourceCredit({
    required String source,
    String? sourceUrl,
  }) {
    final cleanSource = source.trim().isEmpty ? 'Job Portal' : source.trim();
    final tgHandle = extractTelegramChannelHandle(sourceUrl);
    if (tgHandle != null) {
      if (cleanSource.toLowerCase().contains(tgHandle.toLowerCase())) {
        return cleanSource;
      }
      return 'Telegram ($tgHandle)';
    }
    return cleanSource;
  }

  /// Formats a friendly clickable portal label with explicit channel/source credit.
  static String formatPortalActionLabel({
    required String url,
    required String sourceName,
  }) {
    final lower = url.toLowerCase();
    if (lower.contains('forms.gle') || lower.contains('docs.google.com/forms')) {
      return 'Apply via Google Form';
    }
    final tgHandle = extractTelegramChannelHandle(url);
    if (tgHandle != null) {
      return 'View Original Post ($tgHandle)';
    }
    if (lower.contains('t.me/')) {
      return 'View Original Post on Telegram';
    }
    if (lower.contains('camhr.com')) {
      return 'View Original Post on CamHR';
    }
    if (lower.contains('cambojob.com')) {
      return 'Apply on CamboJob';
    }
    if (lower.contains('bongthom.com')) {
      return 'Apply on BongThom';
    }
    if (lower.contains('jobnet.com')) {
      return 'Apply on JobNet';
    }
    if (lower.contains('linkedin.com')) {
      return 'Apply on LinkedIn';
    }
    try {
      final host = Uri.parse(url).host.replaceFirst('www.', '');
      if (host.isNotEmpty) return 'Apply via $host';
    } catch (_) {}
    return 'Open $sourceName Listing';
  }
}
