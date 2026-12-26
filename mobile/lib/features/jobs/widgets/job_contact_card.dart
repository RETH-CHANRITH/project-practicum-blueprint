import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/localization/app_strings.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/theme/app_theme_colors.dart';
import '../../../shared/widgets/press_scale.dart';
import '../../../shared/widgets/snow_cap_overlay.dart';
import '../utils/source_attribution_helper.dart';

/// Clean Application & Contact card displaying deadline, schedule, direct
/// tappable contact channels (email, phone, Telegram), and the application
/// portal / original source link so every job provides a clear way to apply.
class JobContactCard extends StatelessWidget {
  final String? deadline;
  final String? schedule;
  final String? email;
  final String? phone;
  final String? telegram;
  final String? companyUrl;
  final String? applicationUrl;
  final String? sourceUrl;
  final String sourceName;

  const JobContactCard({
    super.key,
    this.deadline,
    this.schedule,
    this.email,
    this.phone,
    this.telegram,
    this.companyUrl,
    this.applicationUrl,
    this.sourceUrl,
    this.sourceName = 'JobMatch',
  });

  String _friendlyPortalLabel(String url) {
    return SourceAttributionHelper.formatPortalActionLabel(
      url: url,
      sourceName: sourceName,
    );
  }

  Future<void> _launchUri(BuildContext context, Uri uri) async {
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open contact link.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final rows = <Widget>[];

    void addRow(Widget row) {
      if (rows.isNotEmpty) {
        rows.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Divider(height: 1, color: p.divider),
          ),
        );
      }
      rows.add(row);
    }

    final l10n = context.l10n;
    if (deadline != null && deadline!.isNotEmpty) {
      addRow(_InfoRow(
        icon: Icons.event_outlined,
        label: l10n.t('Deadline', 'ថ្ងៃផុតកំណត់'),
        value: deadline!,
      ));
    }
    if (schedule != null && schedule!.isNotEmpty) {
      addRow(_InfoRow(
        icon: Icons.schedule_rounded,
        label: l10n.t('Working Schedule', 'ម៉ោងធ្វើការ'),
        value: schedule!,
      ));
    }
    if (email != null && email!.isNotEmpty) {
      addRow(_InfoRow(
        icon: Icons.mail_outline_rounded,
        label: l10n.t('Email', 'អ៊ីមែល'),
        value: email!,
        isLink: true,
        onTap: () => _launchUri(context, Uri(scheme: 'mailto', path: email!)),
      ));
    }
    if (phone != null && phone!.isNotEmpty) {
      final cleanTel = phone!.replaceAll(RegExp(r'[\s\-]'), '');
      addRow(_InfoRow(
        icon: Icons.call_outlined,
        label: l10n.t('Phone', 'ទូរស័ព្ទ'),
        value: phone!,
        isLink: true,
        onTap: () => _launchUri(context, Uri(scheme: 'tel', path: cleanTel)),
      ));
    }
    if (telegram != null && telegram!.isNotEmpty) {
      final handle = telegram!.replaceFirst('@', '');
      addRow(_InfoRow(
        icon: Icons.send_rounded,
        label: 'Telegram',
        value: telegram!,
        isLink: true,
        onTap: () => _launchUri(context, Uri.parse('https://t.me/$handle')),
      ));
    }

    if (companyUrl != null && companyUrl!.trim().isNotEmpty) {
      final cleanUrl = companyUrl!.trim();
      final host = Uri.tryParse(cleanUrl)?.host.replaceFirst('www.', '') ?? cleanUrl;
      addRow(_InfoRow(
        icon: Icons.language_rounded,
        label: l10n.t('Company Website', 'គេហទំព័រក្រុមហ៊ុន'),
        value: host.isNotEmpty ? host : cleanUrl,
        isLink: true,
        onTap: () => _launchUri(context, Uri.parse(cleanUrl)),
      ));
    }

    final cleanSourceUrl = (sourceUrl != null && sourceUrl!.trim().isNotEmpty)
        ? sourceUrl!.trim()
        : null;
    final primaryLink = (applicationUrl != null && applicationUrl!.trim().isNotEmpty)
        ? applicationUrl!.trim()
        : cleanSourceUrl;
    if (primaryLink != null) {
      addRow(_InfoRow(
        icon: Icons.open_in_new_rounded,
        label: l10n.t('Application Portal', 'តំណភ្ជាប់ដាក់ពាក្យ'),
        value: _friendlyPortalLabel(primaryLink),
        isLink: true,
        onTap: () => _launchUri(context, Uri.parse(primaryLink)),
      ));
    }

    // Always show explicit Source Credit when the original post URL differs from the apply URL
    if (cleanSourceUrl != null && cleanSourceUrl != primaryLink) {
      final creditLabel = SourceAttributionHelper.formatSourceCredit(
        source: sourceName,
        sourceUrl: cleanSourceUrl,
      );
      addRow(_InfoRow(
        icon: Icons.verified_outlined,
        label: l10n.t('Original Source', 'ប្រភពដើម'),
        value: creditLabel,
        isLink: true,
        onTap: () => _launchUri(context, Uri.parse(cleanSourceUrl)),
      ));
    }

    if (rows.isEmpty) return const SizedBox.shrink();

    return SnowCapOverlay(
      borderRadius: 20,
      thickness: 4.4,
      horizontalInset: 14,
      seed: 173,
      child: Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: p.border),
        boxShadow: [
          BoxShadow(
            color: p.shadowColor,
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: p.accentSoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.contact_mail_outlined,
                  size: 18,
                  color: p.accent,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                context.l10n.applicationContact,
                style: AppTextStyles.h3.copyWith(
                  fontSize: 16.5,
                  fontWeight: FontWeight.w800,
                  color: p.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ...rows,
        ],
      ),
    ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final bool isLink;
  final VoidCallback? onTap;

  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
    this.isLink = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final content = Row(
      children: [
        Icon(icon, size: 18, color: p.textSecondary),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: AppTextStyles.caption.copyWith(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                  color: p.textSecondary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyles.body.copyWith(
                  fontSize: 13.8,
                  fontWeight: FontWeight.w700,
                  color: isLink ? p.accent : p.textPrimary,
                ),
              ),
            ],
          ),
        ),
        if (isLink)
          Icon(
            Icons.north_east_rounded,
            size: 16,
            color: p.accent,
          ),
      ],
    );

    if (onTap == null) return content;
    return PressScale(
      onTap: onTap!,
      pressedScale: 0.98,
      child: content,
    );
  }
}
