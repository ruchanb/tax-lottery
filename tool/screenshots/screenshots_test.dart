// Renders README screenshots in light and dark mode with sample data.
//
// Run from the repository root:
//   flutter test tool/screenshots/screenshots_test.dart
//
// Images are written to assets/screenshots/. Nothing touches a device or IRD.
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:kar_upahar/src/app.dart';
import 'package:kar_upahar/src/data/local_store.dart';
import 'package:kar_upahar/src/models.dart';
import 'package:kar_upahar/src/ocr/bill_ocr.dart';
import 'package:kar_upahar/src/services/firebase_service.dart';
import 'package:kar_upahar/src/theme.dart';

const _outputDir = 'assets/screenshots';
const _physicalSize = Size(1080, 2400);
const _pixelRatio = 2.75;
final _now = DateTime(2026, 12, 14, 10, 30);
const _fallbackFonts = ['Nirmala'];

const _profile = UserProfile(
  name: 'Sita Sharma',
  mobile: '9812345678',
  address: 'Lalitpur, Bagmati',
);

class _SampleStore extends LocalStore {
  _SampleStore(this.bills);

  final List<BillEntry> bills;

  @override
  Future<List<BillEntry>> getBills() async => bills;

  @override
  Future<UserProfile?> getProfile() async => _profile;
}

class _SampleFirebase extends FirebaseService {
  _SampleFirebase() : super(enabled: true);

  @override
  String get portalUrl => 'https://prize.ird.gov.np/';

  @override
  Future<List<Map<String, String>>> getWinners() async => const [
        {
          'coupon': 'Q9ZA-3HC7-82WE',
          'category': 'Second prize',
          'drawDate': '2026-12-01',
          'prizeAmount': '50000',
        },
        {
          'coupon': 'M2XR-77TP-0QKD',
          'category': 'First prize',
          'drawDate': '2026-12-01',
          'prizeAmount': '100000',
        },
        {
          'coupon': 'H8VN-41LS-6CZE',
          'category': 'Third prize',
          'drawDate': '2026-12-01',
          'prizeAmount': '25000',
        },
        {
          'coupon': 'T5GB-92WA-3JYU',
          'category': 'Third prize',
          'drawDate': '2026-12-01',
          'prizeAmount': '25000',
        },
      ];
}

class _SampleOcr extends BillOcrService {
  const _SampleOcr();

  @override
  Future<BillOcrResult> scan(String imagePath) async => const BillOcrResult(
        billNumber: 'INV-20871',
        panNumber: '609876543',
        billDateAd: '2026-12-13',
        totalAmount: '3,480.00',
      );
}

Future<void> _loadFonts() async {
  final flutterRoot = Platform.environment['FLUTTER_ROOT']!;
  final fonts = '$flutterRoot/bin/cache/artifacts/material_fonts';
  Future<ByteData> read(String path) async =>
      ByteData.sublistView(await File(path).readAsBytes());

  final roboto = FontLoader('Roboto');
  for (final weight in [
    'thin',
    'light',
    'regular',
    'medium',
    'bold',
    'black',
  ]) {
    roboto.addFont(read('$fonts/roboto-$weight.ttf'));
  }
  await roboto.load();
  await (FontLoader('MaterialIcons')
        ..addFont(read('$fonts/materialicons-regular.otf')))
      .load();
  // Devanagari glyphs for the Nepali screenshots (Windows ships Nirmala UI).
  const nirmala = 'C:/Windows/Fonts/Nirmala.ttc';
  if (File(nirmala).existsSync()) {
    await (FontLoader('Nirmala')..addFont(read(nirmala))).load();
  }
}

