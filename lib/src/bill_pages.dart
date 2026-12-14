import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import 'app.dart';
import 'data/local_store.dart';
import 'domain/validation.dart';
import 'ird/ird_enrollment_page.dart';
import 'models.dart';
import 'ocr/bill_ocr.dart';
import 'services/firebase_service.dart';
import 'theme.dart';
import 'widgets/zoomable_image.dart';

String statusLabel(Copy copy, EnrollmentStatus status) => switch (status) {
      EnrollmentStatus.submitted => copy.t('सक्रिय', 'Active'),
      EnrollmentStatus.rejected => copy.t('अस्वीकृत', 'Rejected'),
      EnrollmentStatus.uncertain => copy.t('पुष्टि बाँकी', 'Unconfirmed'),
      EnrollmentStatus.winner => copy.t('विजेता', 'Winner'),
      EnrollmentStatus.notSelected => copy.t('नपरेको', 'Not selected'),
      EnrollmentStatus.draft => copy.t('मस्यौदा', 'Draft'),
      EnrollmentStatus.submitting => copy.t('पेश हुँदै', 'Submitting'),
    };

Color statusAccent(BuildContext context, EnrollmentStatus status) {
  final colors = StatusColors.of(context);
  return switch (status) {
    EnrollmentStatus.submitted => colors.success,
    EnrollmentStatus.winner => colors.gold,
    EnrollmentStatus.rejected => Theme.of(context).colorScheme.error,
    EnrollmentStatus.uncertain ||
    EnrollmentStatus.submitting ||
    EnrollmentStatus.draft =>
      colors.warning,
    EnrollmentStatus.notSelected => colors.neutral,
  };
}

IconData statusIcon(EnrollmentStatus status) => switch (status) {
      EnrollmentStatus.submitted => Icons.check_circle,
      EnrollmentStatus.winner => Icons.emoji_events,
      EnrollmentStatus.rejected => Icons.cancel,
      EnrollmentStatus.uncertain ||
      EnrollmentStatus.submitting ||
      EnrollmentStatus.draft =>
        Icons.schedule,
      EnrollmentStatus.notSelected => Icons.remove_circle_outline,
    };

/// Asks for confirmation, then deletes the bill and its local photo.
Future<bool> confirmAndDeleteBill(BuildContext context, LocalStore store,
    BillEntry bill, AppLanguage language) async {
  final copy = Copy(language);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      icon: const Icon(Icons.delete_outline),
      title: Text(copy.t('बिल मेटाउने?', 'Delete saved bill?')),
      content: Text(copy.t('यस फोनबाट बिलको फोटो र विवरण स्थायी रूपमा हट्नेछ।',
          'The photo and details will be permanently removed from this phone.')),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(copy.t('रद्द गर्नुहोस्', 'Cancel'))),
        FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.error,
                foregroundColor: Theme.of(context).colorScheme.onError,
                minimumSize: const Size(64, 44)),
            onPressed: () => Navigator.pop(context, true),
            child: Text(copy.t('मेटाउनुहोस्', 'Delete'))),
      ],
    ),
  );
  if (confirmed != true) return false;
  await store.deleteBill(bill);
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(copy.t('बिल मेटाइयो', 'Bill deleted'))));
  }
  return true;
}

/// Opens the details page; returns true when the bill was deleted there.
Future<bool> openBillDetails(BuildContext context, BillEntry bill,
    AppLanguage language, LocalStore store) async {
  final deleted = await Navigator.push<bool>(
    context,
    MaterialPageRoute(
      builder: (_) =>
          BillDetailsPage(bill: bill, language: language, store: store),
    ),
  );
  return deleted == true;
}

/// Picks a bill photo and returns its path, or null when cancelled.
typedef BillImagePicker = Future<String?> Function(ImageSource source);

Future<String?> _pickWithImagePicker(ImageSource source) async {
  final image = await ImagePicker()
      .pickImage(source: source, imageQuality: 88, maxWidth: 2200);
  return image?.path;
}

class BillEntryPage extends StatefulWidget {
  const BillEntryPage(
      {super.key,
      required this.profile,
      required this.language,
      required this.store,
      required this.firebase,
      this.ocrService = const BillOcrService(),
      this.initialSource,
      this.pickImage = _pickWithImagePicker,
      this.now});
  final UserProfile profile;
  final AppLanguage language;
  final LocalStore store;
  final FirebaseService firebase;
  final BillOcrService ocrService;

  /// Opens the camera or gallery immediately when the page appears.
  final ImageSource? initialSource;
  final BillImagePicker pickImage;
  final DateTime? now;

  @override
  State<BillEntryPage> createState() => _BillEntryPageState();
}

enum _BillDateSource { today, ocr, user }

String formatBillDate(DateTime date) {
  final year = date.year.toString().padLeft(4, '0');
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  return [year, month, day].join('-');
}

