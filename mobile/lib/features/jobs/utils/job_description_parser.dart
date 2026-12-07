/// Structured, cleaned sections extracted from raw scraped job descriptions
/// so `JobDetailScreen` can display clean one-by-one cards (Description,
/// Location Map, Application & Contact) without raw Telegram clutter.
class ParsedJobDetails {
  final List<String> paragraphs;
  final String address;
  final String? schedule;
  final String? deadline;
  final String? email;
  final String? phone;
  final String? telegram;

  const ParsedJobDetails({
    required this.paragraphs,
    required this.address,
    this.schedule,
    this.deadline,
    this.email,
    this.phone,
    this.telegram,
  });

  bool get hasContactOrSchedule =>
      schedule != null ||
      deadline != null ||
      email != null ||
      phone != null ||
      telegram != null;
}

/// Parses a raw job description string into clean, display-ready sections.
class JobDescriptionParser {
  static final RegExp _emojiRegex = RegExp(
    r'[\u{1F300}-\u{1FAFF}\u{2600}-\u{27BF}\u{200D}\u{FE0F}]+',
    unicode: true,
  );
  static final RegExp _leadingBracketTag = RegExp(r'^\[[^\]]{1,70}\]\s*');
  static final RegExp _urlRegex = RegExp(r'https?://\S+|www\.\S+', caseSensitive: false);
  static final RegExp _emailRegex = RegExp(r'[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}');
  static final RegExp _phoneRegex = RegExp(r'(?:\+855|0)[1-9][0-9\s\-]{7,12}');
  static final RegExp _telegramUrlRegex = RegExp(r'https?://t\.me/([A-Za-z0-9_]+)', caseSensitive: false);
  static final RegExp _telegramHandleRegex = RegExp(r'(?<!\w)@([A-Za-z0-9_]{4,32})');

  static final RegExp _addressLineRegex = RegExp(
    r'^(?:address|location|office\s+location|work\s+location|venue)\s*[:\-–—]\s*(.+)$',
    caseSensitive: false,
  );
  static final RegExp _scheduleLineRegex = RegExp(
    r'^(?:working\s+hours?|work\s+schedule|schedule|working\s+days?|time)\s*[:\-–—]\s*(.+)$',
    caseSensitive: false,
  );
  static final RegExp _deadlineLineRegex = RegExp(
    r'^(?:deadline|closing\s+date|apply\s+before|application\s+deadline)\s*[:\-–—]\s*(.+)$',
    caseSensitive: false,
  );
  static final RegExp _skipMetaLineRegex = RegExp(
    r'^(?:how\s+to\s+apply|send\s+your\s+cv|apply\s+(?:now|via|here)|tel|phone|contact|email|telegram|more\s+details?|source|chinese\s+channel|follow\s+us|explore\s+jobs|join\s+for\s+more|work\s+arrangement)\s*[:\-–—]?',
    caseSensitive: false,
  );

