import 'package:flutter_test/flutter_test.dart';
import 'package:jobmatch_app/features/profile/models/profile_setup_options.dart';

void main() {
  group('Profile Setup <-> User Profile label & salary consistency', () {
    test('experience level labels stay identical across setup and profile', () {
      expect(ProfileSetupOptions.labelForExperience('entry'), 'Entry / Intern');
      expect(ProfileSetupOptions.labelForExperience('junior'), 'Junior');
      expect(ProfileSetupOptions.labelForExperience('mid'), 'Mid-Level');
      expect(ProfileSetupOptions.labelForExperience('senior'), 'Senior / Lead');
      expect(
        ProfileSetupOptions.labelForExperience('  SENIOR '),
        'Senior / Lead',
      );
      expect(
        ProfileSetupOptions.labelForExperience('team lead'),
        'Team Lead',
      );
      expect(
        ProfileSetupOptions.labelForExperience(''),
        'Entry / Intern',
      );
    });

    test('salary presets resolve exact max bounds and range labels', () {
      expect(ProfileSetupOptions.presetMaxForSalary(null), isNull);
      expect(ProfileSetupOptions.presetMaxForSalary(150), 250);
      expect(ProfileSetupOptions.presetMaxForSalary(250), 450);
      expect(ProfileSetupOptions.presetMaxForSalary(450), 800);
      expect(ProfileSetupOptions.presetMaxForSalary(800), 1200);
      expect(ProfileSetupOptions.presetMaxForSalary(333), isNull);

      expect(ProfileSetupOptions.labelForSalary(null), 'Any');
      expect(
        ProfileSetupOptions.labelForSalary(250, maxValue: 450),
        '\$250 - \$450',
      );
      expect(
        ProfileSetupOptions.formatSalaryRange(180, 280),
        '\$180 - \$280',
      );
      expect(ProfileSetupOptions.formatSalaryRange(600, null), '\$600+');
    });
  });
}
