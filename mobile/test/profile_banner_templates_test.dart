import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jobmatch_app/features/profile/widgets/profile_banner_templates.dart';
import 'package:jobmatch_app/features/profile/widgets/profile_hero_header.dart';

void main() {
  group('ProfileBannerTemplates Angkor Wat covers', () {
    test('registers 12 templates including Angkor Sunrise and Angkor Twilight assets', () {
      expect(ProfileBannerTemplates.all.length, 12);

      final sunrise = ProfileBannerTemplates.byKey('angkor_sunrise');
      final twilight = ProfileBannerTemplates.byKey('angkor_twilight');

      expect(sunrise.key, 'angkor_sunrise');
      expect(sunrise.isPhotoAsset, isTrue);
      expect(sunrise.assetPath, 'assets/images/banner_angkor_sunrise.jpg');
      expect(File(sunrise.assetPath!).existsSync(), isTrue);

      expect(twilight.key, 'angkor_twilight');
      expect(twilight.isPhotoAsset, isTrue);
      expect(twilight.assetPath, 'assets/images/banner_angkor_twilight.jpg');
      expect(File(twilight.assetPath!).existsSync(), isTrue);
    });

    for (final key in ['angkor_sunrise', 'angkor_twilight']) {
      testWidgets('ProfileHeroHeader renders $key cleanly without error', (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: ProfileHeroHeader(
                  fullName: 'RITH',
                  subtitle: 'Flutter Developer',
                  bannerTemplateKey: key,
                  onEditTap: () {},
                ),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 100));
        expect(find.text('RITH'), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  });
}