  static ParsedJobDetails parse({
    required String? rawDescription,
    required String fallbackLocation,
    String? knownDeadline,
  }) {
    final text = (rawDescription ?? '').trim();
    if (text.isEmpty) {
      return ParsedJobDetails(
        paragraphs: const [],
        address: _normalizeAddress(fallbackLocation),
        deadline: _cleanDeadline(knownDeadline),
      );
    }

    String? extractedAddress;
    String? schedule;
    String? deadline = _cleanDeadline(knownDeadline);
    String? email;
    String? phone;
    String? telegram;

    final cleanLines = <String>[];
    final rawLines = text.split(RegExp(r'\r?\n'));

    for (final rawLine in rawLines) {
      // Extract contact channels before stripping URLs/emojis
      email ??= _emailRegex.firstMatch(rawLine)?.group(0);
      final tgUrl = _telegramUrlRegex.firstMatch(rawLine)?.group(1);
      if (tgUrl != null && telegram == null && !_isChannelName(tgUrl)) {
        telegram = '@$tgUrl';
      } else if (telegram == null) {
        final tgHandle = _telegramHandleRegex.firstMatch(rawLine)?.group(1);
        if (tgHandle != null && !_isChannelName(tgHandle)) {
          telegram = '@$tgHandle';
        }
      }
      if (phone == null &&
          RegExp(r'(?:tel|phone|call|contact|0\d{2})', caseSensitive: false)
              .hasMatch(rawLine)) {
        phone = _phoneRegex.firstMatch(rawLine)?.group(0)?.trim();
      }

      // Clean emojis and leading bracket tags like [Internship Opportunity]
      var line = rawLine
          .replaceAll(_emojiRegex, ' ')
          .replaceAll(RegExp(r'[\u200B\uFEFF]'), '')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();

      if (line.isEmpty) continue;

      // Drop pure bracket announcement lines like "[Internship Opportunity]"
      if (RegExp(r'^\[[^\]]{1,70}\]$').hasMatch(line)) continue;
      line = line.replaceFirst(_leadingBracketTag, '').trim();
      if (line.isEmpty) continue;

      // Capture structured metadata lines so they move to their own cards
      final addrMatch = _addressLineRegex.firstMatch(line);
      if (addrMatch != null) {
        final candidate = addrMatch.group(1)!.trim();
        if (candidate.isNotEmpty &&
            (extractedAddress == null || candidate.length > extractedAddress.length)) {
          extractedAddress = candidate;
        }
        continue;
      }

      final schedMatch = _scheduleLineRegex.firstMatch(line);
      if (schedMatch != null) {
        schedule ??= schedMatch.group(1)!.trim();
        continue;
      }

      final deadMatch = _deadlineLineRegex.firstMatch(line);
      if (deadMatch != null) {
        deadline ??= deadMatch.group(1)!.trim();
        continue;
      }

      // Skip raw contact/apply footer lines (already shown in Contact Card & Apply button)
      if (_skipMetaLineRegex.hasMatch(line)) continue;

      // Strip standalone URLs from description body
      final withoutUrls = line.replaceAll(_urlRegex, '').trim();
      if (withoutUrls.isEmpty || withoutUrls.length < 3) continue;

      // Normalize leading bullet characters cleanly
      final normalized = withoutUrls
          .replaceFirst(RegExp(r'^[•▪▫▸►◆◇●○\-–—\*]+\s*'), '• ')
          .trim();
      if (normalized == '•' || normalized.isEmpty) continue;

      cleanLines.add(normalized);
    }

    // Group consecutive non-bullet lines into clean paragraphs
    final paragraphs = <String>[];
    final buffer = StringBuffer();

    void flushBuffer() {
      final textOut = buffer.toString().trim();
      if (textOut.isNotEmpty) {
        paragraphs.add(textOut);
      }
      buffer.clear();
    }

    for (final line in cleanLines) {
      if (line.startsWith('• ')) {
        flushBuffer();
        paragraphs.add(line);
      } else {
        if (buffer.isNotEmpty) {
          // Keep natural paragraph breaks after sentence endings when line is long enough
          final current = buffer.toString();
          if (current.length > 140 &&
              RegExp(r'[.!?។]$').hasMatch(current.trim())) {
            flushBuffer();
          } else {
            buffer.write(' ');
          }
        }
        buffer.write(line);
      }
    }
    flushBuffer();

    final finalAddress = _normalizeAddress(
      extractedAddress != null && extractedAddress.isNotEmpty
          ? extractedAddress
          : fallbackLocation,
    );

    return ParsedJobDetails(
      paragraphs: paragraphs,
      address: finalAddress,
      schedule: schedule,
      deadline: deadline,
      email: email,
      phone: phone,
      telegram: telegram,
    );
  }

  static bool _isChannelName(String handle) {
    final lower = handle.toLowerCase();
    return lower == 'internshipscambodia' ||
        lower == 'cbjobopportunity' ||
        lower == 'bongthomcom' ||
        lower == 'workingnajob';
  }

  static String? _cleanDeadline(String? value) {
    if (value == null || value.trim().isEmpty) return null;
    return value.trim();
  }

  static String _normalizeAddress(String raw) {
    final parts = raw
        .split(',')
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .toList();
    final seen = <String>{};
    final out = <String>[];
    for (final p in parts) {
      final key = p.toLowerCase();
      if (seen.add(key)) {
        out.add(p);
      }
    }
    return out.isEmpty ? 'Phnom Penh, Cambodia' : out.join(', ');
  }
}
