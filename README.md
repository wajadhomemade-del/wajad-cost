# WAJAD COST — Bakery & Food Production Cost Calculator

Offline-first Flutter app for Android and iOS. English and Arabic (RTL), light and dark theme,
SQLite storage, five currencies (PHP, SDG, USD, EGP, SAR), PDF and CSV reports.

## Project status (please read)

This source code has **not been compiled, analysed or tested yet**. It was written and reviewed
in an environment without the Flutter or Android SDK. No APK has been built.
The first real build on your computer is the first real test: if `flutter analyze` or
`flutter test` reports errors, fix or report them before relying on the app.

The repository does not contain the `android/` and `ios/` folders. They are generated in step 3
below, which is normal for a project created without the Flutter tool.

## 1. Install the tools (once)

1. **Flutter SDK** — https://docs.flutter.dev/get-started/install (choose your operating system).
2. **Android Studio** — https://developer.android.com/studio. Open it once and let it install the
   Android SDK. Then install the plugins **Flutter** and **Dart** (Settings / Plugins).
3. In a terminal run `flutter doctor` and fix anything marked with a red cross.
   Accept the Android licences: `flutter doctor --android-licenses`.

## 2. Download the project from GitHub

Either clone it:

    git clone <THE-REPOSITORY-URL>
    cd <THE-REPOSITORY-FOLDER>

or on the repository page press **Code → Download ZIP**, unzip it, and open a terminal in the
unzipped folder (the one containing `pubspec.yaml`).

## 3. Build the APK — easiest way (macOS, Linux, Windows with Git Bash)

    ./setup_and_build.sh

The script: generates `android/` and `ios/` (it will not overwrite your source files; it checks and
restores them if anything changed), sets the app name to **WAJAD COST**, adds the internet
permission, runs `flutter pub get`, `flutter analyze` and `flutter test`, then builds the release
APK. It stops at the first command that fails. On success it prints the exact APK path:

    <project folder>/build/app/outputs/flutter-apk/app-release.apk

## 3b. Build the APK — manual steps (Windows PowerShell, or if the script cannot run)

In a terminal opened in the project folder:

    flutter create --platforms=android,ios --org com.wajad --project-name wajad_cost .
    flutter pub get
    flutter test
    flutter build apk --release

Then edit `android/app/src/main/AndroidManifest.xml` **before building**:

1. Change `android:label="wajad_cost"` to `android:label="WAJAD COST"`.
2. Add this line just above `<application`:

        <uses-permission android:name="android.permission.INTERNET"/>

   (Needed only for the optional online exchange-rate download; everything else works offline.)

If `flutter create` adds `test/widget_test.dart` (a sample test mentioning `MyApp`), delete that file.

