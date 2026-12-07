import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jobmatch_app/features/home/widgets/filter_bottom_sheet.dart';

void main() {
  testWidgets(
    'FilterBottomSheet renders default chips and 3 + More buttons',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FilterBottomSheet(
              onApply: ({location, category, level}) {},
            ),
          ),
        ),
      );

      expect(find.text('Filter Jobs'), findsOneWidget);
      expect(find.text('Phnom Penh'), findsOneWidget);
      expect(find.text('Information Technology'), findsOneWidget);
      expect(find.text('Internship'), findsOneWidget);
      expect(find.text('More'), findsNWidgets(3));
    },
  );

  testWidgets(
    'tapping + More on Location lets user search Kandal and apply it',
    (tester) async {
      String? appliedLocation;
      String? appliedCategory;
      String? appliedLevel;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FilterBottomSheet(
              onApply: ({location, category, level}) {
                appliedLocation = location;
                appliedCategory = category;
                appliedLevel = level;
              },
            ),
          ),
        ),
      );

      await tester.tap(find.bySemanticsLabel('More locations'));
      await tester.pumpAndSettle();

      expect(find.text('Select Location'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Kandal');
      await tester.pumpAndSettle();

      await tester.tap(
        find.descendant(
          of: find.byType(Wrap),
          matching: find.text('Kandal'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Kandal'), findsOneWidget);
      expect(find.text('Apply Filters (1)'), findsOneWidget);

      await tester.tap(find.text('Apply Filters (1)'));
      await tester.pumpAndSettle();

      expect(appliedLocation, 'Kandal');
      expect(appliedCategory, 'All');
      expect(appliedLevel, 'All');
    },
  );

  testWidgets(
    'typing custom location Poipet adds custom chip and applies it',
    (tester) async {
      String? appliedLocation;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FilterBottomSheet(
              onApply: ({location, category, level}) {
                appliedLocation = location;
              },
            ),
          ),
        ),
      );

      await tester.tap(find.bySemanticsLabel('More locations'));
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField), 'Poipet');
      await tester.pumpAndSettle();

      await tester.tap(find.text('Use "Poipet"'));
      await tester.pumpAndSettle();

      expect(find.text('Poipet'), findsOneWidget);

      await tester.tap(find.text('Apply Filters (1)'));
      await tester.pumpAndSettle();

      expect(appliedLocation, 'Poipet');
    },
  );

  testWidgets('tapping Reset resets active filters back to All', (
    tester,
  ) async {
    String? appliedLocation;
    String? appliedCategory;
    String? appliedLevel;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: FilterBottomSheet(
            currentLocation: 'Kampot',
            currentCategory: 'Banking',
            currentLevel: 'Senior',
            onApply: ({location, category, level}) {
              appliedLocation = location;
              appliedCategory = category;
              appliedLevel = level;
            },
          ),
        ),
      ),
    );

    expect(find.text('Kampot'), findsOneWidget);
    expect(find.text('Banking'), findsOneWidget);
    expect(find.text('Apply Filters (3)'), findsOneWidget);

    await tester.tap(find.text('Reset'));
    await tester.pumpAndSettle();

    expect(find.text('Apply Filters'), findsOneWidget);

    await tester.tap(find.text('Apply Filters'));
    await tester.pumpAndSettle();

    expect(appliedLocation, 'All');
    expect(appliedCategory, 'All');
    expect(appliedLevel, 'All');
  });
}
