#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="/home/antigravity/gta6_mobile"
GODOT="/home/antigravity/tools/godot/godot4"
RAW_APK="$PROJECT_DIR/builds/ViceApex-v1.0.1-raw.apk"
ALIGNED_APK="$PROJECT_DIR/builds/ViceApex-v1.0.1-aligned.apk"
APK_OUT="$PROJECT_DIR/builds/ViceApex-v1.0.1.apk"
KEYSTORE="${RELEASE_KEYSTORE:-$HOME/.android/viceapex-release.keystore}"
KS_ALIAS="${RELEASE_KEY_ALIAS:-viceapex}"
KS_PASS="${RELEASE_KEY_PASS:-viceapex2026}"
BUILD_TOOLS="/opt/android-sdk/build-tools/36.1.0"

mkdir -p "$PROJECT_DIR/builds" "$(dirname "$KEYSTORE")"

export ANDROID_HOME=/opt/android-sdk
export ANDROID_SDK_ROOT=/opt/android-sdk
export JAVA_HOME=/usr/lib/jvm/java-21-openjdk-amd64

if [ ! -f "$KEYSTORE" ]; then
  echo "Generating release signing keystore at $KEYSTORE..."
  keytool -genkeypair -v -keystore "$KEYSTORE" \
    -alias "$KS_ALIAS" -keyalg RSA -keysize 2048 -validity 10000 \
    -storepass "$KS_PASS" -keypass "$KS_PASS" \
    -dname "CN=Vice Apex,OU=Games,O=ViceApex,L=Mumbai,S=MH,C=IN"
fi

export GODOT_ANDROID_KEYSTORE_RELEASE_PATH="$KEYSTORE"
export GODOT_ANDROID_KEYSTORE_RELEASE_USER="$KS_ALIAS"
export GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD="$KS_PASS"

echo "=== [1/5] Preparing Godot Android Gradle template ==="
bash "$PROJECT_DIR/tools/prepare_android_gradle.sh"

echo "=== [2/5] Running headless asset, mission & physics verification ==="
"$GODOT" --headless --path "$PROJECT_DIR" res://scenes/Verify.tscn

echo "=== [3/5] Exporting Android RELEASE APK via Gradle ==="
rm -f "$RAW_APK" "$ALIGNED_APK" "$APK_OUT"
"$GODOT" --headless --path "$PROJECT_DIR" --export-release "Android" "$RAW_APK"

echo "=== [4/5] Aligning (16KB page-size) & Signing (v1 + v2 + v3) ==="
"$BUILD_TOOLS/zipalign" -f -P 16 4 "$RAW_APK" "$ALIGNED_APK"
"$BUILD_TOOLS/apksigner" sign \
  --ks "$KEYSTORE" \
  --ks-pass "pass:$KS_PASS" \
  --ks-key-alias "$KS_ALIAS" \
  --key-pass "pass:$KS_PASS" \
  --v1-signing-enabled true \
  --v2-signing-enabled true \
  --v3-signing-enabled true \
  --v4-signing-enabled false \
  --out "$APK_OUT" \
  "$ALIGNED_APK"
rm -f "$RAW_APK" "$ALIGNED_APK"

echo "=== [5/5] Verifying APK Integrity, Alignment, v1/v2/v3 Signing & Badging ==="
ls -lh "$APK_OUT"
unzip -t "$APK_OUT" | tail -n 3
"$BUILD_TOOLS/zipalign" -c -P 16 4 "$APK_OUT" | tail -n 3
"$BUILD_TOOLS/apksigner" verify --verbose --min-sdk-version 21 --print-certs "$APK_OUT"
"$BUILD_TOOLS/aapt2" dump badging "$APK_OUT" | grep -v "^application-label-" | head -n 40
echo "=== RELEASE APK BUILD & VERIFICATION SUCCEEDED ==="
