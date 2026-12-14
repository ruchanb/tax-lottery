import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:nepali_utils/nepali_utils.dart';
import 'package:url_launcher/url_launcher.dart';

import 'bill_pages.dart';
import 'data/local_store.dart';
import 'domain/validation.dart';
import 'models.dart';
import 'services/firebase_service.dart';
import 'settings_page.dart';
import 'theme.dart';
import 'widgets/zoomable_image.dart';

export 'bill_pages.dart';
export 'settings_page.dart';

class KarUpaharApp extends StatefulWidget {
  const KarUpaharApp({super.key, required this.store, required this.firebase});

  final LocalStore store;
  final FirebaseService firebase;

  @override
  State<KarUpaharApp> createState() => _KarUpaharAppState();
}

class _KarUpaharAppState extends State<KarUpaharApp> {
  AppLanguage _language = AppLanguage.ne;
  AppThemePreference _theme = AppThemePreference.system;
  UserProfile? _profile;
  var _ready = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final language = await widget.store.getLanguage();
    final theme = await widget.store.getThemePreference();
    final profile = await widget.store.getProfile();
    if (!mounted) return;
    setState(() {
      _language = language;
      _theme = theme;
      _profile = profile;
      _ready = true;
    });
  }

  Future<void> _reloadProfile() async {
    final profile = await widget.store.getProfile();
    if (mounted) setState(() => _profile = profile);
  }

  void _setLanguage(AppLanguage language) {
    if (_language == language) return;
    setState(() => _language = language);
    widget.store.saveLanguage(language);
  }

  void _setTheme(AppThemePreference preference) {
    if (_theme == preference) return;
    setState(() => _theme = preference);
    widget.store.saveThemePreference(preference);
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'Kar Upahar',
        theme: buildAppTheme(Brightness.light),
        darkTheme: buildAppTheme(Brightness.dark),
        themeMode: themeModeFor(_theme),
        home: !_ready
            ? const Scaffold(body: Center(child: CircularProgressIndicator()))
            : _profile == null
                ? ProfilePage(
                    language: _language,
                    onLanguageChanged: _setLanguage,
                    onSaved: (profile) async {
                      await widget.store.saveProfile(profile);
                      await _reloadProfile();
                    },
                  )
                : HomeShell(
                    profile: _profile!,
                    language: _language,
                    store: widget.store,
                    firebase: widget.firebase,
                    onLanguageChanged: _setLanguage,
                    onProfileChanged: _reloadProfile,
                    themePreference: _theme,
                    onThemeChanged: _setTheme,
                  ),
      );
}

ThemeMode themeModeFor(AppThemePreference preference) => switch (preference) {
      AppThemePreference.system => ThemeMode.system,
      AppThemePreference.light => ThemeMode.light,
      AppThemePreference.dark => ThemeMode.dark,
    };

class Copy {
  const Copy(this.language);
  final AppLanguage language;
  bool get ne => language == AppLanguage.ne;
  String t(String nepali, String english) => ne ? nepali : english;

  /// Renders digits in Devanagari when the Nepali UI is active.
  String n(Object value) {
    final text = value.toString();
    if (!ne) return text;
    const digits = ['०', '१', '२', '३', '४', '५', '६', '७', '८', '९'];
    return text.replaceAllMapped(
        RegExp(r'\d'), (match) => digits[int.parse(match[0]!)]);
  }
}

const _englishMonths = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// A friendly date: AD in English, Bikram Sambat in Nepali.
String displayDate(DateTime date, AppLanguage language) {
  if (language == AppLanguage.ne) {
    return NepaliDateFormat('d MMMM yyyy', Language.nepali)
        .format(date.toNepaliDateTime());
  }
  return '${date.day} ${_englishMonths[date.month - 1]} ${date.year}';
}

/// The Bikram Sambat date written with Latin digits, e.g. "2083 Bhadra 22".
String bsDate(DateTime date) =>
    NepaliDateFormat('yyyy MMMM d', Language.english)
        .format(date.toNepaliDateTime());