/// Draws a photographed-receipt style image so bill thumbnails look real.
Future<String> _writeReceipt(Directory dir, String name, String shop,
    String pan, String invoice, List<(String, String)> items, String total,
    {required Color table}) async {
  const width = 720.0, height = 960.0;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(
      const Rect.fromLTWH(0, 0, width, height), Paint()..color = table);
  final paper = RRect.fromRectAndRadius(
      const Rect.fromLTWH(110, 50, 500, 860), const Radius.circular(8));
  canvas.save();
  canvas.translate(width / 2, height / 2);
  canvas.rotate(-.025);
  canvas.translate(-width / 2, -height / 2);
  canvas.drawRRect(
      paper.shift(const Offset(8, 12)),
      Paint()
        ..color = Colors.black.withValues(alpha: .35)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14));
  canvas.drawRRect(paper, Paint()..color = const Color(0xfffbf9f3));

  var y = 90.0;
  void line(String text,
      {double size = 22,
      FontWeight weight = FontWeight.w400,
      TextAlign align = TextAlign.left,
      String? trailing}) {
    ui.Paragraph build(String value, TextAlign textAlign) {
      final builder = ui.ParagraphBuilder(ui.ParagraphStyle(
          textAlign: textAlign, fontFamily: 'Roboto', fontSize: size))
        ..pushStyle(ui.TextStyle(
            color: const Color(0xff2b2b2b),
            fontWeight: weight,
            fontFamily: 'Roboto',
            fontSize: size))
        ..addText(value);
      return builder.build()..layout(const ui.ParagraphConstraints(width: 420));
    }

    canvas.drawParagraph(build(text, align), Offset(150, y));
    if (trailing != null) {
      canvas.drawParagraph(build(trailing, TextAlign.right), Offset(150, y));
    }
    y += size * 1.6;
  }

  void rule() {
    final paint = Paint()
      ..color = const Color(0xff9a9a9a)
      ..strokeWidth = 2;
    for (var x = 150.0; x < 570; x += 14) {
      canvas.drawLine(Offset(x, y), Offset(x + 7, y), paint);
    }
    y += 22;
  }

  line(shop, size: 32, weight: FontWeight.w900, align: TextAlign.center);
  line('Kathmandu, Nepal', size: 20, align: TextAlign.center);
  line('PAN: $pan', size: 20, align: TextAlign.center);
  y += 8;
  line('TAX INVOICE',
      size: 24, weight: FontWeight.w700, align: TextAlign.center);
  rule();
  line('Invoice No: $invoice', size: 20);
  line('Date: 2083-08-28 (BS)', size: 20);
  rule();
  for (final (item, price) in items) {
    line(item, size: 21, trailing: price);
  }
  rule();
  line('TOTAL', size: 28, weight: FontWeight.w900, trailing: total);
  y += 30;
  line('Thank you! Visit again', size: 20, align: TextAlign.center);
  canvas.restore();

  final image =
      await recorder.endRecording().toImage(width.toInt(), height.toInt());
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  final file = File('${dir.path}/$name.png');
  await file.writeAsBytes(bytes!.buffer.asUint8List());
  return file.path;
}

late List<BillEntry> _bills;
late String _scanPhoto;

