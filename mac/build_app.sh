#!/bin/bash
# Build Dat-LiveDub.app (chỉ cần Command Line Tools, không cần Xcode). Chép từ build_app.sh của LiveSub.
set -euo pipefail
cd "$(dirname "$0")"

# Một số máy còn sót file module.modulemap cũ trong Command Line Tools gây lỗi
# "redefinition of module 'SwiftBridging'". Che file đó bằng VFS overlay (không sửa hệ thống).
mkdir -p build-support
: > build-support/empty.modulemap
STALE=/Library/Developer/CommandLineTools/usr/include/swift/module.modulemap
OVERLAY_FLAGS=()
if [ -f "$STALE" ] && [ -f /Library/Developer/CommandLineTools/usr/include/swift/bridging.modulemap ]; then
  cat > build-support/overlay.yaml <<YAML
{ "version": 0, "case-sensitive": "false", "roots": [
  { "type": "file", "name": "$STALE", "external-contents": "$PWD/build-support/empty.modulemap" } ] }
YAML
  OVERLAY_FLAGS=(-vfsoverlay build-support/overlay.yaml -Xcc -ivfsoverlay -Xcc build-support/overlay.yaml)
fi

# Keep build copies out of Spotlight and Launcher.
mkdir -p build
touch build/.metadata_never_index
APP=build/Dat-LiveDub.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

echo "→ Đang biên dịch…"
swiftc -O -parse-as-library -module-name LiveDub \
  -target "$(uname -m)-apple-macosx14.0" \
  ${OVERLAY_FLAGS[@]+"${OVERLAY_FLAGS[@]}"} \
  Sources/DubCore/*.swift Sources/DubMac/*.swift \
  -o "$APP/Contents/MacOS/LiveDub"

cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
# Script giọng đọc (trình cài chép ra thư mục dữ liệu) và extension Chrome (app chép ra thư mục dữ liệu để Chrome nạp).
mkdir -p "$APP/Contents/Resources/tts"
cp Resources/tts/piper_server.py Resources/tts/vieneu_bridge.py "$APP/Contents/Resources/tts/"
cp -R extension "$APP/Contents/Resources/extension"
# Ký với "designated requirement" cố định theo bundle id, để macOS nhớ quyền qua các lần build lại.
codesign --force --sign - --identifier local.datlivedub.translator \
  -r='designated => identifier "local.datlivedub.translator"' "$APP" >/dev/null
echo "✓ Xong: $PWD/$APP"
echo "  Cài vào ~/Applications trước khi mở để dùng trong Launcher."
