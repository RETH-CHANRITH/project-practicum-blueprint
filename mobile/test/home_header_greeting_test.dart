import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jobmatch_app/features/home/widgets/greeting_avatar_orb.dart';
import 'package:jobmatch_app/features/home/widgets/home_header.dart';
import 'package:jobmatch_app/features/home/widgets/orb_expressions.dart';

void main() {
  group('HomeHeader.greetingForUtc (Cambodia ICT UTC+7)', () {
    test('returns Good morning from 05:00 to 11:59 ICT', () {
      // 05:00 ICT == 22:00 UTC previous day
      expect(
        HomeHeader.greetingForUtc(DateTime.utc(2026, 12, 1, 22, 0)),
        'Good morning',
      );
      // 11:59 ICT == 04:59 UTC
      expect(
        HomeHeader.greetingForUtc(DateTime.utc(2026, 12, 2, 4, 59)),
        'Good morning',
      );
    });

    test('returns Good afternoon from 12:00 to 16:59 ICT', () {
      // 12:00 ICT == 05:00 UTC
      expect(
        HomeHeader.greetingForUtc(DateTime.utc(2026, 12, 2, 5, 0)),
        'Good afternoon',
      );
      // 16:59 ICT == 09:59 UTC
      expect(
        HomeHeader.greetingForUtc(DateTime.utc(2026, 12, 2, 9, 59)),
        'Good afternoon',
      );
    });

    test('returns Good evening from 17:00 to 20:59 ICT', () {
      // 17:00 ICT == 10:00 UTC
      expect(
        HomeHeader.greetingForUtc(DateTime.utc(2026, 12, 2, 10, 0)),
        'Good evening',
      );
      // 20:59 ICT == 13:59 UTC
      expect(
        HomeHeader.greetingForUtc(DateTime.utc(2026, 12, 2, 13, 59)),
        'Good evening',
      );
    });

    test('returns Good night from 21:00 to 04:59 ICT (including 01:18 ICT)', () {
      // 21:00 ICT == 14:00 UTC
      expect(
        HomeHeader.greetingForUtc(DateTime.utc(2026, 12, 2, 14, 0)),
        'Good night',
      );
      // 00:00 ICT == 17:00 UTC previous day
      expect(
        HomeHeader.greetingForUtc(DateTime.utc(2026, 12, 1, 17, 0)),
        'Good night',
      );
      // 01:18 ICT == 18:18 UTC previous day
      expect(
        HomeHeader.greetingForUtc(DateTime.utc(2026, 12, 1, 18, 18)),
        'Good night',
      );
      // 04:59 ICT == 21:59 UTC previous day
      expect(
        HomeHeader.greetingForUtc(DateTime.utc(2026, 12, 1, 21, 59)),
        'Good night',
      );
    });
  });

  testWidgets('HomeHeader renders greeting and disposes timer cleanly', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: HomeHeader(
            name: 'Sokha',
            location: 'Phnom Penh',
            onLocationTap: () {},
          ),
        ),
      ),
    );

    final expected = HomeHeader.greetingForUtc(DateTime.now().toUtc());
    expect(find.text(expected), findsOneWidget);
    expect(find.text('Sokha'), findsOneWidget);
    expect(find.text('Phnom Penh'), findsOneWidget);
    expect(find.byType(GreetingAvatarOrb), findsOneWidget);

    await tester.tap(find.byType(GreetingAvatarOrb));
    await tester.pump(const Duration(milliseconds: 240));
    await tester.tap(find.byType(GreetingAvatarOrb));
    await tester.pump(const Duration(milliseconds: 240));
    await tester.pump(const Duration(milliseconds: 240));

    // Replace widget tree to verify timers & tickers dispose cleanly.
    await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
    await tester.pump();
  });

  group('OrbExpressionSpec', () {
    test('covers all 16 expressions with positive eye dimensions', () {
      expect(OrbExpression.values.length, 16);
      for (final expression in OrbExpression.values) {
        final spec = OrbExpressionSpec.forExpression(expression);
        expect(spec.leftSize.width, greaterThan(0));
        expect(spec.leftSize.height, greaterThan(0));
        expect(spec.rightSize.width, greaterThan(0));
        expect(spec.rightSize.height, greaterThan(0));
      }
    });

    test('lerp smoothly interpolates endpoints and midpoint', () {
      final a = OrbExpressionSpec.forExpression(OrbExpression.happy);
      final b = OrbExpressionSpec.forExpression(OrbExpression.scared);

      expect(OrbExpressionSpec.lerp(a, b, 0.0), a);
      expect(OrbExpressionSpec.lerp(a, b, 1.0), b);

      final mid = OrbExpressionSpec.lerp(a, b, 0.5);
      expect(
        mid.leftSize.height,
        closeTo((a.leftSize.height + b.leftSize.height) / 2, 1e-6),
      );
      expect(
        mid.leftOffset.dy,
        closeTo((a.leftOffset.dy + b.leftOffset.dy) / 2, 1e-6),
      );
    });
  });
}