class _BillEntryPageState extends State<BillEntryPage> {
  final _formKey = GlobalKey<FormState>();
  final _billNumber = TextEditingController();
  final _pan = TextEditingController();
  late final TextEditingController _date;
  final _amount = TextEditingController();
  final _digitalCoupon = TextEditingController();
  PaymentMethod _payment = PaymentMethod.cash;
  String? _photoPath;
  var _busy = false;
  var _scanning = false;
  var _ocrState = _BillOcrState.idle;
  var _billNumberScanned = false;
  var _panScanned = false;
  var _dateSource = _BillDateSource.today;
  var _amountScanned = false;
  var _scanGeneration = 0;

  Copy get _copy => Copy(widget.language);

  DateTime get _today => DateUtils.dateOnly(widget.now ?? DateTime.now());

  bool get _dateScanned => _dateSource == _BillDateSource.ocr;

  @override
  void initState() {
    super.initState();
    _date = TextEditingController(text: formatBillDate(_today));
    final source = widget.initialSource;
    if (source != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _choosePhoto(source);
      });
    }
  }

  @override
  void dispose() {
    _billNumber.dispose();
    _pan.dispose();
    _date.dispose();
    _amount.dispose();
    _digitalCoupon.dispose();
    super.dispose();
  }

  void _showMessage(String message) => ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(message)));

  Future<void> _choosePhoto(ImageSource source) async {
    final imagePath = await widget.pickImage(source);
    if (imagePath == null || !mounted) return;

    final generation = ++_scanGeneration;
    setState(() {
      if (_billNumberScanned) {
        _billNumber.clear();
        _billNumberScanned = false;
      }
      if (_panScanned) {
        _pan.clear();
        _panScanned = false;
      }
      if (_dateSource == _BillDateSource.ocr) {
        _date.text = formatBillDate(_today);
        _dateSource = _BillDateSource.today;
      }
      if (_amountScanned) {
        _amount.clear();
        _amountScanned = false;
      }
      _photoPath = imagePath;
      _scanning = true;
      _ocrState = _BillOcrState.scanning;
    });

    try {
      final result = await widget.ocrService.scan(imagePath);
      if (!mounted || generation != _scanGeneration) return;
      setState(() {
        if (_billNumber.text.trim().isEmpty && result.billNumber != null) {
          _billNumber.text = result.billNumber!;
          _billNumberScanned = true;
        }
        if (_pan.text.trim().isEmpty && result.panNumber != null) {
          _pan.text = result.panNumber!;
          _panScanned = true;
        }
        if (_dateSource == _BillDateSource.today && result.billDateAd != null) {
          _date.text = result.billDateAd!;
          _dateSource = _BillDateSource.ocr;
        }
        if (_amount.text.trim().isEmpty && result.totalAmount != null) {
          _amount.text = result.totalAmount!;
          _amountScanned = true;
        }
        _scanning = false;
        _ocrState =
            result.detectedFieldCount == BillOcrResult.detectableFieldCount
                ? _BillOcrState.complete
                : result.detectedFieldCount > 0
                    ? _BillOcrState.partial
                    : _BillOcrState.failed;
      });
    } catch (_) {
      if (!mounted || generation != _scanGeneration) return;
      setState(() {
        _scanning = false;
        _ocrState = _BillOcrState.failed;
      });
    }
  }

  Future<void> _pickBillDate() async {
    final copy = _copy;
    final today = _today;
    final firstAllowedDate = DateTime(2000);
    final currentValue = DateTime.tryParse(_date.text.trim());
    final initialDate = currentValue != null &&
            !currentValue.isBefore(firstAllowedDate) &&
            !currentValue.isAfter(today)
        ? DateUtils.dateOnly(currentValue)
        : today;
    final selectedDate = await showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: firstAllowedDate,
      lastDate: today,
      currentDate: today,
      initialEntryMode: DatePickerEntryMode.calendar,
      helpText: copy.t('बिल मिति छान्नुहोस्', 'Select bill date'),
      cancelText: copy.t('रद्द गर्नुहोस्', 'Cancel'),
      confirmText: copy.t('छान्नुहोस्', 'Select'),
    );
    if (selectedDate == null || !mounted) return;
    setState(() {
      _date.text = formatBillDate(selectedDate);
      _dateSource = _BillDateSource.user;
    });
  }

  Future<void> _submit() async {
    final copy = _copy;
    if (_photoPath == null) {
      _showMessage(copy.t('पहिले बिलको फोटो खिच्नुहोस् वा छान्नुहोस्।',
          'Take or select a bill photo first.'));
      return;
    }
    if (!_formKey.currentState!.validate()) return;
    final date = DateTime.tryParse(_date.text.trim());
    if (date == null || date.isAfter(DateTime.now())) {
      _showMessage(copy.t('मान्य बिल मिति छान्नुहोस्।',
          'Enter a valid bill date in YYYY-MM-DD format.'));
      return;
    }
    if (_payment == PaymentMethod.cash && !widget.firebase.submissionEnabled) {
      _showMessage(copy.t(
          'IRD मा पेश गर्ने सुविधा अस्थायी रूपमा बन्द छ। तपाईंको बिल पठाइएको छैन।',
          'IRD submission is temporarily unavailable. Your bill was not sent.'));
      return;
    }
    setState(() => _busy = true);
    final retainedPath = await widget.store.retainPhoto(_photoPath!);
    var bill = await widget.store.saveBill(BillEntry(
      billNumber: _billNumber.text.trim(),
      sellerPan: _pan.text.trim(),
      billDate: date,
      amount: double.parse(_amount.text.replaceAll(',', '')),
      paymentMethod: _payment,
      imagePath: retainedPath,
      status: EnrollmentStatus.submitting,
      createdAt: DateTime.now(),
    ));
    if (!mounted) return;

    if (_payment == PaymentMethod.digital) {
      final coupon = normalizeCoupon(_digitalCoupon.text);
      bill = bill.copyWith(
        status: EnrollmentStatus.submitted,
        coupon: coupon.isEmpty ? null : coupon,
        serverMessage:
            'Digital payment saved. Enrollment is handled by the payment provider.',
      );
      await widget.store.updateBill(bill);
      if (coupon.isNotEmpty) {
        await widget.firebase.registerCoupon(coupon, nextDrawDate(date));
      }
      if (!mounted) return;
      await _showResultDialog(
        title: copy.t('डिजिटल बिल सुरक्षित भयो', 'Digital bill saved'),
        coupon: coupon.isEmpty ? null : coupon,
        message: coupon.isEmpty
            ? copy.t(
                'तपाईंको भुक्तानी प्रदायकले IRD दर्ता गर्छ। कुपन पछि थप्न सकिन्छ।',
                'Your payment provider handles IRD enrollment. You can save the coupon later when it is available.')
            : null,
      );
      if (mounted) Navigator.pop(context, true);
      return;
    }

    if (widget.firebase.externalBrowserFallback) {
      await launchUrl(Uri.parse(widget.firebase.portalUrl),
          mode: LaunchMode.externalApplication);
      bill = bill.copyWith(
          status: EnrollmentStatus.uncertain,
          serverMessage:
              'Complete and verify submission in the official browser.');
      await widget.store.updateBill(bill);
      if (mounted) Navigator.pop(context, true);
      return;
    }

    final result = await Navigator.push<IrdEnrollmentResult>(
        context,
        MaterialPageRoute(
            builder: (_) => IrdEnrollmentPage(
                bill: bill,
                profile: widget.profile,
                portalUrl: widget.firebase.portalUrl)));
    if (result == null) {
      bill = bill.copyWith(
          status: EnrollmentStatus.uncertain,
          serverMessage:
              'Submission was closed before a result was confirmed.');
    } else if (result.success && result.coupon != null) {
      bill = bill.copyWith(
          status: EnrollmentStatus.submitted,
          coupon: result.coupon,
          serverMessage: result.message);
      await widget.firebase.registerCoupon(result.coupon!, nextDrawDate(date));
    } else {
      bill = bill.copyWith(
          status: EnrollmentStatus.rejected,
          serverMessage: result.message ?? 'IRD rejected the enrollment.');
    }
    await widget.store.updateBill(bill);
    if (!mounted) return;
    setState(() => _busy = false);
    if (bill.status == EnrollmentStatus.submitted) {
      await _showResultDialog(
        title: copy.t('दर्ता सफल भयो', 'Enrollment successful'),
        coupon: bill.coupon,
        message: copy.t(
            'सक्कल बिल सुरक्षित राख्नुहोस्।', 'Keep the original paper bill.'),
      );
    } else {
      _showMessage(bill.serverMessage ??
          copy.t('पेश भएको पुष्टि हुन सकेन।',
              'Submission could not be verified.'));
    }
    if (mounted) Navigator.pop(context, true);
  }

  Future<void> _showResultDialog(
      {required String title, String? coupon, String? message}) {
    final copy = _copy;
    return showDialog<void>(
      context: context,
      builder: (context) {
        final theme = Theme.of(context);
        final status = StatusColors.of(context);
        return AlertDialog(
          icon: Icon(Icons.check_circle, color: status.success, size: 52),
          title: Text(title),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (coupon != null) ...[
                Text(copy.t('कुपन कोड', 'Coupon code'),
                    style: theme.textTheme.labelLarge),
                const SizedBox(height: 6),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  decoration: BoxDecoration(
                    color: status.successContainer,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: SelectableText(coupon,
                      style: theme.textTheme.titleLarge?.copyWith(
                          color: status.onSuccessContainer,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.2)),
                ),
                if (message != null) const SizedBox(height: 14),
              ],
              if (message != null) Text(message, textAlign: TextAlign.center),
            ],
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: Text(copy.t('ठीक छ', 'Done')),
            ),
          ],
        );
      },
    );
  }

  Widget? _scannedIcon(bool scanned) => scanned
      ? Tooltip(
          message: _copy.t('फोटोबाट पढिएको', 'Read from photo'),
          child: Icon(Icons.auto_awesome,
              color: Theme.of(context).colorScheme.primary),
        )
      : null;

  @override
  Widget build(BuildContext context) {
    final copy = _copy;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final locked = _busy;
    return Scaffold(
      appBar: AppBar(title: Text(copy.t('नयाँ बिल', 'New bill'))),
      body: Form(
        key: _formKey,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
              children: [
                _PhotoPanel(
                  photoPath: _photoPath,
                  language: widget.language,
                  onCamera:
                      locked ? null : () => _choosePhoto(ImageSource.camera),
                  onGallery:
                      locked ? null : () => _choosePhoto(ImageSource.gallery),
                ),
                if (_ocrState != _BillOcrState.idle) ...[
                  const SizedBox(height: 12),
                  _OcrStatusCard(state: _ocrState, language: widget.language),
                ],
                const SizedBox(height: 24),
                SectionHeader(copy.t('बिल विवरण', 'Bill details')),
                const SizedBox(height: 4),
                TextFormField(
                    controller: _billNumber,
                    decoration: InputDecoration(
                        labelText: copy.t('बिल नम्बर', 'Bill number'),
                        prefixIcon: const Icon(Icons.tag),
                        suffixIcon: _scannedIcon(_billNumberScanned)),
                    onChanged: (_) {
                      if (_billNumberScanned) {
                        setState(() => _billNumberScanned = false);
                      }
                    },
                    validator: (value) => (value ?? '').trim().isEmpty
                        ? copy.t(
                            'बिल नम्बर आवश्यक छ', 'Bill number is required')
                        : null),
                const SizedBox(height: 12),
                TextFormField(
                    controller: _pan,
                    decoration: InputDecoration(
                        labelText: copy.t('विक्रेताको PAN/VAT नम्बर',
                            'Seller PAN/VAT number'),
                        prefixIcon: const Icon(Icons.storefront_outlined),
                        suffixIcon: _scannedIcon(_panScanned)),
                    keyboardType: TextInputType.number,
                    onChanged: (_) {
                      if (_panScanned) setState(() => _panScanned = false);
                    },
                    validator: (value) => validatePan(value) == null
                        ? null
                        : copy.t('PAN/VAT नम्बर ९ अंकको हुनुपर्छ',
                            'PAN/VAT number must contain 9 digits')),
                const SizedBox(height: 12),
                TextFormField(
                    key: const Key('bill-date-field'),
                    controller: _date,
                    decoration: InputDecoration(
                        labelText: copy.t('बिल मिति (AD)', 'Bill date (AD)'),
                        hintText: 'YYYY-MM-DD',
                        helperText: DateTime.tryParse(_date.text) == null
                            ? null
                            : '${copy.t('वि.सं.', 'BS')} ${bsDate(DateTime.parse(_date.text))}',
                        prefixIcon: const Icon(Icons.event_outlined),
                        suffixIcon:
                            Row(mainAxisSize: MainAxisSize.min, children: [
                          if (_dateScanned) _scannedIcon(true)!,
                          IconButton(
                            tooltip: copy.t(
                                'बिल मिति छान्नुहोस्', 'Choose bill date'),
                            onPressed: locked ? null : _pickBillDate,
                            icon: const Icon(Icons.calendar_month_outlined),
                          ),
                        ])),
                    readOnly: true,
                    onTap: locked ? null : _pickBillDate,
                    validator: (value) {
                      final date = DateTime.tryParse(value ?? '');
                      if (date == null || date.isAfter(_today)) {
                        return copy.t(
                          'मान्य बिल मिति छान्नुहोस्',
                          'Choose a valid bill date',
                        );
                      }
                      return null;
                    }),
                const SizedBox(height: 12),
                TextFormField(
                    controller: _amount,
                    decoration: InputDecoration(
                        labelText: copy.t('जम्मा रकम', 'Total amount'),
                        prefixIcon: const Icon(Icons.payments_outlined),
                        prefixText: 'Rs ',
                        suffixIcon: _scannedIcon(_amountScanned)),
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) {
                      if (_amountScanned) {
                        setState(() => _amountScanned = false);
                      }
                    },
                    validator: (value) => validateAmount(value) == null
                        ? null
                        : copy.t('योग्य बिल रकम रु १०० भन्दा बढी हुनुपर्छ',
                            'Eligible bill amount must be more than Rs 100')),
                const SizedBox(height: 24),
                SectionHeader(copy.t('भुक्तानी', 'Payment')),
                const SizedBox(height: 4),
                SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<PaymentMethod>(
                    showSelectedIcon: false,
                    segments: [
                      ButtonSegment(
                          value: PaymentMethod.cash,
                          label: Text(copy.t('नगद', 'Cash')),
                          icon: const Icon(Icons.payments_outlined)),
                      ButtonSegment(
                          value: PaymentMethod.digital,
                          label: Text(copy.t('डिजिटल', 'Digital')),
                          icon: const Icon(Icons.qr_code))
                    ],
                    selected: {_payment},
                    onSelectionChanged: locked
                        ? null
                        : (value) => setState(() => _payment = value.first),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _payment == PaymentMethod.cash
                      ? copy.t(
                          'अर्को चरणमा आधिकारिक IRD फारम खुल्छ र तपाईंको विवरण भरिन्छ।',
                          'Next, the official IRD form opens with your details filled in.')
                      : copy.t(
                          'डिजिटल भुक्तानीका बिल भुक्तानी प्रदायकले नै दर्ता गर्छ।',
                          'Digital-payment bills are enrolled by your payment provider.'),
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: scheme.onSurfaceVariant),
                ),
                if (_payment == PaymentMethod.digital) ...[
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _digitalCoupon,
                    decoration: InputDecoration(
                      labelText: copy.t(
                          'कुपन कोड (वैकल्पिक)', 'Coupon code (optional)'),
                      helperText: copy.t(
                        'डिजिटल भुक्तानी प्रदायकले दिएको भए मात्र लेख्नुहोस्।',
                        'Enter it only if your payment provider supplied one.',
                      ),
                      prefixIcon:
                          const Icon(Icons.confirmation_number_outlined),
                    ),
                    textCapitalization: TextCapitalization.characters,
                  ),
                ],
                const SizedBox(height: 24),
                InfoBanner(
                  icon: Icons.verified_user_outlined,
                  message: copy.t(
                      'पेश गरेर, म यो विवरण सही छ र यो व्यक्तिगत खरिद हो भनी पुष्टि गर्छु।',
                      'By continuing, I confirm these details are accurate and this is a personal purchase.'),
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                    onPressed: _busy || _scanning ? null : _submit,
                    icon: _busy || _scanning
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2))
                        : Icon(_payment == PaymentMethod.digital
                            ? Icons.save_outlined
                            : Icons.arrow_forward),
                    label: Text(_payment == PaymentMethod.digital
                        ? copy.t('डिजिटल बिल सुरक्षित गर्नुहोस्',
                            'Save digital bill')
                        : copy.t('IRD मा पेश गर्नुहोस्', 'Continue to IRD'))),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PhotoPanel extends StatelessWidget {
  const _PhotoPanel({
    required this.photoPath,
    required this.language,
    required this.onCamera,
    required this.onGallery,
  });

  final String? photoPath;
  final AppLanguage language;
  final VoidCallback? onCamera;
  final VoidCallback? onGallery;

  @override
  Widget build(BuildContext context) {
    final copy = Copy(language);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    if (photoPath == null) {
      return Container(
        padding: const EdgeInsets.fromLTRB(20, 26, 20, 20),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: scheme.outlineVariant, width: 1.5),
        ),
        child: Column(children: [
          CircleAvatar(
            radius: 30,
            backgroundColor: scheme.primaryContainer,
            foregroundColor: scheme.onPrimaryContainer,
            child: const Icon(Icons.document_scanner_outlined, size: 30),
          ),
          const SizedBox(height: 14),
          Text(copy.t('बिलको फोटो थप्नुहोस्', 'Add a photo of the bill'),
              style: theme.textTheme.titleMedium, textAlign: TextAlign.center),
          const SizedBox(height: 4),
          Text(
              copy.t('विवरण तपाईंको फोनमै पढिन्छ। केही अपलोड हुँदैन।',
                  'Details are read on your phone. Nothing is uploaded.'),
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: scheme.onSurfaceVariant),
              textAlign: TextAlign.center),
          const SizedBox(height: 18),
          Row(children: [
            Expanded(
              child: FilledButton.icon(
                  onPressed: onCamera,
                  icon: const Icon(Icons.photo_camera_outlined),
                  label: Text(copy.t('क्यामेरा', 'Camera'))),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                  onPressed: onGallery,
                  icon: const Icon(Icons.photo_library_outlined),
                  label: Text(copy.t('ग्यालेरी', 'Gallery'))),
            ),
          ]),
        ]),
      );
    }
    return Column(children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: AspectRatio(
          aspectRatio: 4 / 3,
          child: ColoredBox(
            color: scheme.surfaceContainerHigh,
            child: ZoomableImage(
              image: FileImage(File(photoPath!)),
              labels: billImageLabels(language),
              fit: BoxFit.cover,
            ),
          ),
        ),
      ),
      const SizedBox(height: 4),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        TextButton.icon(
            onPressed: onCamera,
            icon: const Icon(Icons.photo_camera_outlined),
            label: Text(copy.t('फेरि खिच्नुहोस्', 'Retake'))),
        TextButton.icon(
            onPressed: onGallery,
            icon: const Icon(Icons.photo_library_outlined),
            label: Text(copy.t('ग्यालेरी', 'Gallery'))),
      ]),
    ]);
  }
}

