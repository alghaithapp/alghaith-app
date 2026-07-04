#!/usr/bin/env bash
# بناء IPA لتطبيق الغيث على MacinCloud (أو أي Mac)
# الاستخدام من جذر المشروع:
#   bash scripts/macincloud_ios_build.sh
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

DATABASE_URL="${DATABASE_BACKEND_BASE_URL:-https://alghaith-app-production.up.railway.app}"
PHONE_AUTH_URL="${PHONE_AUTH_BASE_URL:-https://lively-wind-9d98.alghaithapp.workers.dev}"
MAPBOX_TOKEN="${MAPBOX_PUBLIC_TOKEN:-}"

echo "=== Al-Ghaith iOS build (MacinCloud) ==="
echo "Project: $ROOT"

command -v flutter >/dev/null 2>&1 || {
  echo "ERROR: Flutter غير مثبت. ثبّته من https://docs.flutter.dev/get-started/install/macos"
  exit 1
}
command -v xcodebuild >/dev/null 2>&1 || {
  echo "ERROR: Xcode غير مثبت. ثبّته من App Store على Mac."
  exit 1
}

APP_VERSION="$(grep '^version:' pubspec.yaml | awk '{print $2}')"
BUILD_NAME="${APP_VERSION%%+*}"
BUILD_NUMBER="${APP_VERSION##*+}"
echo "Version: $BUILD_NAME ($BUILD_NUMBER)"

# GoogleService-Info.plist غير موجود في Git — ننشئه إن لزم
PLIST="ios/Runner/GoogleService-Info.plist"
if [ ! -f "$PLIST" ]; then
  echo "Creating $PLIST from firebase_options.dart values..."
  cat > "$PLIST" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>API_KEY</key>
	<string>AIzaSyBADwgcdPVuQDdbFvpOh7UWo6kt7ie0Jeg</string>
	<key>GCM_SENDER_ID</key>
	<string>1058536503582</string>
	<key>PLIST_VERSION</key>
	<string>1</string>
	<key>BUNDLE_ID</key>
	<string>com.alghaith.app</string>
	<key>PROJECT_ID</key>
	<string>algaithapp</string>
	<key>STORAGE_BUCKET</key>
	<string>algaithapp.firebasestorage.app</string>
	<key>IS_ADS_ENABLED</key>
	<false/>
	<key>IS_ANALYTICS_ENABLED</key>
	<false/>
	<key>IS_APPINVITE_ENABLED</key>
	<true/>
	<key>IS_GCM_ENABLED</key>
	<true/>
	<key>IS_SIGNIN_ENABLED</key>
	<true/>
	<key>GOOGLE_APP_ID</key>
	<string>1:1058536503582:ios:7115ca6956a8f276def10f</string>
</dict>
</plist>
EOF
fi

flutter config --no-enable-swift-package-manager
flutter pub get
flutter precache --ios

mkdir -p ios/Flutter
{
  echo "FLUTTER_BUILD_NAME=$BUILD_NAME"
  echo "FLUTTER_BUILD_NUMBER=$BUILD_NUMBER"
} >> ios/Flutter/Generated.xcconfig

echo "Installing CocoaPods..."
rm -rf ios/Pods ios/Podfile.lock ios/.symlinks ios/Flutter/ephemeral/Packages
(cd ios && pod install --repo-update)

cp -f assets/sounds/alghaith_incoming_call.wav ios/Runner/alghaith_incoming_call.wav

echo ""
echo "=== قبل البناء: تأكد من التوقيع في Xcode ==="
echo "1) افتح: open ios/Runner.xcworkspace"
echo "2) Runner → Signing & Capabilities"
echo "3) Team: Gaith Mohammed (4THW4SKM37)"
echo "4) Bundle ID: com.alghaith.app"
echo "5) Automatically manage signing: ON"
echo ""
read -r -p "هل أكملت إعداد التوقيع في Xcode؟ (y/n) " OK
if [ "$OK" != "y" ] && [ "$OK" != "Y" ]; then
  echo "افتح Xcode وأكمل التوقيع ثم أعد تشغيل السكربت."
  exit 0
fi

DART_DEFINES=(
  "--dart-define=DATABASE_BACKEND_BASE_URL=$DATABASE_URL"
  "--dart-define=PHONE_AUTH_BASE_URL=$PHONE_AUTH_URL"
)
if [ -n "$MAPBOX_TOKEN" ]; then
  DART_DEFINES+=("--dart-define=MAPBOX_PUBLIC_TOKEN=$MAPBOX_TOKEN")
fi

echo "Building IPA..."
flutter build ipa --release "${DART_DEFINES[@]}"

IPA_DIR="$ROOT/build/ios/ipa"
echo ""
echo "=== تم البناء ==="
ls -la "$IPA_DIR"/*.ipa 2>/dev/null || ls -la "$IPA_DIR"
echo ""
echo "الخطوة التالية: افتح Transporter وارفع ملف .ipa"
echo "  open -a Transporter"
echo "أو من Terminal:"
echo "  xcrun altool --upload-app -f \"$IPA_DIR\"/*.ipa -t ios -u YOUR_APPLE_ID -p APP_SPECIFIC_PASSWORD"
