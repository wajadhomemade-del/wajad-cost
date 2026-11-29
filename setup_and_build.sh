#!/usr/bin/env bash
# WAJAD COST - generate platform folders, test and build a release APK.
#
# Run from anywhere:   ./setup_and_build.sh      (or: bash setup_and_build.sh)
# Needs: Flutter SDK on PATH, Android SDK with licences accepted (flutter doctor --android-licenses).
#
# Safe to re-run. It never overwrites lib/, test/, assets/ or pubspec.yaml:
# `flutter create` only adds missing files (it overwrites nothing without --overwrite).
# Any failing command stops the script immediately.
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")"
ROOT="$(pwd)"

die() { echo "ERROR: $*" >&2; exit 1; }

command -v flutter >/dev/null 2>&1 || die "flutter was not found on PATH. Install Flutter first: https://docs.flutter.dev/get-started/install"
command -v perl    >/dev/null 2>&1 || die "perl was not found (needed to edit AndroidManifest.xml). Follow the manual steps in README.md instead."
[ -f pubspec.yaml ] && [ -f lib/main.dart ] || die "Run this script from the WAJAD COST project folder (pubspec.yaml and lib/main.dart not found)."

echo "==> 1/6 Generating Android and iOS folders (existing files are kept)"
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

echo "==> 2/6 Configuring AndroidManifest.xml"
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

echo "==> 3/6 Fetching packages"
flutter pub get

echo "==> 4/6 Static analysis (errors and warnings are shown; only errors stop the build)"
flutter analyze --no-fatal-infos --no-fatal-warnings

echo "==> 5/6 Running tests"
flutter test

echo "==> 6/6 Building the release APK"
flutter build apk --release

APK="$ROOT/build/app/outputs/flutter-apk/app-release.apk"
[ -f "$APK" ] || die "The build finished but the APK was not found at $APK."
echo
echo "SUCCESS. APK: $APK"
ls -l "$APK"