enum _BillOcrState { idle, scanning, complete, partial, failed }

class _OcrStatusCard extends StatelessWidget {
  const _OcrStatusCard({required this.state, required this.language});

  final _BillOcrState state;
  final AppLanguage language;

  @override
  Widget build(BuildContext context) {
    final copy = Copy(language);
    final scheme = Theme.of(context).colorScheme;
    final status = StatusColors.of(context);
    final (icon, text, color, background) = switch (state) {
      _BillOcrState.scanning => (
          Icons.document_scanner_outlined,
          copy.t('बिल पढिँदैछ…', 'Reading bill…'),
          scheme.primary,
          scheme.primaryContainer.withValues(alpha: .45),
        ),
      _BillOcrState.complete => (
          Icons.auto_awesome,
          copy.t(
              'बिल नम्बर, PAN, मिति र जम्मा रकम भेटियो। कृपया जाँच गर्नुहोस्।',
              'Bill number, PAN, date and total were found. Please check them.'),
          status.success,
          status.successContainer,
        ),
      _BillOcrState.partial => (
          Icons.fact_check_outlined,
          copy.t('केही विवरण भेटियो। बाँकी विवरण आफैं भर्नुहोस्।',
              'Some details were found. Enter the remaining fields manually.'),
          status.warning,
          status.warningContainer,
        ),
      _BillOcrState.failed => (
          Icons.edit_note_outlined,
          copy.t('विवरण पढ्न सकिएन। कृपया आफैं भर्नुहोस्।',
              'Could not read the details. Please enter them manually.'),
          scheme.error,
          scheme.errorContainer.withValues(alpha: .5),
        ),
      _BillOcrState.idle => (
          Icons.document_scanner_outlined,
          '',
          scheme.primary,
          Colors.transparent,
        ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          if (state == _BillOcrState.scanning)
            SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2, color: color),
            )
          else
            Icon(icon, color: color),
          const SizedBox(width: 12),
          Expanded(child: Text(text)),
        ],
      ),
    );
  }
}