Then apply the app icon (copy the approved icon files over the default Flutter icons):

    # macOS / Linux
    cp -R branding/android/res/. android/app/src/main/res/
    rm -f ios/Runner/Assets.xcassets/AppIcon.appiconset/*.png ios/Runner/Assets.xcassets/AppIcon.appiconset/Contents.json
    cp branding/ios/AppIcon.appiconset/* ios/Runner/Assets.xcassets/AppIcon.appiconset/

    # Windows PowerShell
    Copy-Item -Recurse -Force branding\android\res\* android\app\src\main\res\
    Remove-Item ios\Runner\Assets.xcassets\AppIcon.appiconset\* -ErrorAction SilentlyContinue
    Copy-Item branding\ios\AppIcon.appiconset\* ios\Runner\Assets.xcassets\AppIcon.appiconset\

`AndroidManifest.xml` must contain `android:icon="@mipmap/ic_launcher"` (the Flutter template already does).

## 4. Open it in Android Studio

1. Complete step 3 or 3b first, so the `android/` folder exists.
2. **File → Open…** and choose the project folder (the one containing `pubspec.yaml`).
3. If asked, press **Get dependencies** (or **Pub get**). Wait for indexing to finish.
4. Pick a phone or emulator in the device list at the top and press **Run ▶** to try the app.
5. To build the APK from Android Studio: open the **Terminal** tab at the bottom and run
   `flutter build apk --release`, or use **Build → Flutter → Build APK**.

Android package name (application ID): `com.wajad.wajad_cost`.

## 5. Install the APK on an Android phone

1. Copy `app-release.apk` to the phone (USB cable, Google Drive, WhatsApp to yourself, etc.).
2. Open the file on the phone. If Android asks, allow **Install unknown apps** for the app you
   opened it from.
3. Tap **Install**, then open **WAJAD COST**.

Or with a USB cable and USB debugging enabled: `adb install -r app-release.apk`.

**Updates:** install a newer APK over the old one and your data stays — but only if both APKs are
signed with the same key. The default build uses a debug key; for real use, create your own
release keystore and keep it safe:
https://docs.flutter.dev/deployment/android#signing-the-app

iOS needs a Mac with Xcode: `flutter build ios`.

## App icon

The launcher icon is the approved WAJAD COST artwork, `assets/icon/wajad_cost_icon_source.jpg`
(kept unchanged). `branding/make_icons.py` only resizes it; the one change is that the black
background outside its rounded corners is made transparent for the Android icons.

- **Android, before Android 8:** the full artwork (`mipmap-*/ic_launcher.png`).
- **Android 8 and later (adaptive):** `ic_launcher_foreground.png` holds the whole logo scaled into the
  launcher's safe area so no text is cropped, over the solid brown `ic_launcher_background` colour.
  Circle-shaped launchers trim the outer corners of the gold frame; all text and graphics stay visible.
- **iOS:** the original image with no transparency, in every required size (`AppIcon.appiconset`).
- `branding/play_store_icon_512.png` is ready for a Play Store listing.

`setup_and_build.sh` copies these into `android/` and `ios/` after they are generated. The icon has
been checked only as an image preview, not on a phone: after installing, confirm it on the home
screen and in the app drawer. Android may show the old icon until the app is reinstalled.

## PDF reports and Arabic

PDF reports are made by the phone's built-in web engine (`Printing.convertHtml`), which performs
proper Arabic letter-joining and right-to-left layout. To avoid depending on whatever fonts the phone
has, the reports embed bundled fonts from `assets/fonts/`:

- **Noto Sans** — English, digits, punctuation, the peso sign (₱)
- **Noto Sans Arabic** — Arabic characters

Both are under the SIL Open Font License (`assets/fonts/OFL.txt`). Arabic pages are laid out
`dir="rtl"`, each value is wrapped so English names and numbers keep their own reading order, and
the header row repeats on every page. The other approach (drawing text with the `pdf` package
directly) was rejected: in its default mode it reorders Arabic but does not join letters.

Not yet verified on a device: how the Arabic PDF actually looks. Please export one Arabic and one
English report on a real phone and check them.

## Layout

- `lib/core` calculations (`calc.dart`), currency, units, validation — pure Dart, no UI.
- `lib/data` SQLite schema, models, backup/restore.
- `lib/state` app state (Provider).
- `lib/services` exchange-rate fetch, PDF/CSV reports, sharing.
- `lib/l10n` English and Arabic strings (the same 272 keys in both).
- `lib/ui` screens and widgets.
- `test/` calculation, validation, persistence, backup, state and report tests.
- `assets/fonts` bundled report fonts and licence.
- `assets/icon`, `branding/` approved app icon and the generated launcher icon files.

## Key rules

- Cost is spread over the **actual** yield. Enter either a final yield or a waste percentage
  (never both), so waste is not counted twice.
- Margin: price = cost ÷ (1 − margin). Markup: price = cost × (1 + markup).
- Rates are "units per 1 USD". A missing rate is never guessed; conversion refuses.
- Saved batches store the exchange rates used, so later rate changes never alter history.
- Parallel-market SDG rates are manual and labelled "Unofficial – manually entered".
