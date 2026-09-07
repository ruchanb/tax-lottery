import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kar_upahar/src/app.dart';
import 'package:kar_upahar/src/data/local_store.dart';
import 'package:kar_upahar/src/models.dart';
import 'package:kar_upahar/src/services/firebase_service.dart';

void main() {
  testWidgets('bill date defaults to today and opens a date picker',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: BillEntryPage(
          profile: const UserProfile(
            name: 'Test user',
            mobile: '9812345678',
            address: 'Kathmandu',
          ),
          language: AppLanguage.en,
          store: LocalStore(),
          firebase: FirebaseService(enabled: false),
          now: DateTime(2026, 9, 7, 15, 30),
        ),
      ),
    );

    final dateFormField = find.byKey(const Key('bill-date-field'));
    TextField dateField = tester.widget(
      find.descendant(
        of: dateFormField,
        matching: find.byType(TextField),
      ),
    );
    expect(dateField.controller!.text, '2026-09-07');
    expect(dateField.readOnly, isTrue);

    await tester.tap(find.byTooltip('Choose bill date'));
    await tester.pumpAndSettle();
    expect(find.byType(DatePickerDialog), findsOneWidget);

    await tester.tap(find.text('5'));
    await tester.tap(find.text('Select'));
    await tester.pumpAndSettle();

    dateField = tester.widget(
      find.descendant(
        of: dateFormField,
        matching: find.byType(TextField),
      ),
    );
    expect(dateField.controller!.text, '2026-09-05');
  });

  test('formats bill dates with zero-padded ISO components', () {
    expect(formatBillDate(DateTime(2026, 2, 3)), '2026-02-03');
  });
}
