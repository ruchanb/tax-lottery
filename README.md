# Kar Upahar

Kar Upahar is an independent, bilingual Flutter companion for Nepal's Taxpayer
Incentive Gift Programme. Users can photograph and organize eligible purchase
bills, read common bill fields with on-device OCR, complete cash-bill enrollment
through the official IRD website, and save coupons for later winner checks.

This is **not an official Government of Nepal application**. The official portal
is the source of truth: <https://prize.ird.gov.np/>.

## Current features

- Android application with an iOS project prepared for future builds.
- English and Nepali UI, with Bikram Sambat dates and Devanagari numerals in
  Nepali.
- Light and dark themes that follow the system or a saved preference.
- Home dashboard with the next draw date, one-tap camera/gallery capture,
  coupon and spending stats, and recent bills.
- Camera and gallery bill capture.
- Tap any bill photo for a full-screen viewer with pinch and double-tap zoom.
- On-device Latin and Devanagari OCR for bill/invoice number, seller PAN/VAT,
  bill date, and total. Fields read from the photo are marked.
- BS and AD bill-date recognition; recognized BS dates are converted to AD.
- Local SQLite storage for profiles, bill details, photos, statuses, and coupons.
- Cash enrollment through an isolated IRD WebView.
- Digital-payment records with an optional coupon code.
- Bill details with copy-to-clipboard coupons, draw period, and delete.
- Optional Firebase notifications and winner synchronization; winning coupons
  that match your saved bills are highlighted.

OCR suggestions are always editable. If a value cannot be read confidently, the
field remains blank for manual entry.

## Screenshots

Every screen supports light and dark mode. Choose **System**, **Light** or
**Dark** under *Settings → Appearance*.

| Screen | Light | Dark |
| --- | --- | --- |
| Home: next draw, quick scan, stats | <img src="assets/screenshots/home-light.png" alt="Home screen in light mode" width="220"> | <img src="assets/screenshots/home-dark.png" alt="Home screen in dark mode" width="220"> |
| Home in Nepali (BS dates) | <img src="assets/screenshots/home-ne-light.png" alt="Nepali home screen in light mode" width="220"> | <img src="assets/screenshots/home-ne-dark.png" alt="Nepali home screen in dark mode" width="220"> |
| Bill entry with on-device OCR | <img src="assets/screenshots/bill-entry-light.png" alt="Bill entry with fields filled by OCR in light mode" width="220"> | <img src="assets/screenshots/bill-entry-dark.png" alt="Bill entry with fields filled by OCR in dark mode" width="220"> |
| Digital-payment bill | <img src="assets/screenshots/digital-bill-light.png" alt="Digital payment bill with optional coupon in light mode" width="220"> | <img src="assets/screenshots/digital-bill-dark.png" alt="Digital payment bill with optional coupon in dark mode" width="220"> |
| Bills | <img src="assets/screenshots/bills-light.png" alt="Active bills list in light mode" width="220"> | <img src="assets/screenshots/bills-dark.png" alt="Active bills list in dark mode" width="220"> |
| Bill details | <img src="assets/screenshots/bill-details-light.png" alt="Bill details with coupon code in light mode" width="220"> | <img src="assets/screenshots/bill-details-dark.png" alt="Bill details with coupon code in dark mode" width="220"> |
| Winners (your coupons highlighted) | <img src="assets/screenshots/winners-light.png" alt="Winners list in light mode" width="220"> | <img src="assets/screenshots/winners-dark.png" alt="Winners list in dark mode" width="220"> |
| Settings | <img src="assets/screenshots/settings-light.png" alt="Settings in light mode" width="220"> | <img src="assets/screenshots/settings-dark.png" alt="Settings in dark mode" width="220"> |

The screenshots use sample data. To regenerate them, run:

```powershell
flutter test tool/screenshots/screenshots_test.dart
```

The harness renders each screen at 1080×2400 with the bundled Roboto and
Material Icons fonts, plus Windows' Nirmala UI for Devanagari. It writes PNGs to
`assets/screenshots/` and never touches a device or the IRD service.

## Repository layout

- `lib/` - Flutter UI, local storage, OCR, IRD integration, and Firebase client.
- `android/` - Android runner and bundled Latin/Devanagari ML Kit setup.
- `ios/` - iOS runner, CocoaPods configuration, and Devanagari ML Kit setup.
- `assets/` - Application logo and packaged assets.
- `test/` - Flutter widget, formatting, validation, and OCR parser tests.
- `tool/screenshots/` - Screenshot harness that renders README images.
- `functions/` - Firebase callable APIs and scheduled IRD winner checker.
- `functions/test/` - Winner-response adapter tests.
- `firestore.rules` - Denies direct mobile access; writes use callable functions.

## Developer prerequisites

For Android development:

- Flutter stable with Dart 3.12 or newer. The project is currently tested with
  Flutter 3.47.0 and Dart 3.13.0.
- Android Studio and an Android SDK accepted by `flutter doctor`.
- JDK 17.
- An emulator or Android phone with USB debugging enabled.

For iOS development:

