import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kar_upahar/src/app.dart';
import 'package:kar_upahar/src/data/local_store.dart';
import 'package:kar_upahar/src/models.dart';
import 'package:kar_upahar/src/services/firebase_service.dart';
import 'package:kar_upahar/src/theme.dart';

const _profile = UserProfile(
  name: 'Sita Sharma',
  mobile: '9812345678',
  address: 'Lalitpur',
);

class _FakeStore extends LocalStore {
  _FakeStore(this.bills);

  final List<BillEntry> bills;

  @override
  Future<List<BillEntry>> getBills() async => bills;
}

BillEntry _bill(EnrollmentStatus status, {String? coupon}) => BillEntry(
      id: 1,
      billNumber: 'INV-1',
      sellerPan: '123456789',
      billDate: DateTime(2026, 12, 10),
      amount: 125000,
      paymentMethod: PaymentMethod.cash,
      imagePath: 'missing.jpg',
      status: status,
      coupon: coupon,
      createdAt: DateTime(2026, 12, 10),
    );

void main() {
  test('formats rupees with South Asian digit grouping', () {
    expect(formatRupees(0), 'Rs 0.00');
    expect(formatRupees(999.5), 'Rs 999.50');
    expect(formatRupees(1250), 'Rs 1,250.00');
    expect(formatRupees(125000), 'Rs 1,25,000.00');
    expect(formatRupees(12345678.9, decimals: false), 'Rs 1,23,45,679');
  });

  test('renders Devanagari digits only in Nepali', () {
    expect(const Copy(AppLanguage.ne).n(2083), '२०८३');
    expect(const Copy(AppLanguage.en).n(2083), '2083');
  });

  test('formats friendly English dates', () {
    expect(displayDate(DateTime(2026, 12, 16), AppLanguage.en), '16 Dec 2026');
  });

  test('maps theme preferences to Flutter theme modes', () {
    expect(themeModeFor(AppThemePreference.system), ThemeMode.system);
    expect(themeModeFor(AppThemePreference.light), ThemeMode.light);
    expect(themeModeFor(AppThemePreference.dark), ThemeMode.dark);
  });

  test('light and dark themes carry matching status colours', () {
    final light = buildAppTheme(Brightness.light);
    final dark = buildAppTheme(Brightness.dark);
    expect(light.colorScheme.brightness, Brightness.light);
    expect(dark.colorScheme.brightness, Brightness.dark);
    expect(light.extension<StatusColors>(), StatusColors.light);
    expect(dark.extension<StatusColors>(), StatusColors.dark);
  });

  testWidgets('home renders bills in dark mode without layout errors',
      (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(MaterialApp(
      theme: buildAppTheme(Brightness.light),
      darkTheme: buildAppTheme(Brightness.dark),
      themeMode: ThemeMode.dark,
      home: HomeShell(
        profile: _profile,
        language: AppLanguage.en,
        store: _FakeStore([
          _bill(EnrollmentStatus.submitted, coupon: 'ABCD-1234'),
          _bill(EnrollmentStatus.rejected),
        ]),
        firebase: FirebaseService(enabled: false),
        onLanguageChanged: (_) {},
        onProfileChanged: () {},
        now: DateTime(2026, 12, 14),
      ),
    ));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('16 Dec 2026'), findsOneWidget);
    expect(find.text('In 2 days'), findsOneWidget);
    expect(find.text('ABCD-1234'), findsOneWidget);
    expect(find.text('Recent bills'), findsOneWidget);
  });

  testWidgets('settings switches the theme preference', (tester) async {
    AppThemePreference? selected;
    await tester.pumpWidget(MaterialApp(
      home: SettingsPage(
        profile: _profile,
        language: AppLanguage.en,
        themePreference: AppThemePreference.system,
        store: _FakeStore(const []),
        firebase: FirebaseService(enabled: false),
        onLanguageChanged: (_) {},
        onThemeChanged: (value) => selected = value,
        onProfileChanged: () {},
      ),
    ));

    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(selected, AppThemePreference.dark);

    SegmentedButton<AppThemePreference> control = tester.widget(
      find.byWidgetPredicate(
          (widget) => widget is SegmentedButton<AppThemePreference>),
    );
    expect(control.selected, {AppThemePreference.dark});
  });
}