Future<void> _prepareSampleData() async {
  final dir = await Directory.systemTemp.createTemp('kar_upahar_shots');
  final groceries = await _writeReceipt(
      dir,
      'groceries',
      'Bhat-Bhateni Mart',
      '301234567',
      'BB-55102',
      [
        ('Basmati rice 5kg', '1,150.00'),
        ('Ghee 1L', '980.00'),
        ('Tea', '320.00')
      ],
      '2,450.00',
      table: const Color(0xff6d4c3d));
  final pharmacy = await _writeReceipt(
      dir,
      'pharmacy',
      'Sajilo Pharmacy',
      '602345118',
      'SP-0912',
      [('Vitamin C', '450.00'), ('Bandage', '230.50'), ('Syrup', '500.00')],
      '1,180.50',
      table: const Color(0xff3e4a5b));
  final electronics = await _writeReceipt(
      dir,
      'electronics',
      'Himal Electronics',
      '609988776',
      'HE-7741',
      [
        ('Rice cooker', '9,800.00'),
        ('Extension', '850.00'),
        ('Iron', '5,000.00')
      ],
      '15,650.00',
      table: const Color(0xff55604a));
  final cafe = await _writeReceipt(dir, 'cafe', 'Himalayan Java', '604411223',
      'HJ-20431', [('Cappuccino', '330.00'), ('Croissant', '310.00')], '640.00',
      table: const Color(0xff7a5a44));
  _scanPhoto = await _writeReceipt(
      dir,
      'scan',
      'Everest Hardware',
      '609876543',
      'INV-20871',
      [('Paint 4L', '2,200.00'), ('Brush set', '480.00'), ('Tape', '800.00')],
      '3,480.00',
      table: const Color(0xff4f3b33));

  BillEntry bill(int id, String number, String pan, DateTime date,
          double amount, EnrollmentStatus status, String photo,
          {String? coupon,
          PaymentMethod payment = PaymentMethod.cash,
          String? message}) =>
      BillEntry(
        id: id,
        billNumber: number,
        sellerPan: pan,
        billDate: date,
        amount: amount,
        paymentMethod: payment,
        imagePath: photo,
        status: status,
        coupon: coupon,
        serverMessage: message,
        createdAt: date.add(const Duration(hours: 14)),
      );

  _bills = [
    bill(1, 'BB-55102', '301234567', DateTime(2026, 12, 12), 2450,
        EnrollmentStatus.submitted, groceries,
        coupon: '8YQ2-K7MD-41PX'),
    bill(2, 'SP-0912', '602345118', DateTime(2026, 12, 9), 1180.5,
        EnrollmentStatus.submitted, pharmacy,
        coupon: 'D3RT-56NV-9KLA', payment: PaymentMethod.digital),
    bill(3, 'HE-7741', '609988776', DateTime(2026, 11, 30), 15650,
        EnrollmentStatus.submitted, electronics,
        coupon: 'Q9ZA-3HC7-82WE'),
    bill(4, 'HJ-20431', '604411223', DateTime(2026, 11, 28), 640,
        EnrollmentStatus.uncertain, cafe,
        message: 'Submission was closed before a result was confirmed.'),
  ];
}

/// Decodes the logo and every sample photo with real async I/O so widgets
/// find them already in the image cache (I/O never finishes in fake async).
Future<void> _precacheBills(WidgetTester tester) async {
  final providers = <ImageProvider<Object>>[
    const AssetImage('assets/images/app_logo.png'),
    for (final path in {..._bills.map((bill) => bill.imagePath), _scanPhoto})
      FileImage(File(path)),
  ];
  await tester.runAsync(() async {
    for (final provider in providers) {
      final done = Completer<void>();
      final stream = provider.resolve(ImageConfiguration.empty);
      late final ImageStreamListener listener;
      listener = ImageStreamListener((_, __) {
        if (!done.isCompleted) done.complete();
        stream.removeListener(listener);
      }, onError: (error, stack) {
        if (!done.isCompleted) done.completeError(error, stack);
      });
      stream.addListener(listener);
      await done.future;
    }
  });
}

final _boundaryKey = GlobalKey();

Future<void> _pumpScreen(
    WidgetTester tester, Brightness brightness, Widget home) async {
  // flutter_test draws shadows as solid outlines unless re-enabled;
  // _capture restores the default before the test ends.
  debugDisableShadows = false;
  await _precacheBills(tester);
  await tester.pumpWidget(RepaintBoundary(
    key: _boundaryKey,
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme:
          buildAppTheme(Brightness.light, fontFamilyFallback: _fallbackFonts),
      darkTheme:
          buildAppTheme(Brightness.dark, fontFamilyFallback: _fallbackFonts),
      themeMode:
          brightness == Brightness.dark ? ThemeMode.dark : ThemeMode.light,
      home: home,
    ),
  ));
  await tester.pumpAndSettle();
}

Future<void> _capture(WidgetTester tester, String name) async {
  await tester.pumpAndSettle();
  final boundary =
      _boundaryKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: _pixelRatio);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    await File('$_outputDir/$name.png')
        .writeAsBytes(bytes!.buffer.asUint8List());
  });
  debugDisableShadows = true;
}

HomeShell _home(int index, {AppLanguage language = AppLanguage.en}) =>
    HomeShell(
      profile: _profile,
      language: language,
      store: _SampleStore(_bills),
      firebase: _SampleFirebase(),
      onLanguageChanged: (_) {},
      onProfileChanged: () {},
      initialIndex: index,
      now: _now,
    );

