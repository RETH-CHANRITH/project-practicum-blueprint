import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jobmatch_app/shared/models/season_atmosphere_mode.dart';
import 'package:jobmatch_app/shared/widgets/season_atmosphere_overlay.dart';
import 'package:jobmatch_app/shared/widgets/season_atmosphere_painter.dart';
import 'package:jobmatch_app/shared/widgets/snow_cap_overlay.dart';

void main() {
  group('SnowCapOverlay', () {
    for (final brightness in [Brightness.dark, Brightness.light]) {
      for (final mode in [
        SeasonAtmosphereMode.snow,
        SeasonAtmosphereMode.rainy,
        SeasonAtmosphereMode.dry,
        SeasonAtmosphereMode.off,
      ]) {
        testWidgets(
          'renders cleanly in ${mode.key} (${brightness.name}) without blocking taps',
          (tester) async {
            var tapped = false;
            final clock = ValueNotifier<double>(1.25);

            await tester.pumpWidget(
              MaterialApp(
                theme: ThemeData(brightness: brightness),
                home: Scaffold(
                  body: Center(
                    child: SizedBox(
                      width: 300,
                      height: 64,
                      child: SnowCapOverlay(
                        borderRadius: 22,
                        thickness: 4.8,
                        seed: 42,
                        overrideMode: mode,
                        elapsedOverride: clock,
                        child: GestureDetector(
                          onTap: () => tapped = true,
                          child: Container(
                            decoration: BoxDecoration(
                              color: brightness == Brightness.dark
                                  ? const Color(0xFF1E293B)
                                  : Colors.white,
                              borderRadius: BorderRadius.circular(22),
                            ),
                            alignment: Alignment.center,
                            child: const Text('How can I help you today?'),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );

            // Advance animation so snow accumulation completes smoothly
            await tester.pump(const Duration(milliseconds: 600));
            clock.value = 3.5;
            await tester.pump(const Duration(milliseconds: 16));

            expect(find.text('How can I help you today?'), findsOneWidget);
            await tester.tap(find.text('How can I help you today?'));
            expect(tapped, isTrue);

            clock.dispose();
          },
        );
      }
    }

    testWidgets('renders cleanly on circular dock buttons (borderRadius == half width)',
        (tester) async {
      final clock = ValueNotifier<double>(0.8);
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: Scaffold(
            body: Center(
              child: SnowCapOverlay(
                borderRadius: 33,
                thickness: 3.4,
                seed: 109,
                overrideMode: SeasonAtmosphereMode.snow,
                elapsedOverride: clock,
                child: const SizedBox(width: 66, height: 66),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 600));
      expect(tester.takeException(), isNull);
      clock.dispose();
    });
  });

  group('SeasonAtmospherePainter', () {
    for (final brightness in [Brightness.dark, Brightness.light]) {
      for (final mode in [
        SeasonAtmosphereMode.snow,
        SeasonAtmosphereMode.rainy,
        SeasonAtmosphereMode.dry,
        SeasonAtmosphereMode.off,
      ]) {
        testWidgets(
          'paints ${mode.key} (${brightness.name}) without error',
          (tester) async {
            await tester.pumpWidget(
              MaterialApp(
                home: Scaffold(
                  body: CustomPaint(
                    size: const Size(390, 844),
                    painter: SeasonAtmospherePainter(
                      mode: mode,
                      elapsedSeconds: 4.2,
                      intensity: 1.0,
                      isDark: brightness == Brightness.dark,
                    ),
                  ),
                ),
              ),
            );
            expect(tester.takeException(), isNull);
          },
        );
      }
    }

    testWidgets('SeasonAtmosphereBackdrop mounts inside Stack without ParentData error',
        (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: SeasonAtmosphereOverlay(
            child: Scaffold(
              body: Stack(
                children: [
                  SeasonAtmosphereBackdrop(),
                  Center(child: Text('Chat Sheet Body')),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('Chat Sheet Body'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