/// Formats rupees with South Asian digit grouping, e.g. Rs 1,25,000.00.
String formatRupees(double amount, {bool decimals = true}) {
  final fixed = amount.abs().toStringAsFixed(decimals ? 2 : 0);
  final parts = fixed.split('.');
  final whole = parts.first;
  String grouped;
  if (whole.length <= 3) {
    grouped = whole;
  } else {
    var rest = whole.substring(0, whole.length - 3);
    final groups = <String>[];
    while (rest.length > 2) {
      groups.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) groups.insert(0, rest);
    grouped = '${groups.join(',')},${whole.substring(whole.length - 3)}';
  }
  final sign = amount < 0 ? '-' : '';
  return 'Rs $sign$grouped${parts.length > 1 ? '.${parts[1]}' : ''}';
}

ZoomableImageLabels billImageLabels(AppLanguage language) {
  final copy = Copy(language);
  return ZoomableImageLabels(
    title: copy.t('बिलको फोटो', 'Bill photo'),
    open: copy.t('बिलको फोटो पूरा हेर्नुहोस्', 'Open bill photo'),
    zoomHint: copy.t(
      'जुम गर्न पिन्च वा दुई पटक थिच्नुहोस्',
      'Pinch or double-tap to zoom',
    ),
    resetZoom: copy.t('जुम रिसेट गर्नुहोस्', 'Reset zoom'),
  );
}

Future<void> openOfficialPortal(String url) =>
    launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);

class AppLogo extends StatelessWidget {
  const AppLogo({super.key, this.size = 72});

  final double size;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(size * .22),
        child: Image.asset(
          'assets/images/app_logo.png',
          width: size,
          height: size,
          fit: BoxFit.cover,
        ),
      );
}

/// A bold section title with an optional trailing action.
class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.action});

  final String title;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(children: [
          Expanded(
            child: Text(title,
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w800)),
          ),
          if (action != null) action!,
        ]),
      );
}

/// A tinted message banner for tips, warnings and notices.
class InfoBanner extends StatelessWidget {
  const InfoBanner({
    super.key,
    required this.icon,
    required this.message,
    this.title,
    this.color,
    this.background,
  });

