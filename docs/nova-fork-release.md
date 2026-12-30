# NOVA Fork — kiểm thử và phát hành Android

Tài liệu này áp dụng cho Fork `nguyenvanhuyhoang1002-bit/dsh-Go`, không thay thế hướng dẫn phát hành của dự án DSH Go gốc.

## Nhận diện ứng dụng

- Tên hiển thị: **NOVA**.
- Android application ID: `io.github.nguyenvanhuyhoang1002bit.nova`.
- Kotlin namespace vẫn là `io.github.ccch1mneyyy.dsh_app` để giữ nguyên các lớp native và imports của nền tảng DSH.
- NOVA được cài cạnh DSH Go. Dữ liệu ứng dụng và quyền hệ thống của hai package tách biệt.

## Trạng thái tính năng giọng nói

NOVA giữ lại nhập liệu bằng giọng nói và cuộc gọi thoại do người dùng chủ động bắt đầu. Người dùng cũng có thể đặt NOVA làm trợ lý mặc định Android rồi mở bằng thao tác hoặc phím trợ lý của thiết bị.

**Chưa có đánh thức bằng câu “Hey NOVA”.** `VoiceInteractionService` hiện là điểm vào cho phiên trợ lý, chưa tạo `AlwaysOnHotwordDetector` và chưa có sound model được đăng ký cho câu đánh thức. Hotword DSP phụ thuộc phần cứng, SoundTrigger HAL và model đã đăng ký trên thiết bị. Cách thu âm nền bằng phần mềm trong hướng dẫn AOSP dùng quyền hệ thống ẩn, không phải quyền mà ứng dụng tải thông thường có thể tự cấp.

## Kiểm thử và tạo APK

CI tổng thể nằm trong `.github/workflows/ci.yml`. Ngoài ra, `.github/workflows/nova-android-smoke.yml` dùng GitHub-hosted runner để build hai APK debug độc lập: `arm64` cho điện thoại và `x64` cho Android Emulator. Workflow kiểm tra package ID, nhãn NOVA và lưu APK dưới dạng Actions artifact trong 7 ngày. Nó chạy khi PR thay đổi mã app/build liên quan hoặc khi được chạy thủ công từ tab **Actions**.

Nếu PR không xuất hiện check nào, chủ repository cần kiểm tra mục **Settings → Actions → General** để xác nhận GitHub Actions được bật cho Fork. Workflow không thể tự chạy khi Actions đang bị tắt.

Máy build cục bộ cần Flutter, Android SDK/NDK và JDK theo cấu hình dự án. Có thể dùng build debug để kiểm tra đóng gói cơ bản:

```sh
tooling/build-apk.sh --debug
```

Build release có các yêu cầu bổ sung:

- Runtime bundle tương ứng ABI trong `runtime/out/`.
- Gói Companion riêng nếu không dùng `--no-companion`.
- Một signing key do chủ Fork quản lý trong `app/android/key.properties` hoặc cấu hình tương ứng của runner.

Không dùng signing key, beta token, runner hay secrets riêng của DSH Go gốc. APK chỉ có thể cập nhật đè lên bản NOVA trước đó nếu được ký bằng cùng một chứng thư; APK debug và APK release dùng hai khóa khác nhau có thể không cài đè lên nhau.

## Cập nhật trong ứng dụng

NOVA kiểm tra bản phát hành tại GitHub Releases của Fork. `updateDownloadOrigin` hiện để trống, vì Fork chưa có CDN riêng. Trước khi phát hành bản đầu tiên, cần đăng một release công khai kèm APK và manifest `update.json` theo định dạng mà `app/lib/update/` đang đọc. Chưa có release NOVA công khai nên hiện chưa có gói cập nhật để tải.

## GitHub release workflow

`.github/workflows/release-apk.yml` được kế thừa từ upstream và yêu cầu runner tự quản lý có nhãn `dsh-go-release`, cùng signing secrets của runner đó. Fork chưa có runner/secrets này; workflow không tự chạy trên GitHub-hosted runner. Chỉ cấu hình lại workflow sau khi chủ Fork có runner và signing key riêng.
## Tiếng Việt và AI cục bộ

- NOVA có lựa chọn **Tiếng Việt** trong Cài đặt → Ngôn ngữ. Những khu vực chưa có bản dịch tiếng Việt riêng dùng chuỗi tiếng Anh làm dự phòng, không để trống giao diện.
- Mục **AI trên điện thoại** dùng llama.cpp thông qua plugin `llama_flutter_android`. Mô hình Qwen3 0.6B Q8_0 được tải theo yêu cầu (khoảng 639 MB) và kiểm tra SHA-256 trước khi được nạp.
- Sau khi tải mô hình, phần chat cục bộ chạy suy luận trên thiết bị, không cần API key hoặc máy chủ AI bên ngoài. Mã native của plugin hiện chỉ cung cấp ARM64 Android; bản x64 dành cho emulator vẫn đóng gói ứng dụng nhưng không có local inference.
- Đây là một chat cục bộ gọn nhẹ, chưa thay thế coding agent, các công cụ DSH, điều khiển điện thoại, Companion hoặc đánh thức bằng câu “Hey NOVA”. Hiệu năng phụ thuộc RAM, CPU và nhiệt độ; chưa có xác nhận kiểm thử trên mọi điện thoại.

### Remote screen change
The Remote screen no longer exposes the **Add SSH host** form, the SSH-host list, or the SSH settings recovery shortcut. Local NOVA AI is opened from Settings → AI. Existing lower-level SSH implementation files and stored data are not deleted.