class BillsPage extends StatefulWidget {
  const BillsPage(
      {super.key,
      required this.language,
      required this.store,
      required this.active,
      required this.onActiveChanged,
      required this.onChanged});
  final AppLanguage language;
  final LocalStore store;
  final bool active;
  final ValueChanged<bool> onActiveChanged;
  final VoidCallback onChanged;

  @override
  State<BillsPage> createState() => _BillsPageState();
}

class _BillsPageState extends State<BillsPage> {
  late Future<List<BillEntry>> _bills = widget.store.getBills();

  void _changed() {
    setState(() => _bills = widget.store.getBills());
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final copy = Copy(widget.language);
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
        child: SizedBox(
          width: double.infinity,
          child: SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(
                    value: true,
                    icon: const Icon(Icons.confirmation_number_outlined),
                    label: Text(copy.t('सक्रिय', 'Active'))),
                ButtonSegment(
                    value: false,
                    icon: const Icon(Icons.history),
                    label: Text(copy.t('इतिहास', 'History')))
              ],
              selected: {widget.active},
              onSelectionChanged: (value) =>
                  widget.onActiveChanged(value.first)),
        ),
      ),
      Expanded(
          child: FutureBuilder<List<BillEntry>>(
        future: _bills,
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final bills = snapshot.data!
              .where((bill) => bill.isActive == widget.active)
              .toList();
          if (bills.isEmpty) {
            return _EmptyState(
              icon: widget.active
                  ? Icons.confirmation_number_outlined
                  : Icons.history,
              title: widget.active
                  ? copy.t('अहिलेसम्म सक्रिय कुपन छैन', 'No active coupons yet')
                  : copy.t('इतिहास खाली छ', 'Nothing in history'),
              message: widget.active
                  ? copy.t('IRD मा दर्ता भएका बिल कुपन कोडसहित यहाँ देखिन्छन्।',
                      'Bills enrolled with IRD appear here with their coupon code.')
                  : copy.t(
                      'अस्वीकृत, पुष्टि बाँकी र पुराना बिल यहाँ देखिन्छन्।',
                      'Rejected, unconfirmed and past bills appear here.'),
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 96),
            itemCount: bills.length,
            itemBuilder: (context, index) {
              final bill = bills[index];
              return BillCard(
                bill: bill,
                language: widget.language,
                onTap: () async {
                  final deleted = await openBillDetails(
                      context, bill, widget.language, widget.store);
                  if (deleted) _changed();
                },
                onDelete: () async {
                  final deleted = await confirmAndDeleteBill(
                      context, widget.store, bill, widget.language);
                  if (deleted) _changed();
                },
              );
            },
          );
        },
      )),
    ]);
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState(
      {required this.icon, required this.title, required this.message});

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 96,
            height: 96,
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHigh,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 44, color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 18),
          Text(title,
              style: theme.textTheme.titleMedium, textAlign: TextAlign.center),
          const SizedBox(height: 6),
          Text(message,
              style: theme.textTheme.bodyMedium
                  ?.copyWith(color: scheme.onSurfaceVariant),
              textAlign: TextAlign.center),
        ]),
      ),
    );
  }
}

