import 'package:flutter/material.dart';

import 'app.dart';
import 'data/local_store.dart';
import 'models.dart';
import 'services/firebase_service.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({
    super.key,
    required this.profile,
    required this.language,
    required this.themePreference,
    required this.store,
    required this.firebase,
    required this.onLanguageChanged,
    required this.onThemeChanged,
    required this.onProfileChanged,
  });

  final UserProfile profile;
  final AppLanguage language;
  final AppThemePreference themePreference;
  final LocalStore store;
  final FirebaseService firebase;
  final ValueChanged<AppLanguage> onLanguageChanged;
  final ValueChanged<AppThemePreference> onThemeChanged;
  final VoidCallback onProfileChanged;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late var _language = widget.language;
  late var _theme = widget.themePreference;
  late var _profile = widget.profile;

  void _editProfile() => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ProfilePage(
            language: _language,
            initial: _profile,
            onLanguageChanged: (_) {},
            onSaved: (profile) async {
              await widget.store.saveProfile(profile);
              if (mounted) setState(() => _profile = profile);
              widget.onProfileChanged();
            },
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final copy = Copy(_language);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final initials = _profile.name
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .take(2)
        .map((part) => part.characters.first.toUpperCase())
        .join();
    return Scaffold(
      appBar: AppBar(title: Text(copy.t('सेटिङ', 'Settings'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
        children: [
          Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: _editProfile,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(children: [
                  CircleAvatar(
                    radius: 28,
                    backgroundColor: scheme.primaryContainer,
                    foregroundColor: scheme.onPrimaryContainer,
                    child: Text(initials,
                        style: theme.textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w800)),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_profile.name,
                            style: theme.textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w800)),
                        const SizedBox(height: 2),
                        Text('+977 ${_profile.mobile}',
                            style: theme.textTheme.bodyMedium
                                ?.copyWith(color: scheme.onSurfaceVariant)),
                        Text(_profile.address,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodyMedium
                                ?.copyWith(color: scheme.onSurfaceVariant)),
                      ],
                    ),
                  ),
                  IconButton.filledTonal(
                    tooltip: copy.t('प्रोफाइल सम्पादन', 'Edit profile'),
                    onPressed: _editProfile,
                    icon: const Icon(Icons.edit_outlined),
                  ),
                ]),
              ),
            ),
          ),
          const SizedBox(height: 24),
          SectionHeader(copy.t('रूप', 'Appearance')),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<AppThemePreference>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(
                    value: AppThemePreference.system,
                    icon: const Icon(Icons.brightness_auto_outlined),
                    label: Text(copy.t('प्रणाली', 'System'))),
                ButtonSegment(
                    value: AppThemePreference.light,
                    icon: const Icon(Icons.light_mode_outlined),
                    label: Text(copy.t('उज्यालो', 'Light'))),
                ButtonSegment(
                    value: AppThemePreference.dark,
                    icon: const Icon(Icons.dark_mode_outlined),
                    label: Text(copy.t('अँध्यारो', 'Dark'))),
              ],
              selected: {_theme},
              onSelectionChanged: (value) {
                setState(() => _theme = value.first);
                widget.onThemeChanged(value.first);
              },
            ),
          ),
          const SizedBox(height: 24),
          SectionHeader(copy.t('भाषा', 'Language')),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<AppLanguage>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: AppLanguage.ne, label: Text('नेपाली')),
                ButtonSegment(value: AppLanguage.en, label: Text('English')),
              ],
              selected: {_language},
              onSelectionChanged: (value) {
                setState(() => _language = value.first);
                widget.onLanguageChanged(value.first);
              },
            ),
          ),
          const SizedBox(height: 24),
          SectionHeader(copy.t('बारेमा', 'About')),
          Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: Column(children: [
              ListTile(
                leading: const Icon(Icons.public),
                title:
                    Text(copy.t('आधिकारिक IRD पोर्टल', 'Official IRD portal')),
                subtitle: const Text('prize.ird.gov.np'),
                trailing: const Icon(Icons.open_in_new, size: 20),
                onTap: () => openOfficialPortal(widget.firebase.portalUrl),
              ),
              const Divider(indent: 56),
              ListTile(
                leading: const Icon(Icons.lock_outline),
                title: Text(copy.t('गोपनीयता', 'Privacy')),
                subtitle: Text(copy.t(
                    'प्रोफाइल, बिल र फोटो यही फोनमा मात्र रहन्छन्। बिल फोनमै पढिन्छ।',
                    'Your profile, bills and photos stay on this phone. Bills are read on-device.')),
              ),
              const Divider(indent: 56),
              ListTile(
                leading: const Icon(Icons.cloud_outlined),
                title: Text(copy.t('क्लाउड सूचना', 'Cloud notifications')),
                subtitle: Text(widget.firebase.enabled
                    ? copy.t('सक्रिय — विजेता भएमा सूचना आउँछ।',
                        'On — you will be notified about winning coupons.')
                    : copy.t('बन्द — यो संस्करण स्थानीय मात्र हो।',
                        'Off — this build runs in local-only mode.')),
              ),
            ]),
          ),
          const SizedBox(height: 16),
          InfoBanner(
            icon: Icons.info_outline,
            message: copy.t(
                'कर उपहार स्वतन्त्र सहायक एप हो, नेपाल सरकारको आधिकारिक एप होइन। आधिकारिक जानकारीका लागि IRD पोर्टल नै मान्य हुन्छ।',
                'Kar Upahar is an independent companion app, not an official Government of Nepal service. The IRD portal is the source of truth.'),
          ),
        ],
      ),
    );
  }
}