void main() {
  setUpAll(() async {
    await _loadFonts();
    await _prepareSampleData();
    Directory(_outputDir).createSync(recursive: true);
  });

  for (final brightness in Brightness.values) {
    final suffix = brightness == Brightness.dark ? 'dark' : 'light';

    group('$suffix screenshots', () {
      setUp(() {
        final binding = TestWidgetsFlutterBinding.instance;
        binding.platformDispatcher.views.first
          ..physicalSize = _physicalSize
          ..devicePixelRatio = _pixelRatio
          ..padding = const FakeViewPadding(top: 24 * _pixelRatio)
          ..viewPadding = const FakeViewPadding(top: 24 * _pixelRatio);
      });
      tearDown(() {
        final view =
            TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
        view
          ..resetPhysicalSize()
          ..resetDevicePixelRatio()
          ..resetPadding()
          ..resetViewPadding();
      });

      testWidgets('home', (tester) async {
        await _pumpScreen(tester, brightness, _home(0));
        await _capture(tester, 'home-$suffix');
      });

      testWidgets('home in Nepali', (tester) async {
        await _pumpScreen(
            tester, brightness, _home(0, language: AppLanguage.ne));
        await _capture(tester, 'home-ne-$suffix');
      });

      testWidgets('bills', (tester) async {
        await _pumpScreen(tester, brightness, _home(1));
        await _capture(tester, 'bills-$suffix');
      });

      testWidgets('winners', (tester) async {
        await _pumpScreen(tester, brightness, _home(2));
        await _capture(tester, 'winners-$suffix');
      });

      testWidgets('bill details', (tester) async {
        await _pumpScreen(
            tester,
            brightness,
            BillDetailsPage(
                bill: _bills[2],
                language: AppLanguage.en,
                store: _SampleStore(_bills)));
        await _capture(tester, 'bill-details-$suffix');
      });

      testWidgets('bill entry with OCR', (tester) async {
        await _pumpScreen(
            tester,
            brightness,
            BillEntryPage(
              profile: _profile,
              language: AppLanguage.en,
              store: _SampleStore(_bills),
              firebase: _SampleFirebase(),
              ocrService: const _SampleOcr(),
              pickImage: (ImageSource _) async => _scanPhoto,
              now: _now,
            ));
        await tester.tap(find.text('Camera'));
        await tester.pumpAndSettle();
        await _capture(tester, 'bill-entry-$suffix');
      });

      testWidgets('digital bill', (tester) async {
        await _pumpScreen(
            tester,
            brightness,
            BillEntryPage(
              profile: _profile,
              language: AppLanguage.en,
              store: _SampleStore(_bills),
              firebase: _SampleFirebase(),
              ocrService: const _SampleOcr(),
              pickImage: (ImageSource _) async => _scanPhoto,
              now: _now,
            ));
        await tester.tap(find.text('Camera'));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(find.text('Digital'), 300,
            scrollable: find.byType(Scrollable).first);
        await tester.tap(find.text('Digital'));
        await tester.pumpAndSettle();
        await tester.enterText(
            find.widgetWithText(TextFormField, 'Coupon code (optional)'),
            'D3RT-56NV-9KLA');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();
        await tester.drag(find.byType(ListView), const Offset(0, -2000));
        await tester.pumpAndSettle();
        await _capture(tester, 'digital-bill-$suffix');
      });

      testWidgets('settings', (tester) async {
        await _pumpScreen(
            tester,
            brightness,
            SettingsPage(
              profile: _profile,
              language: AppLanguage.en,
              themePreference: brightness == Brightness.dark
                  ? AppThemePreference.dark
                  : AppThemePreference.light,
              store: _SampleStore(_bills),
              firebase: _SampleFirebase(),
              onLanguageChanged: (_) {},
              onThemeChanged: (_) {},
              onProfileChanged: () {},
            ));
        await _capture(tester, 'settings-$suffix');
      });
    });
  }
}