class StatusPill extends StatelessWidget {
  const StatusPill({super.key, required this.status, required this.language});

  final EnrollmentStatus status;
  final AppLanguage language;

  @override
  Widget build(BuildContext context) {
    final accent = statusAccent(context, status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: accent.withValues(
            alpha: Theme.of(context).brightness == Brightness.dark ? .18 : .12),
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(statusIcon(status), size: 14, color: accent),
        const SizedBox(width: 5),
        Text(statusLabel(Copy(language), status),
            style: TextStyle(
                color: accent, fontSize: 12, fontWeight: FontWeight.w800)),
      ]),
    );
  }
}

class BillCard extends StatelessWidget {
  const BillCard({
    super.key,
    required this.bill,
    required this.language,
    required this.onTap,
    required this.onDelete,
  });

  final BillEntry bill;
  final AppLanguage language;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final copy = Copy(language);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final digital = bill.paymentMethod == PaymentMethod.digital;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: ZoomableImage(
                  image: FileImage(File(bill.imagePath)),
                  labels: billImageLabels(language),
                  width: 62,
                  height: 74,
                  fit: BoxFit.cover,
                  showExpandIcon: false,
                  errorBuilder: (_, __, ___) => Container(
                    width: 62,
                    height: 74,
                    color: scheme.surfaceContainerHigh,
                    child: Icon(Icons.receipt_long,
                        color: scheme.onSurfaceVariant),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      StatusPill(status: bill.status, language: language),
                      const SizedBox(width: 8),
                      Icon(digital ? Icons.qr_code : Icons.payments_outlined,
                          size: 16, color: scheme.onSurfaceVariant),
                    ]),
                    const SizedBox(height: 8),
                    Text(
                      bill.coupon ??
                          copy.t('बिल #${bill.billNumber}',
                              'Bill #${bill.billNumber}'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          letterSpacing: bill.coupon == null ? 0 : .8),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${formatRupees(bill.amount)}  ·  ${displayDate(bill.billDate, language)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium
                          ?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                tooltip: copy.t('थप विकल्प', 'More options'),
                onSelected: (value) {
                  if (value == 'delete') onDelete();
                },
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'delete',
                    child: Row(children: [
                      const Icon(Icons.delete_outline),
                      const SizedBox(width: 10),
                      Text(copy.t('मेटाउनुहोस्', 'Delete')),
                    ]),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class BillDetailsPage extends StatelessWidget {
  const BillDetailsPage({
    super.key,
    required this.bill,
    required this.language,
    this.store,
  });

  final BillEntry bill;
  final AppLanguage language;

  /// When provided, the page offers a delete action.
  final LocalStore? store;

  @override
  Widget build(BuildContext context) {
    final copy = Copy(language);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final accent = statusAccent(context, bill.status);
    final digital = bill.paymentMethod == PaymentMethod.digital;
    final paymentLabel =
        digital ? copy.t('डिजिटल', 'Digital') : copy.t('नगद', 'Cash');
    return Scaffold(
      appBar: AppBar(
        title: Text(copy.t('बिल विवरण', 'Bill details')),
        actions: [
          if (store != null)
            IconButton(
              tooltip: copy.t('मेटाउनुहोस्', 'Delete'),
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                final deleted =
                    await confirmAndDeleteBill(context, store!, bill, language);
                if (deleted && context.mounted) Navigator.pop(context, true);
              },
            ),
          const SizedBox(width: 6),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: dark ? .14 : .08),
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: accent.withValues(alpha: .3)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  StatusPill(status: bill.status, language: language),
                  const Spacer(),
                  Icon(digital ? Icons.qr_code : Icons.payments_outlined,
                      size: 18, color: scheme.onSurfaceVariant),
                  const SizedBox(width: 6),
                  Text(paymentLabel,
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                ]),
                const SizedBox(height: 20),
                Text(
                  bill.coupon == null
                      ? copy.t('बिल नम्बर', 'Bill number')
                      : copy.t('कुपन कोड', 'Coupon code'),
                  style: theme.textTheme.labelLarge
                      ?.copyWith(color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 4),
                Row(children: [
                  Expanded(
                    child: SelectableText(
                      bill.coupon ?? bill.billNumber,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w900,
                        letterSpacing: bill.coupon == null ? 0 : 1.2,
                      ),
                    ),
                  ),
                  if (bill.coupon != null)
                    IconButton.filledTonal(
                      tooltip: copy.t('कुपन कपी गर्नुहोस्', 'Copy coupon'),
                      icon: const Icon(Icons.copy_rounded, size: 20),
                      onPressed: () async {
                        await Clipboard.setData(
                            ClipboardData(text: bill.coupon!));
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                              content: Text(
                                  copy.t('कुपन कपी भयो', 'Coupon copied'))));
                        }
                      },
                    ),
                ]),
                const SizedBox(height: 16),
                Wrap(spacing: 20, runSpacing: 8, children: [
                  _HeaderFact(
                      icon: Icons.payments_outlined,
                      value: formatRupees(bill.amount)),
                  _HeaderFact(
                      icon: Icons.event_outlined,
                      value: displayDate(bill.billDate, language)),
                ]),
              ],
            ),
          ),
          const SizedBox(height: 16),
          SectionHeader(copy.t('बिलको फोटो', 'Bill photo'),
              action: Text(copy.t('पूरा हेर्न थिच्नुहोस्', 'Tap to enlarge'),
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: scheme.onSurfaceVariant))),
          ClipRRect(
            borderRadius: BorderRadius.circular(22),
            child: AspectRatio(
              aspectRatio: 4 / 3,
              child: ColoredBox(
                color: scheme.surfaceContainerHigh,
                child: ZoomableImage(
                  image: FileImage(File(bill.imagePath)),
                  labels: billImageLabels(language),
                  width: double.infinity,
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => Center(
                      child: Icon(Icons.broken_image,
                          size: 64, color: scheme.onSurfaceVariant)),
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),
          SectionHeader(copy.t('खरिद विवरण', 'Purchase details')),
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Column(
                children: [
                  _DetailRow(
                      icon: Icons.tag,
                      label: copy.t('बिल नम्बर', 'Bill number'),
                      value: bill.billNumber),
                  _DetailRow(
                      icon: Icons.storefront_outlined,
                      label: copy.t('विक्रेता PAN/VAT', 'Seller PAN/VAT'),
                      value: bill.sellerPan),
                  _DetailRow(
                      icon: Icons.event_outlined,
                      label: copy.t('बिल मिति', 'Bill date'),
                      value:
                          '${formatBillDate(bill.billDate)}  ·  ${bsDate(bill.billDate)} BS'),
                  _DetailRow(
                      icon: Icons.payments_outlined,
                      label: copy.t('जम्मा रकम', 'Total amount'),
                      value: formatRupees(bill.amount)),
                  if (bill.isActive)
                    _DetailRow(
                        icon: Icons.event_available_outlined,
                        label: copy.t('ड्र अवधि', 'Draw period'),
                        value:
                            displayDate(nextDrawDate(bill.billDate), language)),
                  _DetailRow(
                      icon: Icons.schedule,
                      label: copy.t('सुरक्षित गरिएको', 'Saved'),
                      value:
                          bill.createdAt.toLocal().toString().substring(0, 16),
                      showDivider: false),
                ],
              ),
            ),
          ),
          if (bill.serverMessage?.trim().isNotEmpty == true) ...[
            const SizedBox(height: 16),
            InfoBanner(
              icon: Icons.info_outline,
              color: accent,
              background: accent.withValues(alpha: dark ? .14 : .08),
              message: bill.serverMessage!,
            ),
          ],
        ],
      ),
    );
  }
}

class _HeaderFact extends StatelessWidget {
  const _HeaderFact({required this.icon, required this.value});

  final IconData icon;
  final String value;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon,
              size: 18, color: Theme.of(context).colorScheme.onSurfaceVariant),
          const SizedBox(width: 6),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
        ],
      );
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.icon,
    required this.label,
    required this.value,
    this.showDivider = true,
  });

  final IconData icon;
  final String label;
  final String value;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: scheme.secondaryContainer.withValues(alpha: .7),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(icon, color: scheme.onSecondaryContainer, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label,
                        style: Theme.of(context)
                            .textTheme
                            .bodySmall
                            ?.copyWith(color: scheme.onSurfaceVariant)),
                    const SizedBox(height: 2),
                    SelectableText(value,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (showDivider) const Divider(height: 1, indent: 50),
      ],
    );
  }
}
