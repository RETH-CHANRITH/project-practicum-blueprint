import 'package:flutter/material.dart';

/// Option item for quick-select career roles.
class RoleOption {
  final String label;
  final IconData icon;

  const RoleOption(this.label, this.icon);
}

/// Option item for experience level selection mapped to backend values.
class ExperienceOption {
  final String value;
  final String label;
  final String subtitle;

  const ExperienceOption({
    required this.value,
    required this.label,
    required this.subtitle,
  });
}

/// Option item for expected monthly salary presets.
class SalaryOption {
  final double? value;
  final double? maxValue;
  final String label;
  final String subtitle;

  const SalaryOption({
    required this.value,
    this.maxValue,
    required this.label,
    required this.subtitle,
  });
}

/// Curated Cambodian job-market presets used in the 4-step Profile Setup Wizard.
class ProfileSetupOptions {
  ProfileSetupOptions._();

  static const List<RoleOption> roles = [
    RoleOption('Mobile Developer', Icons.phone_iphone_rounded),
    RoleOption('Backend Developer', Icons.dns_outlined),
    RoleOption('Frontend Developer', Icons.web_outlined),
    RoleOption('UI/UX Designer', Icons.design_services_outlined),
    RoleOption('Digital Marketing', Icons.campaign_outlined),
    RoleOption('Accounting & Finance', Icons.account_balance_outlined),
    RoleOption('Banking Officer', Icons.credit_card_outlined),
    RoleOption('Sales & BD', Icons.trending_up_rounded),
    RoleOption('Human Resources', Icons.groups_outlined),
    RoleOption('IT Support', Icons.support_agent_outlined),
    RoleOption('Graphic Designer', Icons.brush_outlined),
    RoleOption('Office Admin', Icons.business_center_outlined),
  ];

  static const List<ExperienceOption> experienceLevels = [
    ExperienceOption(
      value: 'entry',
      label: 'Entry / Intern',
      subtitle: '0–1 year',
    ),
    ExperienceOption(value: 'junior', label: 'Junior', subtitle: '1–2 years'),
    ExperienceOption(value: 'mid', label: 'Mid-Level', subtitle: '2–5 years'),
    ExperienceOption(
      value: 'senior',
      label: 'Senior / Lead',
      subtitle: '5+ years',
    ),
  ];

  static const List<String> educationLevels = [
    'High School',
    'Associate',
    "Bachelor's Degree",
    "Master's Degree",
  ];

  static const List<String> locations = [
    'Phnom Penh',
    'Siem Reap',
    'Sihanoukville',
    'Battambang',
    'Kandal',
    'Kampong Cham',
    'Remote',
  ];

  static const List<SalaryOption> salaryRanges = [
    SalaryOption(
      value: null,
      maxValue: null,
      label: 'Any',
      subtitle: 'Negotiable',
    ),
    SalaryOption(
      value: 150,
      maxValue: 250,
      label: '\$150 - \$250',
      subtitle: 'Entry / Intern',
    ),
    SalaryOption(
      value: 250,
      maxValue: 450,
      label: '\$250 - \$450',
      subtitle: 'Junior',
    ),
    SalaryOption(
      value: 450,
      maxValue: 800,
      label: '\$450 - \$800',
      subtitle: 'Mid-Level',
    ),
    SalaryOption(
      value: 800,
      maxValue: 1200,
      label: '\$800 - \$1.2k',
      subtitle: 'Senior',
    ),
  ];

  /// Fallback taxonomy if the network skills fetch has not completed yet.
  static const List<String> fallbackSkills = [
    'Flutter',
    'Dart',
    'Python',
    'FastAPI',
    'JavaScript',
    'PostgreSQL',
    'Git',
    'UI/UX',
    'Figma',
    'Digital Marketing',
    'Social Media Management',
    'Accounting',
    'QuickBooks',
    'Credit Analysis',
    'B2B Sales',
    'Customer Service',
    'Recruitment',
    'Microsoft Excel',
    'English Communication',
    'Khmer Communication',
  ];

  static String labelForExperience(String value) {
    final normalized = value.trim().toLowerCase();
    if (normalized.isEmpty) return 'Entry / Intern';
    for (final option in experienceLevels) {
      if (option.value == normalized ||
          option.label.toLowerCase() == normalized) {
        return option.label;
      }
    }
    return normalized
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .map((w) => '${w[0].toUpperCase()}${w.substring(1)}')
        .join(' ');
  }

  /// Returns the matching preset's upper bound (USD/mo) if [minValue] matches a
  /// known salary preset, or `null` for `Any` / custom values.
  static double? presetMaxForSalary(double? minValue) {
    if (minValue == null) return null;
    for (final option in salaryRanges) {
      if (option.value == minValue) return option.maxValue;
    }
    return null;
  }

  static String labelForSalary(double? value, {double? maxValue}) {
    if (value == null) return 'Any';
    if (maxValue != null && maxValue > value) {
      return formatSalaryRange(value, maxValue);
    }
    for (final option in salaryRanges) {
      if (option.value == value &&
          (maxValue == null || option.maxValue == maxValue)) {
        return option.label;
      }
    }
    return '\$${value.toInt()}+';
  }

  /// Formats a custom USD salary range (e.g. `\$150 - \$250`, or `\$600+` when open-ended).
  static String formatSalaryRange(double min, double? max) {
    final minText = '\$${min.toInt()}';
    if (max == null || max <= min) {
      return '$minText+';
    }
    return '$minText - \$${max.toInt()}';
  }
}