  final IconData icon;
  final String? title;
  final String message;
  final Color? color;
  final Color? background;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = color ?? scheme.secondary;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: background ?? scheme.secondaryContainer.withValues(alpha: .55),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: accent),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (title != null) ...[
                  Text(title!,
                      style: Theme.of(context)
                          .textTheme
                          .titleSmall
                          ?.copyWith(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 3),
                ],
                Text(message, style: Theme.of(context).textTheme.bodyMedium),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class ProfilePage extends StatefulWidget {
  const ProfilePage({
    super.key,
    required this.language,
    required this.onLanguageChanged,
    required this.onSaved,
    this.initial,
  });

  final AppLanguage language;
  final ValueChanged<AppLanguage> onLanguageChanged;
  final ValueChanged<UserProfile> onSaved;
  final UserProfile? initial;

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _mobile;
  late final TextEditingController _address;
  late AppLanguage _language;

  bool get _editing => widget.initial != null;

  @override
  void initState() {
    super.initState();
    _name = TextEditingController(text: widget.initial?.name);
    _mobile = TextEditingController(text: widget.initial?.mobile);
    _address = TextEditingController(text: widget.initial?.address);
    _language = widget.language;
  }

  @override
  void didUpdateWidget(covariant ProfilePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.language != widget.language) {
      _language = widget.language;
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _mobile.dispose();
    _address.dispose();
    super.dispose();
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    widget.onSaved(UserProfile(
        name: _name.text.trim(),
        mobile: normalizeNepalMobile(_mobile.text),
        address: _address.text.trim()));
    if (_editing) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final copy = Copy(_language);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(_editing ? copy.t('प्रोफाइल', 'Profile') : ''),
        actions: [
          if (!_editing)
            SegmentedButton<AppLanguage>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: AppLanguage.ne, label: Text('ने')),
                ButtonSegment(value: AppLanguage.en, label: Text('EN')),
              ],
              selected: {_language},
              onSelectionChanged: (value) {
                setState(() => _language = value.first);
                widget.onLanguageChanged(value.first);
              },
            ),
          const SizedBox(width: 16),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!_editing) ...[
                      const Center(child: AppLogo(size: 84)),
                      const SizedBox(height: 20),
                      Text(
                          copy.t(
                              'कर उपहारमा स्वागत छ', 'Welcome to Kar Upahar'),
                          style: theme.textTheme.headlineSmall,
                          textAlign: TextAlign.center),
                      const SizedBox(height: 8),
                      Text(
                          copy.t(
                              'बिलको फोटो खिच्नुहोस्, विवरण आफैं भरिन्छ, र करदाता प्रोत्साहन उपहार कार्यक्रमका कुपन एकै ठाउँमा राख्नुहोस्।',
                              'Snap your bills, let the app fill in the details, and keep every Taxpayer Incentive Gift coupon in one place.'),
                          style: theme.textTheme.bodyLarge
                              ?.copyWith(color: scheme.onSurfaceVariant),
                          textAlign: TextAlign.center),
                      const SizedBox(height: 28),
                    ],
                    TextFormField(
                        controller: _name,
                        decoration: InputDecoration(
                            labelText: copy.t('पूरा नाम', 'Full name'),
                            prefixIcon: const Icon(Icons.person_outline)),
                        validator: (value) => validateName(value) == null
                            ? null
                            : copy.t(
                                'पूरा नाम लेख्नुहोस्', 'Enter your full name'),
                        textCapitalization: TextCapitalization.words,
                        textInputAction: TextInputAction.next),
                    const SizedBox(height: 14),
                    TextFormField(
                        controller: _mobile,
                        decoration: InputDecoration(
                            labelText: copy.t('मोबाइल नम्बर', 'Mobile number'),
                            prefixIcon: const Icon(Icons.phone_iphone),
                            prefixText: '+977 '),
                        keyboardType: TextInputType.phone,
                        validator: (value) => validateNepalMobile(value) == null
                            ? null
                            : copy.t('मान्य १० अंकको मोबाइल नम्बर लेख्नुहोस्',
                                'Enter a valid 10-digit Nepal mobile number'),
                        textInputAction: TextInputAction.next),
                    const SizedBox(height: 14),
                    TextFormField(
                        controller: _address,
                        decoration: InputDecoration(
                            labelText: copy.t('ठेगाना', 'Address'),
                            prefixIcon: const Icon(Icons.place_outlined)),
                        textCapitalization: TextCapitalization.words,
                        onFieldSubmitted: (_) => _save(),
                        validator: (value) => (value ?? '').trim().isEmpty
                            ? copy.t('ठेगाना आवश्यक छ', 'Address is required')
                            : null),
                    const SizedBox(height: 16),
                    InfoBanner(
                      icon: Icons.lock_outline,
                      message: copy.t(
                          'यो विवरण यस फोनमा मात्र रहन्छ र IRD फारम भर्न मात्र प्रयोग हुन्छ।',
                          'These details stay on this phone and are only used to fill the official IRD form.'),
                    ),
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: _save,
                      child: Text(_editing
                          ? copy.t(
                              'परिवर्तन सुरक्षित गर्नुहोस्', 'Save changes')
                          : copy.t('सुरु गर्नुहोस्', 'Get started')),
                    ),
                    if (!_editing) ...[
                      const SizedBox(height: 16),
                      Text(
                        copy.t('स्वतन्त्र एप — नेपाल सरकारको आधिकारिक एप होइन।',
                            'Independent app — not an official Government of Nepal service.'),
                        style: theme.textTheme.bodySmall
                            ?.copyWith(color: scheme.onSurfaceVariant),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class HomeShell extends StatefulWidget {
  const HomeShell({
    super.key,
    required this.profile,
    required this.language,
    required this.store,
    required this.firebase,
    required this.onLanguageChanged,
    required this.onProfileChanged,
    this.themePreference = AppThemePreference.system,
    this.onThemeChanged,
    this.initialIndex = 0,
    this.now,
  });

  final UserProfile profile;
  final AppLanguage language;
  final LocalStore store;
  final FirebaseService firebase;
  final ValueChanged<AppLanguage> onLanguageChanged;
  final VoidCallback onProfileChanged;
  final AppThemePreference themePreference;
  final ValueChanged<AppThemePreference>? onThemeChanged;
  final int initialIndex;
  final DateTime? now;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  late var _index = widget.initialIndex;
  var _billsActive = true;
  var _refresh = 0;

  void _reload() => setState(() => _refresh++);

  void _openBills({bool active = true}) {
    setState(() {
      _billsActive = active;
      _index = 1;
    });
  }

  Future<void> _addBill([ImageSource? source]) async {
    final changed = await Navigator.push<bool>(
        context,
        MaterialPageRoute(
            builder: (_) => BillEntryPage(
                profile: widget.profile,
                language: widget.language,
                store: widget.store,
                firebase: widget.firebase,
                initialSource: source)));
    if (changed == true) _reload();
  }

  void _openSettings() => Navigator.push(
      context,
      MaterialPageRoute(
          builder: (_) => SettingsPage(
                profile: widget.profile,
                language: widget.language,
                themePreference: widget.themePreference,
                store: widget.store,
                firebase: widget.firebase,
                onLanguageChanged: widget.onLanguageChanged,
                onThemeChanged: widget.onThemeChanged ?? (_) {},
                onProfileChanged: widget.onProfileChanged,
              )));

  @override
  Widget build(BuildContext context) {
    final pages = [
      DashboardPage(
          profile: widget.profile,
          language: widget.language,
          store: widget.store,
          firebase: widget.firebase,
          now: widget.now,
          refreshToken: _refresh,
          onChanged: _reload,
          onAddBill: _addBill,
          onSeeAllBills: _openBills,
          onActiveCouponsTap: _openBills),
      BillsPage(
          key: ValueKey(_refresh),
          language: widget.language,
          store: widget.store,
          active: _billsActive,
          onActiveChanged: (active) => setState(() => _billsActive = active),
          onChanged: _reload),
      WinnersPage(
          key: ValueKey('winners-$_refresh'),
          language: widget.language,
          firebase: widget.firebase,
          store: widget.store),
    ];
    final copy = Copy(widget.language);
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 4,
        leading: const Padding(
          padding: EdgeInsets.fromLTRB(14, 10, 6, 10),
          child: AppLogo(size: 36),
        ),
        title: Text(copy.t('कर उपहार', 'Kar Upahar')),
        actions: [
          IconButton(
            tooltip: copy.t('सेटिङ', 'Settings'),
            onPressed: _openSettings,
            icon: const Icon(Icons.settings_outlined),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: IndexedStack(index: _index, children: pages),
      floatingActionButton: _index == 1
          ? FloatingActionButton.extended(
              onPressed: () => _addBill(ImageSource.camera),
              icon: const Icon(Icons.add_a_photo_outlined),
              label: Text(copy.t('बिल थप्नुहोस्', 'Add bill')),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (value) => setState(() => _index = value),
        destinations: [
          NavigationDestination(
              icon: const Icon(Icons.home_outlined),
              selectedIcon: const Icon(Icons.home_rounded),
              label: copy.t('गृह', 'Home')),
          NavigationDestination(
              icon: const Icon(Icons.receipt_long_outlined),
              selectedIcon: const Icon(Icons.receipt_long),
              label: copy.t('बिलहरू', 'Bills')),
          NavigationDestination(
              icon: const Icon(Icons.emoji_events_outlined),
              selectedIcon: const Icon(Icons.emoji_events),
              label: copy.t('विजेता', 'Winners')),
        ],
      ),
    );
  }
}

class DashboardPage extends StatelessWidget {
  const DashboardPage({
    super.key,
    required this.profile,
    required this.language,
    required this.store,
    required this.firebase,
    required this.onChanged,
    required this.onActiveCouponsTap,
    this.onAddBill,
    this.onSeeAllBills,
    this.refreshToken = 0,
    this.now,
  });

  final UserProfile profile;
  final AppLanguage language;
  final LocalStore store;
  final FirebaseService firebase;
  final VoidCallback onChanged;
  final VoidCallback onActiveCouponsTap;
  final ValueChanged<ImageSource?>? onAddBill;
  final VoidCallback? onSeeAllBills;
  final int refreshToken;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final copy = Copy(language);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return FutureBuilder<List<BillEntry>>(
      future: store.getBills(),
      builder: (context, snapshot) {
        final bills = snapshot.data ?? const <BillEntry>[];
        final active = bills.where((bill) => bill.isActive).length;
        final total = bills.fold<double>(0, (sum, bill) => sum + bill.amount);
        final recent = bills.take(3).toList();
        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
          children: [
            Text(copy.t('नमस्ते,', 'Namaste,'),
                style: theme.textTheme.titleMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w500)),
            Text(profile.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.headlineMedium),
            const SizedBox(height: 18),
            _DrawHeroCard(
                language: language,
                today: DateUtils.dateOnly(now ?? DateTime.now()),
                onAddBill: onAddBill),
            const SizedBox(height: 14),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: _StatTile(
                      icon: Icons.confirmation_number_outlined,
                      value: copy.n(active),
                      label: copy.t('सक्रिय कुपन', 'Active coupons'),
                      onTap: onActiveCouponsTap,
                      highlight: true,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _StatTile(
                      icon: Icons.receipt_long_outlined,
                      value: copy.n(bills.length),
                      label: copy.t('सुरक्षित बिल', 'Saved bills'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _StatTile(
                      icon: Icons.shopping_bag_outlined,
                      value: copy.n(formatRupees(total, decimals: false)
                          .replaceFirst('Rs ', '')),
                      label: copy.t('जम्मा खरिद (रु)', 'Total spent (Rs)'),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            if (recent.isEmpty)
              _HowItWorks(language: language)
            else ...[
              SectionHeader(
                copy.t('हालका बिलहरू', 'Recent bills'),
                action: TextButton(
                  onPressed: () => onSeeAllBills?.call(),
                  child: Text(copy.t('सबै हेर्नुहोस्', 'See all')),
                ),
              ),
              for (final bill in recent)
                BillCard(
                  bill: bill,
                  language: language,
                  onTap: () async {
                    final changed =
                        await openBillDetails(context, bill, language, store);
                    if (changed) onChanged();
                  },
                  onDelete: () async {
                    final deleted = await confirmAndDeleteBill(
                        context, store, bill, language);
                    if (deleted) onChanged();
                  },
                ),
            ],
            const SizedBox(height: 16),
            InfoBanner(
              icon: Icons.lightbulb_outline,
              title: copy.t(
                  'सक्कल बिल सुरक्षित राख्नुहोस्', 'Keep the paper bill'),
              message: copy.t(
                  'पुरस्कार दाबी गर्न सक्कल बिल चाहिन्छ। फोटो मात्र पर्याप्त हुँदैन।',
                  'You need the original paper bill to claim a prize. A photograph alone is not sufficient.'),
            ),
          ],
        );
      },
    );
  }
}

class _DrawHeroCard extends StatelessWidget {
  const _DrawHeroCard(
      {required this.language, required this.today, this.onAddBill});

  final AppLanguage language;
  final DateTime today;
  final ValueChanged<ImageSource?>? onAddBill;

  @override
  Widget build(BuildContext context) {
    final copy = Copy(language);
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final draw = nextDrawDate(today);
    final days = draw.difference(today).inDays;
    const onHero = Colors.white;
    final heroAccent = dark ? const Color(0xff8f1124) : brandCrimson;
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: dark
              ? const [Color(0xff7c0f22), Color(0xff2a0d1d)]
              : const [Color(0xffd3143a), Color(0xff8a0c25)],
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            right: -18,
            bottom: 40,
            child: Icon(Icons.emoji_events,
                size: 150, color: onHero.withValues(alpha: .07)),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: onHero.withValues(alpha: .16),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.event_available,
                          size: 15, color: onHero),
                      const SizedBox(width: 6),
                      Text(copy.t('अर्को ड्र', 'Next draw'),
                          style: theme.textTheme.labelMedium?.copyWith(
                              color: onHero, fontWeight: FontWeight.w700)),
                    ]),
                  ),
                  const Spacer(),
                  Text(
                    days == 1
                        ? copy.t('भोलि', 'Tomorrow')
                        : copy.t('${copy.n(days)} दिन बाँकी', 'In $days days'),
                    style: theme.textTheme.labelLarge?.copyWith(color: onHero),
                  ),
                ]),
                const SizedBox(height: 14),
                Text(displayDate(draw, language),
                    style: theme.textTheme.headlineMedium
                        ?.copyWith(color: onHero, fontWeight: FontWeight.w900)),
                const SizedBox(height: 4),
                Text(
                  copy.t(
                      'रु १०० भन्दा बढीका योग्य बिल दर्ता गरेर यो ड्रको कुपन पाउनुहोस्।',
                      'Enroll eligible bills over Rs 100 to get a coupon for this draw.'),
                  style: theme.textTheme.bodyMedium
                      ?.copyWith(color: onHero.withValues(alpha: .85)),
                ),
                const SizedBox(height: 18),
                Row(children: [
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: onHero,
                        foregroundColor: heroAccent,
                      ),
                      onPressed: () => onAddBill?.call(ImageSource.camera),
                      icon: const Icon(Icons.document_scanner_outlined),
                      label: Text(copy.t('बिल स्क्यान', 'Scan bill')),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: onHero,
                        side: BorderSide(color: onHero.withValues(alpha: .6)),
                      ),
                      onPressed: () => onAddBill?.call(ImageSource.gallery),
                      icon: const Icon(Icons.photo_library_outlined),
                      label: Text(copy.t('ग्यालेरी', 'Gallery')),
                    ),
                  ),
                ]),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.icon,
    required this.value,
    required this.label,
    this.onTap,
    this.highlight = false,
  });

  final IconData icon;
  final String value;
  final String label;
  final VoidCallback? onTap;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final status = StatusColors.of(context);
    final accent = highlight ? status.success : scheme.onSurfaceVariant;
    return Card(
      margin: EdgeInsets.zero,
      color: highlight ? status.successContainer : null,
      shape: highlight
          ? RoundedRectangleBorder(borderRadius: BorderRadius.circular(20))
          : null,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 10, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Icon(icon, size: 20, color: accent),
                const Spacer(),
                if (onTap != null)
                  Icon(Icons.arrow_forward, size: 16, color: accent),
              ]),
              const SizedBox(height: 10),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(value,
                    style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w900,
                        color: highlight ? status.onSuccessContainer : null)),
              ),
              const SizedBox(height: 2),
              Text(label,
                  style: theme.textTheme.bodySmall?.copyWith(
                      color: highlight
                          ? status.onSuccessContainer
                          : scheme.onSurfaceVariant)),
            ],
          ),
        ),
      ),
    );
  }
}

