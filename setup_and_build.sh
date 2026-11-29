#!/usr/bin/env bash
# WAJAD COST - generate platform folders, test and build a release APK.
#
# Run from anywhere:   ./setup_and_build.sh      (or: bash setup_and_build.sh)
# Needs: Flutter SDK on PATH, Android SDK with licences accepted (flutter doctor --android-licenses).
#
# Safe to re-run. `flutter create` is only run when android/ or ios/ is missing, and it is not
# given --overwrite, so it should only add files. As a safety net the script copies pubspec.yaml,
# analysis_options.yaml, .gitignore, README.md and lib/main.dart first and restores any of them that
# changed. lib/ (other files), test/, assets/ and branding/ are never written to by this script,
# except that it deletes test/widget_test.dart when that is Flutter's sample counter test.
# Any failing command stops the script immediately.
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")"
ROOT="$(pwd)"

die() { echo "ERROR: $*" >&2; exit 1; }

command -v flutter >/dev/null 2>&1 || die "flutter was not found on PATH. Install Flutter first: https://docs.flutter.dev/get-started/install"
command -v perl    >/dev/null 2>&1 || die "perl was not found (needed to edit AndroidManifest.xml). Follow the manual steps in README.md instead."
[ -f pubspec.yaml ] && [ -f lib/main.dart ] || die "Run this script from the WAJAD COST project folder (pubspec.yaml and lib/main.dart not found)."

echo "==> 1/7 Generating Android and iOS folders (existing files are kept)"
if [ ! -d android ] || [ ! -d ios ]; then
  # Safety net: keep copies of the files flutter create could touch, and put them back if they changed.
  GUARD="$(mktemp -d)"
  trap 'rm -rf "$GUARD"' EXIT
  GUARDED="pubspec.yaml analysis_options.yaml .gitignore README.md lib/main.dart"
  for f in $GUARDED; do [ -f "$f" ] && cp "$f" "$GUARD/$(echo "$f" | tr / _)"; done
  flutter create --platforms=android,ios --org com.wajad --project-name wajad_cost .
  for f in $GUARDED; do
    saved="$GUARD/$(echo "$f" | tr / _)"
    if [ -f "$saved" ] && ! cmp -s "$saved" "$f"; then
      echo "    restoring $f (flutter create had changed it)"
      cp "$saved" "$f"
    fi
  done
fi
# `flutter create` adds a sample counter test that does not match this app. Remove it only if it is that sample.
if [ -f test/widget_test.dart ] && grep -q "MyApp" test/widget_test.dart; then
  rm test/widget_test.dart
fi

echo "==> 2/7 Configuring AndroidManifest.xml"
MANIFEST=android/app/src/main/AndroidManifest.xml
[ -f "$MANIFEST" ] || die "$MANIFEST not found after flutter create."
# INTERNET is only declared in debug builds by default; release needs it for the optional exchange-rate download.
if ! grep -q 'android.permission.INTERNET' "$MANIFEST"; then
  perl -0pi -e 's{<application}{<uses-permission android:name="android.permission.INTERNET"/>\n    <application}' "$MANIFEST"
fi
perl -pi -e 's/android:label="[^"]*"/android:label="WAJAD COST"/' "$MANIFEST"
grep -q 'android.permission.INTERNET' "$MANIFEST" || die "Could not add the INTERNET permission to $MANIFEST."
grep -q 'android:label="WAJAD COST"'  "$MANIFEST" || die "Could not set the app name in $MANIFEST."
APP_ID="$(grep -hE 'applicationId' android/app/build.gradle* 2>/dev/null | head -n1 | sed -E 's/.*"([^"]+)".*/\1/')"
echo "    App name: WAJAD COST    applicationId: ${APP_ID:-unknown}"

echo "==> 3/7 Installing the WAJAD COST launcher icon (approved artwork from branding/)"
# Android: legacy + adaptive icons replace the default Flutter icon files only.
ANDROID_RES=android/app/src/main/res
[ -d branding/android/res ] || die "branding/android/res is missing."
mkdir -p "$ANDROID_RES"
cp -R branding/android/res/. "$ANDROID_RES/"
# The manifest must point at the icon (the Flutter template already does; make sure).
if ! grep -q 'android:icon="@mipmap/ic_launcher"' "$MANIFEST"; then
  perl -pi -e 's/android:icon="[^"]*"/android:icon="\@mipmap\/ic_launcher"/' "$MANIFEST"
fi
grep -q 'android:icon="@mipmap/ic_launcher"' "$MANIFEST" || die "$MANIFEST does not reference @mipmap/ic_launcher."
# A colour named ic_launcher_background must be defined exactly once, or the Android build fails.
DUP="$(grep -l 'name="ic_launcher_background"' "$ANDROID_RES"/values*/*.xml 2>/dev/null | grep -v '/values/ic_launcher_background.xml$' || true)"
[ -z "$DUP" ] || die "ic_launcher_background is also defined in: $DUP  Remove that definition and re-run."
for f in mipmap-xxxhdpi/ic_launcher.png mipmap-xxxhdpi/ic_launcher_foreground.png mipmap-anydpi-v26/ic_launcher.xml values/ic_launcher_background.xml; do
  [ -f "$ANDROID_RES/$f" ] || die "Icon file missing after copy: $ANDROID_RES/$f"
done
# iOS: replace the contents of the AppIcon set (same approved image, no transparency).
IOS_SET=ios/Runner/Assets.xcassets/AppIcon.appiconset
if [ -d "$IOS_SET" ]; then
  rm -f "$IOS_SET"/*.png "$IOS_SET"/Contents.json
  cp branding/ios/AppIcon.appiconset/* "$IOS_SET/"
  [ -f "$IOS_SET/Icon-App-1024x1024@1x.png" ] || die "iOS icon copy failed."
else
  echo "    (no iOS AppIcon set found; iOS icon skipped)"
fi

echo "==> 4/7 Fetching packages"
flutter pub get

echo "==> 5/7 Static analysis (errors and warnings are shown; only errors stop the build)"
flutter analyze --no-fatal-infos --no-fatal-warnings

echo "==> 6/7 Running tests"
flutter test

echo "==> 7/7 Building the release APK"
flutter build apk --release

APK="$ROOT/build/app/outputs/flutter-apk/app-release.apk"
[ -f "$APK" ] || die "The build finished but the APK was not found at $APK."
echo
echo "SUCCESS. APK: $APK"
ls -l "$APK"
