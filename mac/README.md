# Dat-LiveDub · macOS Apple Silicon

Bản fork ưu tiên dubbing YouTube độ trễ thấp và dùng chung model. Không phải bản phát hành đã nghiệm thu.

## 1. Dịch vụ dùng chung (không cài lại)

- Khởi động oMLX đã có và nạp Gemma 4 E4B 8-bit. URL mặc định `http://127.0.0.1:8000/v1` có thể chỉnh; chọn đúng model ID từ `/v1/models`, không đoán tên hoặc tải model.
- Làm theo [VieNeu dùng chung của Dat-LiveSub](https://github.com/phantiendat/Dat-LiveSub/blob/mac-local-ai/shared-vieneu/README.md) một lần duy nhất. Nếu đã chạy thì Dat-LiveDub dùng ngay Python bridge mỏng và HTTP `127.0.0.1:18766`. Không cài một venv/weights thứ hai; không tự bật/dừng server. Ở chế độ phụ đề, khi server chưa sẵn sàng, app báo và tạm dùng giọng Apple.
- YouTube có phụ đề thủ công hoặc tự sinh vẫn dùng luồng dịch và tạo giọng trước. Nemotron chỉ khởi động khi người dùng bấm nghe.

### Video online thiếu phụ đề · 3.1.0

1. Với YouTube, chọn **Lồng tiếng video này** trong extension. Nếu không lấy được phụ đề, mở cửa sổ Dat-LiveDub, chọn trình duyệt đang phát video rồi bấm **Nghe bằng Nemotron**. Trang khác có thể bật trực tiếp trong app khi chưa gắn với tab YouTube.
2. Cấp quyền ghi màn hình và âm thanh hệ thống cho Dat-LiveDub nếu macOS yêu cầu. Mở lại app nếu hệ thống nhắc. Chỉ bật âm thanh ở tab muốn dịch vì ScreenCaptureKit nhận tiếng của cả trình duyệt đã chọn. App chỉ đăng ký đầu ra âm thanh, không lưu PCM hay dùng micro.
3. Bật tiếng video. Tiếng Anh hiển thị khi model đang nhận dạng. Đoạn đã chốt được dịch bằng model oMLX local đã chọn, sau đó đọc qua VieNeu dùng chung. Chế độ này báo lỗi nếu thiếu dịch vụ và không chuyển sang nhà cung cấp khác.
4. Bấm **Dừng nghe** khi xem xong. Chỉ video nối qua extension mới báo cho app biết khi tạm dừng, quảng cáo hoặc tua. Khi nghe trực tiếp, dừng rồi bật lại nếu cần bỏ lời đang chờ sau khi tua.

Model tiếng Anh dùng thư mục `~/AI/ASR-Trial/models/nemo` trên máy, nằm ngoài app và repo. Cần `preprocessor.mlmodelc`, `encoder/encoder_int8_v2.mlmodelc`, `decoder_joint.mlmodelc` và `tokenizer.json` của FluidInference/nemotron-speech-streaming-en-0.6b-coreml bản 560 ms. Mã Swift dùng Core ML trực tiếp theo giao thức tensor của [FluidAudio](https://github.com/FluidInference/FluidAudio).

Nhận dạng trực tiếp phải chờ lời nói. Mỗi hàng chờ dịch và phát giữ tối đa hai đoạn. Đoạn đã chốt quá 8 giây sẽ bị bỏ trước khi đọc để tránh dồn tiếng. Đây là ngưỡng xử lý, chưa có số đo độ trễ đầu cuối cho bản này.

## 2. Build app

```bash
cd mac
./build_app.sh
open build/Dat-LiveDub.app
```

Bundle ID riêng `local.datlivedub.translator`, không thay app gốc. Data tùy chọn riêng và cache dịch nằm ngoài project theo mặc định. Chọn oMLX → Lấy danh sách model → Gemma 4 E4B 8-bit → Dịch thử, sau đó Giọng VieNeu → Kiểm tra. Model tích hợp/Piper cũ chỉ cài nếu tự chọn.

## 3. Extension Dat-LiveDub Companion

1. Mở app Mac. Trong **Nguồn: YouTube (extension Chromium)** bấm Chép đường dẫn thư mục extension (hoặc dùng thư mục `mac/extension` của clone).
2. Mở `brave://extensions`, `chrome://extensions` hoặc `edge://extensions`; bật Developer mode, Load unpacked → chọn thư mục đã chép.
3. Ghim Dat-LiveDub Companion. Bấm Ghép đôi với app, xác nhận trong app Mac. Nếu đã có TA-LiveDub Companion, tắt extension gốc khi dùng fork để tránh hai extension cùng điều khiển video.
4. Mở YouTube có phụ đề và bấm Lồng tiếng video này. Giữ cơ chế đọc caption, ghép câu, dịch trước, tạo giọng trước và đồng bộ phát gốc. Không mở cổng LAN: bridge dùng **127.0.0.1:38601** (khác upstream 38600); giữ token và xác nhận ghép đôi.

Chỉ cài **mac/extension**, không cài extension ở gốc repo (bản Windows upstream). Brave/Edge dùng API Chromium nhưng chưa thử trên máy thật, ưu tiên nghiệm thu Brave của anh Đạt. Không cài trên Safari.

## 4. Nghiệm thu

Kiểm thử logic mock (không tải model): từ root chạy `python3 -m unittest discover -s mac/tests -p 'test_shared_vieneu.py' -v` và `node mac/tests/test_extension.cjs`.

Kiểm tra build, ghép đôi và tua video, dịch và tạo giọng trước; xem video có phụ đề thủ công/tự sinh; đổi model, tốc độ, âm lượng; đo độ trễ khởi đầu và tỷ lệ video phải tạm dừng khi cả LiveSub và LiveDub dùng chung service. Mặc định oMLX chạy một worker nhằm giảm tranh chấp GPU; chưa benchmark. Không đóng server VieNeu/oMLX khi thoát Dat-LiveDub.

## Tài liệu upstream (tham khảo, cấu hình cũ)

# TA-LiveDub

Lồng tiếng Việt cho video (YouTube, mạng xã hội…), chạy hoàn toàn trên máy: model dịch local (Gemma) và giọng đọc local (Piper, VieNeu, Apple).

- Thiết kế: `../LiveSub/docs/KIEN-TRUC-APP-LONG-TIENG.md`
- Tiến độ: `docs/GIAI-DOAN-1.md`
- Build: `./build_app.sh` → `build/Dat-LiveDub.app`. Đóng gói: `tools/make_dmg.sh` → `dist/TA-LiveDub-<phiên bản>.dmg`
- Bản 3.0.0 (Máy ngoài: dịch và tạo giọng trên TA-LiveSub Server ở máy khác): `docs/THAY-DOI-3.0.md`
- Dữ liệu model dùng chung (chỉ đọc): `../LiveSub/data`. Cache riêng: `cache/`.