class _HowItWorks extends StatelessWidget {
  const _HowItWorks({required this.language});

  final AppLanguage language;

  @override
  Widget build(BuildContext context) {
    final copy = Copy(language);
    final steps = [
      (
        Icons.photo_camera_outlined,
        copy.t('बिलको फोटो खिच्नुहोस्', 'Photograph the bill'),
        copy.t('PAN, मिति र रकम फोनमै पढिन्छ।',
            'PAN, date and total are read on your phone.'),
      ),
      (
        Icons.fact_check_outlined,
        copy.t('विवरण जाँच्नुहोस्', 'Check the details'),
        copy.t('अनिश्चित विवरण खाली छाडिन्छ।',
            'Anything uncertain is left blank for you.'),
      ),
      (
        Icons.verified_outlined,
        copy.t('IRD मा दर्ता गर्नुहोस्', 'Enroll with IRD'),
        copy.t('आधिकारिक पोर्टलबाट कुपन पाउनुहोस्।',
            'Get your coupon from the official portal.'),
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(copy.t('कसरी काम गर्छ', 'How it works')),
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(children: [
              for (final (index, step) in steps.indexed)
                ListTile(
                  leading: CircleAvatar(
                    backgroundColor:
                        Theme.of(context).colorScheme.primaryContainer,
                    foregroundColor:
                        Theme.of(context).colorScheme.onPrimaryContainer,
                    child: Text(copy.n(index + 1),
                        style: const TextStyle(fontWeight: FontWeight.w800)),
                  ),
                  title: Text(step.$2,
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(step.$3),
                  trailing: Icon(step.$1),
                ),
            ]),
          ),
        ),
      ],
    );
  }
}