- A Mac with a compatible Xcode version.
- CocoaPods.
- An iPhone or simulator running iOS 15.5 or newer.

Firebase backend development additionally requires Node.js 22 and the Firebase
CLI. Firebase is optional for local UI, OCR, storage, and IRD WebView development.

Do not run `flutter create` over this checkout. The platform folders already
contain application-specific permissions, icons, and native OCR dependencies.

## Run the app locally

From the repository root:

```powershell
flutter doctor
flutter pub get
flutter devices
flutter run -d <device-id>
```

On an attached Android phone, `<device-id>` is the identifier shown by
`flutter devices`. Keep the phone unlocked and approve the USB debugging prompt.
The first Android build may take longer while Gradle downloads the native OCR
models.

The application starts without Firebase configuration. In this mode, local bill
capture, OCR, saved entries, and the IRD flow remain available; push
notifications and cloud winner synchronization are disabled.

Useful Android commands:

```powershell
flutter build apk --debug
.\scripts\install-android-debug.ps1 -DeviceId <device-id>
```

The debug APK is generated at
`build/app/outputs/flutter-apk/app-debug.apk`.

### Preserve device data during development updates

Bill photos, profile information, and enrollment records are stored in the
application's private on-device storage. Uninstalling the app or clearing its
storage permanently removes that data.

Always update a development phone with the guarded installer:

```powershell
.\scripts\install-android-debug.ps1 -DeviceId <device-id>
```

The script builds the debug APK, confirms its package ID, rejects version
downgrades, and compares its signing certificate with the installed app before
using `adb install -r`. If exactly one authorized device is connected,
`-DeviceId` may be omitted.

To run only the checks against an already-built APK:

```powershell
.\scripts\install-android-debug.ps1 -DeviceId <device-id> -SkipBuild -VerifyOnly
```

Do not use `flutter install`, `adb uninstall`, or `adb shell pm clear` on a
phone containing data that must be retained. If the guarded installer reports a
package, signing-certificate, or version mismatch, stop and fix the build
identity. Never uninstall the existing app as a workaround.

For iOS, run on macOS:

```bash
flutter pub get
cd ios
pod install
cd ..
flutter run -d <device-id>
```

Always open `ios/Runner.xcworkspace`, not `Runner.xcodeproj`, when working in
Xcode after installing pods.

## Tests and code checks

Run the Flutter checks from the repository root:

```powershell
flutter test
flutter analyze
```

Run the Firebase Functions tests separately:

```powershell
cd functions
npm ci
npm test
cd ..
```

Tests use local fixtures and do not submit bills to IRD. Never use fabricated
bills against the production enrollment page.

## Optional Firebase setup

The mobile application treats Firebase initialization as best-effort and
continues in local-only mode when configuration is missing.

Before configuring Firebase for a real environment:

1. Replace the placeholder Android application ID
   `com.example.kar_upahar` with the final package ID.
2. Create matching Android and iOS applications in a Firebase project.
3. Enable Anonymous Authentication, Cloud Firestore, Cloud Functions, Cloud
   Messaging, App Check, Remote Config, and Crashlytics.
4. Add the native Firebase configuration files:
   - `android/app/google-services.json`
   - `ios/Runner/GoogleService-Info.plist`, added to the Runner target in Xcode
5. Ensure the Android Google Services Gradle plugin is configured for the
   selected Firebase project.
6. Register App Check debug tokens before enabling enforcement in development.

These local configuration files are ignored by Git. Do not commit signing keys,
service-account credentials, or environment secrets.

The application defines these Remote Config defaults:

| Key | Default | Purpose |
| --- | --- | --- |
| `ird_submission_enabled` | `true` | Emergency submission kill switch |
| `ird_external_browser_fallback` | `false` | Open IRD in the external browser |
| `ird_portal_url` | `https://prize.ird.gov.np/` | Official enrollment page |

To build and test the backend:

```powershell
cd functions
npm ci
npm test
cd ..
firebase emulators:start
```

The Flutter client does not currently redirect Firebase SDK calls to local
emulators. The emulator command validates and runs the backend services; mobile
emulator integration requires explicit `use*Emulator` configuration in the app.

Deploy only after selecting the intended Firebase project:

```powershell
firebase use <project-id>
firebase deploy --only functions,firestore
```

## Privacy and operational behavior

- Profile fields, bill details, photographs, and raw OCR text are not uploaded.
- Raw OCR text is discarded after on-device parsing and is not logged.
- Firebase receives an anonymous installation, FCM token, app/platform metadata,
  coupon hash, and draw period when Firebase is enabled.
- Turnstile values remain inside the official IRD page and are not returned to
  Flutter or Firebase.
- Uninstalling the app removes local records; there is no account recovery or
  cloud photo backup.
- The scheduled winner checker reads the public IRD winner feed every 30 minutes
  and sends idempotent notifications to matching installations.

## Known integration boundary

IRD does not publish a supported mobile integration contract. The WebView logic
is deliberately isolated and controlled through Remote Config. If the official
form DOM or response changes, disable in-app submission and enable the external
browser fallback until the selectors and response parsing are updated.
