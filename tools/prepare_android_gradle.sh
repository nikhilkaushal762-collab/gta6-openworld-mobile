#!/usr/bin/env bash
set -euo pipefail
PROJECT_DIR="/home/antigravity/gta6_mobile"
TEMPLATE_DIR="/home/antigravity/.local/share/godot/export_templates/4.8.stable"
DEST="$PROJECT_DIR/android/build"

if [ ! -f "$DEST/build.gradle" ]; then
  echo "Unpacking Godot 4.8 android_source.zip into $DEST..."
  mkdir -p "$DEST"
  unzip -q -o "$TEMPLATE_DIR/android_source.zip" -d "$DEST"
  echo "4.8.stable" > "$PROJECT_DIR/android/.build_version"
fi

# Note: Ensure Gradle uses Java 21 / compatible SDK without NDK requirement for pure GDScript
ls -la "$DEST" | head -n 20
