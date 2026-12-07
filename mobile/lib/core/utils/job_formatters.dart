// Cleans raw backend job metadata strings (`full_time`, `on-site`, `Unknown`)
// into polished UI labels.

/// Converts raw `job_type` values (`full_time`, `part_time`) into clean Title Case.
String? formatJobType(String? raw) {
  if (raw == null) return null;
  final clean = raw.trim().toLowerCase().replaceAll('_', '-').replaceAll(' ', '-');
  if (clean.isEmpty || clean == 'unknown' || clean == 'any') return null;

  switch (clean) {
    case 'full-time':
    case 'fulltime':
      return 'Full-Time';
    case 'part-time':
    case 'parttime':
      return 'Part-Time';
    case 'internship':
    case 'intern':
      return 'Internship';
    case 'contract':
    case 'fixed-term':
      return 'Contract';
    case 'freelance':
      return 'Freelance';
    default:
      return _titleCase(clean.replaceAll('-', ' '));
  }
}

/// Converts raw `work_arrangement` values (`on-site`, `remote`, `hybrid`) into Title Case.
String? formatWorkArrangement(String? raw) {
  if (raw == null) return null;
  final clean = raw.trim().toLowerCase().replaceAll('_', '-').replaceAll(' ', '-');
  if (clean.isEmpty || clean == 'unknown' || clean == 'any') return null;

  switch (clean) {
    case 'on-site':
    case 'onsite':
      return 'On-Site';
    case 'remote':
      return 'Remote';
    case 'hybrid':
      return 'Hybrid';
    default:
      return _titleCase(clean.replaceAll('-', ' '));
  }
}

/// Converts raw `experience_level` keys (`entry`, `junior`, `mid`, `senior`) into clear labels.
String? formatExperienceLevel(String? raw) {
  if (raw == null) return null;
  final clean = raw.trim().toLowerCase();
  if (clean.isEmpty || clean == 'unknown' || clean == 'any') return null;

  switch (clean) {
    case 'entry':
      return 'Entry Level';
    case 'junior':
      return 'Junior';
    case 'mid':
    case 'mid-level':
      return 'Mid-Level';
    case 'senior':
      return 'Senior';
    case 'internship':
    case 'intern':
      return 'Internship';
    default:
      return _titleCase(clean.replaceAll('_', ' ').replaceAll('-', ' '));
  }
}

/// Returns a cleaned category label or `null` if unknown/blank.
String? cleanJobCategory(String? raw) {
  if (raw == null) return null;
  final trimmed = raw.trim();
  if (trimmed.isEmpty || trimmed.toLowerCase() == 'unknown') return null;
  return trimmed;
}

String _titleCase(String input) {
  return input
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .map((w) => '${w[0].toUpperCase()}${w.substring(1)}')
      .join(' ');
}