class WinnersPage extends StatefulWidget {
  const WinnersPage({
    super.key,
    required this.language,
    required this.firebase,
    this.store,
  });

  final AppLanguage language;
  final FirebaseService firebase;
  final LocalStore? store;

  @override
  State<WinnersPage> createState() => _WinnersPageState();
}

class _WinnersPageState extends State<WinnersPage> {
  late Future<(List<Map<String, String>>, Set<String>)> _data = _load();

  Future<(List<Map<String, String>>, Set<String>)> _load() async {
    final winners = await widget.firebase.getWinners();
    final bills = await widget.store?.getBills() ?? const <BillEntry>[];
    final mine = {
      for (final bill in bills)
        if (bill.coupon != null) normalizeCoupon(bill.coupon!),
    };
    return (winners, mine);
  }

  Future<void> _refresh() async {
    final next = _load();
    setState(() => _data = next);
    await next.catchError((_) => (const <Map<String, String>>[], <String>{}));
  }

  @override
  Widget build(BuildContext context) {
    final copy = Copy(widget.language);
    final theme = Theme.of(context);
    final status = StatusColors.of(context);
    return FutureBuilder<(List<Map<String, String>>, Set<String>)>(
      future: _data,
      builder: (context, snapshot) {
        final winners = snapshot.data?.$1 ?? const <Map<String, String>>[];
        final mine = snapshot.data?.$2 ?? const <String>{};
        final Widget results;
        if (!widget.firebase.enabled) {
          results = InfoBanner(
            icon: Icons.cloud_off_outlined,
            title: copy.t('स्वचालित जाँच बन्द छ', 'Automatic checks are off'),
            message: copy.t(
                'यो संस्करण क्लाउडसँग जोडिएको छैन। आफ्नो कुपन आधिकारिक IRD पोर्टलमा जाँच गर्नुहोस्।',
                'This build is not connected to the cloud. Compare your coupons on the official IRD portal.'),
          );
        } else if (snapshot.connectionState == ConnectionState.waiting) {
          results = const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          );
        } else if (snapshot.hasError) {
          results = InfoBanner(
            icon: Icons.wifi_off,
            color: theme.colorScheme.error,
            background: theme.colorScheme.errorContainer.withValues(alpha: .5),
            message: copy.t(
                'विजेता सूची ल्याउन सकिएन। फेरि प्रयास गर्न तल तान्नुहोस्।',
                'Could not load winners. Pull down to try again.'),
          );
        } else if (winners.isEmpty) {
          results = InfoBanner(
            icon: Icons.hourglass_empty,
            message: copy.t('अहिलेसम्म कुनै विजेता प्रकाशित भएको छैन।',
                'No winners have been published yet.'),
          );
        } else {
          results = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SectionHeader(copy.t('हालका नतिजा', 'Latest results')),
              for (final winner in winners)
                _WinnerCard(
                  winner: winner,
                  language: widget.language,
                  mine: mine.contains(normalizeCoupon(winner['coupon'] ?? '')),
                ),
            ],
          );
        }
        return RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
            children: [
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: status.goldContainer,
                  borderRadius: BorderRadius.circular(28),
                ),
                child: Row(children: [
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: status.gold.withValues(alpha: .18),
                      shape: BoxShape.circle,
                    ),
                    child:
                        Icon(Icons.emoji_events, size: 32, color: status.gold),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(copy.t('आधिकारिक विजेता', 'Official winners'),
                            style: theme.textTheme.titleLarge
                                ?.copyWith(fontWeight: FontWeight.w800)),
                        const SizedBox(height: 4),
                        Text(
                          copy.t(
                              'तपाईंको सुरक्षित कुपन विजेता सूचीमा परेमा सूचना आउनेछ।',
                              "You'll be notified when one of your saved coupons appears in the winners list."),
                          style: theme.textTheme.bodyMedium,
                        ),
                      ],
                    ),
                  ),
                ]),
              ),
              const SizedBox(height: 16),
              results,
              const SizedBox(height: 16),
              FilledButton.tonalIcon(
                  onPressed: () =>
                      openOfficialPortal(widget.firebase.portalUrl),
                  icon: const Icon(Icons.open_in_new),
                  label: Text(copy.t('आधिकारिक पोर्टल खोल्नुहोस्',
                      'Open official IRD portal'))),
              const SizedBox(height: 16),
              InfoBanner(
                icon: Icons.assignment_turned_in_outlined,
                title: copy.t('पुरस्कार दाबी', 'Claiming a prize'),
                message: copy.t(
                    'विजेता घोषणा भएको १५ दिनभित्र सक्कल बिल र आवश्यक कागजातसहित दाबी गर्नुहोस्।',
                    'Claim within 15 days of the announcement with the original bill and the required documents.'),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _WinnerCard extends StatelessWidget {
  const _WinnerCard(
      {required this.winner, required this.language, required this.mine});

  final Map<String, String> winner;
  final AppLanguage language;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final copy = Copy(language);
    final theme = Theme.of(context);
    final status = StatusColors.of(context);
    final rawPrize = winner['prizeAmount'] ?? '';
    final prizeValue = double.tryParse(rawPrize.replaceAll(',', ''));
    final prize = rawPrize.isEmpty
        ? ''
        : prizeValue == null
            ? 'Rs $rawPrize'
            : formatRupees(prizeValue, decimals: false);
    final details = [winner['category'], winner['drawDate']]
        .where((value) => value?.isNotEmpty == true)
        .join(' · ');
    return Card(
      color: mine ? status.goldContainer : null,
      shape: mine
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: status.gold, width: 1.5))
          : null,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Row(children: [
          Icon(mine ? Icons.celebration : Icons.emoji_events_outlined,
              color: status.gold),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (mine)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(copy.t('तपाईंको कुपन!', 'Your coupon!'),
                        style: theme.textTheme.labelMedium?.copyWith(
                            color: status.gold, fontWeight: FontWeight.w900)),
                  ),
                Text(winner['coupon'] ?? '',
                    style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800, letterSpacing: 1)),
                if (details.isNotEmpty)
                  Text(details,
                      style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant)),
              ],
            ),
          ),
          if (prize.isNotEmpty)
            Text(prize,
                style: theme.textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w800)),
        ]),
      ),
    );
  }
}
