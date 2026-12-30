import 'package:flutter/material.dart';
import 'package:fieldops_flutter/app.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('shows the local-first technician job dashboard', (tester) async {
    await tester.pumpWidget(const FieldOpsApp());
    await tester.pumpAndSettle();

    expect(find.text('FIELDOPS'), findsOneWidget);
    expect(find.text('Northstar Dental'), findsOneWidget);
    expect(find.text('Saved on this device'), findsOneWidget);
  });

  testWidgets('opens a job and shows its required checklist', (tester) async {
    await tester.pumpWidget(const FieldOpsApp());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Northstar Dental'));
    await tester.pumpAndSettle();

    expect(find.text('FO-1042'), findsOneWidget);
    expect(find.text('Complete safety check'), findsOneWidget);
    expect(find.text('Start job'), findsOneWidget);
  });

  testWidgets('starts and completes a job after required checks', (
    tester,
  ) async {
    await tester.pumpWidget(const FieldOpsApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Northstar Dental'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Start job'));
    await tester.pumpAndSettle();
    expect(find.text('In progress'), findsOneWidget);

    final checkboxes = find.byType(Checkbox);
    for (var index = 0; index < 3; index++) {
      await tester.ensureVisible(checkboxes.at(index));
      await tester.tap(checkboxes.at(index));
      await tester.pumpAndSettle();
      if (index < 2) {
        expect(find.text('Complete job'), findsNothing);
      }
    }
    expect(find.text('Complete job'), findsOneWidget);

    await tester.tap(find.text('Complete job'));
    await tester.pumpAndSettle();
    expect(find.text('Completed'), findsOneWidget);
  });
}
