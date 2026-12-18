#!/bin/bash
# Đóng gói Dat-LiveDub thành file cài đặt dist/Dat-LiveDub-<phiên bản>.dmg
# (kéo app vào thư mục Applications như phần mềm bình thường).
set -euo pipefail
cd "$(dirname "$0")/.."

./build_app.sh
APP=build/Dat-LiveDub.app
VERSION=$(/usr/libexec/PlistBuddy -c "Print CFBundleShortVersionString" "$APP/Contents/Info.plist")
NAME="Dat-LiveDub"
OUT="dist/$NAME-$VERSION.dmg"

STAGE=build/dmg
rm -rf "$STAGE"; mkdir -p "$STAGE" dist
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
cat > "$STAGE/Đọc trước khi cài.txt" <<'TXT'
CÀI ĐẶT Dat-LiveDub (lồng tiếng Việt cho video YouTube)
=====================================================
Yêu cầu: macOS 14 trở lên, máy Apple Silicon (M1 trở lên), trình duyệt Brave, Chrome hoặc Edge (Chromium).

1. Kéo Dat-LiveDub vào thư mục Applications.
2. Lần đầu mở: chuột phải vào Dat-LiveDub trong Applications, chọn "Mở", rồi bấm "Mở"
   (app chưa đăng ký chứng chỉ Apple nên macOS sẽ hỏi lại một lần).
   Nếu macOS vẫn chặn: Cài đặt hệ thống → Quyền riêng tư & Bảo mật → "Vẫn mở".
3. Khởi động oMLX với Gemma 4 E4B 8-bit và dịch vụ VieNeu dùng chung đã cài theo README Dat-LiveSub. Chọn oMLX trong app; không tải model riêng.
4. Trong app, mục "Nguồn: YouTube (extension Chromium)" có sẵn phần "Cách cài extension":
   bấm "Mở trang extension" rồi chọn trình duyệt.
5. Trên trang đó, bật "Developer mode" (góc trên bên phải).
6. Quay lại app, bấm "Chép đường dẫn thư mục extension". Sang trình duyệt bấm "Load unpacked",
   nhấn ⌘⇧G (Command + Shift + G), dán (⌘V), Enter, rồi bấm "Select".
7. Bấm biểu tượng mảnh ghép trên thanh trình duyệt, ghim Dat-LiveDub. Bấm biểu tượng → "Ghép đôi với app"
   → app hỏi thì bấm "Cho phép".
8. Mở video YouTube có phụ đề → bấm biểu tượng Dat-LiveDub → "Lồng tiếng video này".
   Lần đầu app dừng video vài giây để dịch trước, rồi tự phát.

CÓ GÌ MỚI Ở BẢN 3.0.1
- Sửa lỗi đọc nửa câu: phụ đề tự sinh của YouTube xuống dòng giữa câu ("anh đã ăn cơm chưa cơm hôm nay"
  | "rất là ngon đấy") giờ được ghép lại và đọc liền thành một câu, như bản Windows.

CÓ GÌ MỚI Ở BẢN 3.0.0 (cùng tính năng với Dat-LiveDub 3.0 cho Windows)
- Mục đầu cột trái "Dịch và đọc trên: Máy này | Máy ngoài". Có máy thứ hai trong nhà chạy
  TA-LiveSub Server (bản 1.2 trở lên) thì chọn Máy ngoài: máy đó dịch và tạo giọng đọc, Mac chỉ phát giọng
  và hạ tiếng video → Mac mát, nhẹ hơn. Bấm "Tìm máy" để app tự dò, hoặc gõ IP máy đó.
  Mất kết nối giữa chừng: app tạm dịch và đọc trên Mac (nếu đã cài model / giọng) và tự nối lại.
- Bỏ 3 giọng Piper không rõ giấy phép (Trầm Vang, Điềm Đạm, Alto Trầm); ai đang dùng tự chuyển sang Quang Huy.
- Fork có extension Dat-LiveDub Companion riêng; cần nạp và ghép đôi một lần.

Ứng dụng dùng bundle ID riêng, không ghi đè TA-LiveDub gốc.

MẸO
- Kéo "Âm lượng giọng" (tới 200%) và "Tiếng video gốc khi đang đọc" ở cột trái.
- Máy nóng / video phải dừng chờ giọng: dùng giọng Piper thay VieNeu, model Gemma 3 4B.
- Phụ đề chỉ để xem cá nhân; app không tải video về máy.

GỠ CÀI ĐẶT
Kéo Dat-LiveDub từ Applications vào Thùng rác, chỉ xoá dữ liệu riêng tại ~/Library/Application Support/Dat-LiveDub nếu muốn,
và gỡ extension trong trình duyệt. Không xoá model hay runtime DAT-AI dùng chung.
TXT

rm -f "$OUT"
hdiutil create -volname "$NAME" -srcfolder "$STAGE" -fs HFS+ -format UDZO -imagekey zlib-level=9 -ov "$OUT" >/dev/null
echo "✓ $PWD/$OUT ($(du -h "$OUT" | cut -f1))"
