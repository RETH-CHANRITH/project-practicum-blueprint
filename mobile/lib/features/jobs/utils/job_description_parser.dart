/// Structured, cleaned sections extracted from raw scraped job descriptions
/// so `JobDetailScreen` can display clean one-by-one cards (Description,
/// Location Map, Application & Contact) without raw portal or Telegram clutter.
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

/// Parses a raw job description string into clean, display-ready sections
/// (`## Heading`, `• Bullet`, or clean paragraph), stripping job-board UI chrome
/// (JobNet login/CV modals, repeated badges, Facebook/LinkedIn login errors).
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
    r'^(?:how\s+to\s+apply|send\s+your\s+cv|apply\s+(?:now|via|here)|tel|phone|contact|email|telegram|more\s+details?|source|chinese\s+channel|follow\s+us|explore\s+jobs|join\s+for\s+more|work\s+arrangement|share\s+this\s+job|save\s+job|print\s+this\s+job|back\s+to\s+jobs?)\s*[:\-–—]?',
    caseSensitive: false,
  );

  /// Portal UI chrome / login-error fragments frequently captured from JobNet,
  /// BongThom, CamHR, and LinkedIn HTML shells.
  static final List<RegExp> _boilerplatePatterns = [
    RegExp(r'This\s+Job\s+has\s+been\s+Verified\s+as\s+Real\s+by\s+the\s+Company\.?', caseSensitive: false),
    RegExp(r'This\s+Company\s+is\s+Actively\s+Hiring\.?', caseSensitive: false),
    RegExp(r'Your\s+CV\s+will\s+be\s+Sent\s+Directly\s+to\s+the\s+Company\.?', caseSensitive: false),
    RegExp(r'Sorry,\s*Unable\s+to\s+Apply[^.\n]*\.?', caseSensitive: false),
    RegExp(r'\b\d{1,3}%\s*Please\s+Upload\s+CV\s+Attachment[^.\n]*\.?', caseSensitive: false),
    RegExp(r'Please\s+Upload\s+CV\s+Attachment[^.\n]*\.?', caseSensitive: false),
    RegExp(r'update\s+your\s+JobNet\s+Profile[^.\n]*\.?', caseSensitive: false),
    RegExp(r'Upload\s+CV\s+Update\s+Profile', caseSensitive: false),
    RegExp(r'Ooops\s*,?\s*Your\s+facebook\s+log\s*in\s+failed[^.\n]*\.?', caseSensitive: false),
    RegExp(r'Please\s+try\s+again\s+or\s+log\s*in\s+using\s+an\s+email\s+address\s+only\.?', caseSensitive: false),
    RegExp(r'Sorry,\s*unable\s+to\s+Sign\s*In\s*/\s*Login\s+using\s+LinkedIn[^.\n]*\.?', caseSensitive: false),
    RegExp(r'check\s+your\s+local\s+software\s+installation;?\s*or\s+please\s+try\s+another\s+option\s+here\.?', caseSensitive: false),
    RegExp(r'Login\s+to\s+view\s+Salary', caseSensitive: false),
    RegExp(r'Recruiter\s+active\s+\d+\s+(?:minute|hour|day|week|month)s?\s+ago', caseSensitive: false),
    RegExp(r'\b\d+\s+Post\s+Verified\b', caseSensitive: false),
    RegExp(r'\bToday\s+Recruiter\s+active\b', caseSensitive: false),
    RegExp(r'Sign\s+in\s+to\s+(?:apply|save|view\s+more)[^.\n]*\.?', caseSensitive: false),
    RegExp(r'Create\s+an?\s+account\s+to\s+apply[^.\n]*\.?', caseSensitive: false),
    RegExp(r'Report\s+this\s+job\b', caseSensitive: false),
  ];

  /// Pure UI badge/navigation lines that add zero job information.
  static final RegExp _pureNoiseLineRegex = RegExp(
    r'^(?:verified|today|yesterday|apply\s+(?:now|here)|save|share|login|sign\s*in|register|upload\s+cv|update\s+profile|1\s+post|job\s+details?|overview|phnom\s+penh\s+verified|yes|no|x|\d{1,3}%|please|ooops|an\s+excellent\s+opportunity\s+for\s*\.{0,3}|jf_exp_loc|jf_loc)$',
    caseSensitive: false,
  );

  /// Recognizes clean section headings in English and Khmer.
  static final RegExp _sectionHeadingRegex = RegExp(
    r'^(?:job\s+(?:description|summary|overview|purpose|responsibilities|requirements|qualifications)|overall\s+purpose|purpose(?:\s+of\s+the\s+role)?|about\s+(?:the\s+(?:role|job|company|organization)|us)|company\s+(?:description|overview|profile)|key\s+(?:responsibilities|duties|requirements)|main\s+(?:responsibilities|duties)|responsibilities|duties\s+and\s+responsibilities|requirements|qualifications|skills?\s*(?:&|and)?\s*(?:experience|qualifications|requirements)?|required\s+skills?|preferred\s+skills?|what\s+(?:you\s+will\s+do|we\s+offer|we\s+are\s+looking\s+for)|benefits?(?:\s*(?:&|and)\s*perks?)?|compensation(?:\s*(?:&|and)\s*benefits?)?|workplace\s+circumstances|summary|ការពិពណ៌នាការងារ|ទំនួលខុសត្រូវ|ការទទួលខុសត្រូវ|លក្ខខណ្ឌជ្រើសរើស|តម្រូវការការងារ|អត្ថប្រយោជន៍)\s*[:\-–—]?$',
    caseSensitive: false,
  );

  static final RegExp _portalHeaderIndicator = RegExp(
    r'(?:login\s+to\s+view\s+salary|this\s+job\s+has\s+been\s+verified|jobnet\s+profile|upload\s+cv\s+attachment)',
    caseSensitive: false,
  );

  static final RegExp _portalFooterCutoff = RegExp(
    r'^\s*(?:more\s+similar\s+jobs|similar\s+jobs|allow\s+employers\s+to\s+find\s+me|report\s+this\s+ad|see\s+more\s+jobs|share\s+with\s+a\s+friend)\s*$',
    caseSensitive: false,
    multiLine: true,
  );

  static ParsedJobDetails parse({
    required String? rawDescription,
    required String fallbackLocation,
    String? knownDeadline,
  }) {
    var text = (rawDescription ?? '').trim();
    if (text.isEmpty) {
      return ParsedJobDetails(
        paragraphs: const [],
        address: _normalizeAddress(fallbackLocation),
        deadline: _cleanDeadline(knownDeadline),
      );
    }

    // 1. Cut off portal footer sections ("More Similar Jobs", "Report this Ad", etc.)
    final footerMatch = _portalFooterCutoff.firstMatch(text);
    if (footerMatch != null && footerMatch.start > 80) {
      text = text.substring(0, footerMatch.start).trim();
    }

    // 2. Strip JobNet/portal header chrome before the real "Job Description" anchor
    if (_portalHeaderIndicator.hasMatch(text)) {
      final anchorMatch = RegExp(
        r'^\s*Job\s+Description\s*:?\s*$',
        caseSensitive: false,
        multiLine: true,
      ).firstMatch(text);
      if (anchorMatch != null && anchorMatch.end < text.length - 40) {
        text = text.substring(anchorMatch.end).trim();
      }
    }

    // 3. Rejoin orphaned punctuation lines (e.g. "RESPONSIBILITIES\n:") cleanly
    text = text.replaceAllMapped(
      RegExp(r'\r?\n\s*([:;,])\s*(?=\r?\n|$)'),
      (m) => m.group(1)!,
    );

    // 4. Strip multi-line portal boilerplate spans before line-by-line parsing
    text = text.replaceAll(
      RegExp(
        r'This\s+Job\s+has\s+been\s+Verified\s+as[\s\r\n]+Real\s+by\s+the\s+Company\.?',
        caseSensitive: false,
      ),
      '\n',
    );
    text = text.replaceAll(
      RegExp(
        r'This\s+Company\s+is\s+Actively[\s\r\n]+Hiring\.\s*Your\s+CV\s+will\s+be\s+Sent[\s\r\n]+Directly\s+to\s+the\s+Company\.?',
        caseSensitive: false,
      ),
      '\n',
    );

    String? extractedAddress;
    String? schedule;
    String? deadline = _cleanDeadline(knownDeadline);
    String? email;
    String? phone;
    String? telegram;

    final cleanLines = <String>[];
    final seenNormalized = <String>{};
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

      // Clean emojis, zero-width chars, and portal UI chrome boilerplate
      var line = rawLine
          .replaceAll(_emojiRegex, ' ')
          .replaceAll(RegExp(r'[\u200B\uFEFF]'), '')
          .replaceAll(RegExp(r'\s+'), ' ')
          .trim();

      if (line.isEmpty) continue;

      line = _stripBoilerplate(line);
      if (line.isEmpty || _pureNoiseLineRegex.hasMatch(line)) continue;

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
      final withoutUrls = line.replaceAll(_urlRegex, '').replaceAll(RegExp(r'\s+'), ' ').trim();
      if (withoutUrls.isEmpty || withoutUrls.length < 3) continue;

      // Recognize clean section headings
      if (_sectionHeadingRegex.hasMatch(withoutUrls)) {
        final heading = withoutUrls.replaceFirst(RegExp(r'[:\-–—]+$'), '').trim();
        final hKey = 'h:${heading.toLowerCase()}';
        if (heading.isNotEmpty && seenNormalized.add(hKey)) {
          cleanLines.add('## $heading');
        }
        continue;
      }

      // Normalize leading bullet or numbered list items cleanly
      var normalized = withoutUrls
          .replaceFirst(RegExp(r'^[•▪▫▸►◆◇●○\-–—\*]+\s*'), '• ')
          .replaceFirst(RegExp(r'^\d{1,2}[\.\)]\s+'), '• ')
          .trim();
      if (normalized == '•' || normalized.isEmpty) continue;

      // Deduplicate repeated lines (common in scraped portal shells)
      final dedupKey = normalized
          .toLowerCase()
          .replaceFirst(RegExp(r'^•\s*'), '')
          .replaceAll(RegExp(r'[^a-z0-9\u1780-\u17ff]+'), ' ')
          .trim();
      if (dedupKey.length < 3 || !seenNormalized.add(dedupKey)) continue;

      cleanLines.add(normalized);
    }

    // Group consecutive non-bullet, non-heading lines into clean paragraphs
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
      if (line.startsWith('## ') || line.startsWith('• ')) {
        flushBuffer();
        paragraphs.add(line);
      } else {
        if (buffer.isNotEmpty) {
          final current = buffer.toString();
          if (current.length > 160 &&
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

    // Drop trailing heading with no content underneath
    while (paragraphs.isNotEmpty && paragraphs.last.startsWith('## ')) {
      paragraphs.removeLast();
    }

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

  static String _stripBoilerplate(String input) {
    var out = input;
    for (final pattern in _boilerplatePatterns) {
      out = out.replaceAll(pattern, ' ');
    }
    out = out
        .replaceAll(RegExp(r'\s*\|\s*(?=\||$)'), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAll(RegExp(r'^[\s|,;:\.]+|[\s|]+$'), '')
        .trim();
    return out;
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
