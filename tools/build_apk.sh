#!/usr/bin/env bash
set -euo pipefail

PROJECT_DIR="/home/antigravity/gta6_mobile"
GODOT="/home/antigravity/tools/godot/godot4"
APK_OUT="$PROJECT_DIR/builds/ViceApex-v1.0.0.apk"
mkdir -p "$PROJECT_DIR/builds"

export ANDROID_HOME=/opt/android-sdk
export ANDROID_SDK_ROOT=/opt/android-sdk
export JAVA_HOME=/usr/lib/jvm/java-21-openjdk-amd64

echo "=== [1/4] Preparing Godot Android Gradle template ==="
bash "$PROJECT_DIR/tools/prepare_android_gradle.sh"

echo "=== [2/4] Running headless asset, mission & physics verification ==="
"$GODOT" --headless --path "$PROJECT_DIR" res://scenes/Verify.tscn

echo "=== [3/4] Exporting Android Debug APK via Gradle ==="
"$GODOT" --headless --path "$PROJECT_DIR" --export-debug "Android" "$APK_OUT"

echo "=== [4/4] Verifying APK Integrity & Badging ==="
ls -lh "$APK_OUT"
unzip -t "$APK_OUT" | tail -n 5
/opt/android-sdk/build-tools/36.1.0/aapt dump badging "$APK_OUT" | head -n 30
echo "=== APK BUILD & VERIFICATION SUCCEEDED ==="
