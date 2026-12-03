---
name: them-man-hinh-flutter
description: Thêm hoặc sửa một màn hình trong app Flutter rentmate_mobile: hàm gọi API trong lib/services, model, màn hình trong lib/screens dùng widget chung trong widgets/ui.dart. Dùng khi làm giao diện app cho khách.
---

# Thêm màn hình Flutter (rentmate_mobile)

Đọc mục "Flutter" trong `AGENTS.md` trước. Màn hình mẫu: `my_items_screen.dart` (danh sách + tải lại), `item_form_screen.dart` (form), `wallet_screen.dart` (tab có số liệu).

## Các bước

1. **Service** (`lib/services/<ten>_service.dart`):
   - Model có constructor `fromJson`, trường khớp tên JSON camelCase của Api.
   - Hàm gọi API dùng `apiBaseUrl`, header từ `AuthService().authHeaders()` (hoặc `optionalAuthHeaders()` nếu không bắt buộc đăng nhập), rồi `checkResponse(res)`.
   - Ngày giờ server trả UTC có thể thiếu chữ `Z`: chuyển sang UTC trước khi `toLocal()` (xem `fmtDateTime`).

2. **Màn hình** (`lib/screens/<ten>_screen.dart`):
   - Tải dữ liệu bằng `late Future<...> _future` + `FutureBuilder`, hiện `LoadingView` / `ErrorView(onRetry:)` / `EmptyView`.
   - Tải lại: `setState(() { _future = ...; });` (dạng khối, không dùng `=>`).
   - Thao tác có gọi API: biến `_busy`, nút `BusyButton`, lỗi hiện bằng `showSnack(context, errorText(e), error: true)`, thao tác nguy hiểm hỏi `confirmDialog`.
   - Sau `await` luôn kiểm tra `if (!mounted) return;` trước khi dùng `context`.
   - Màn hình con trả kết quả cho màn hình cha qua `Navigator.pop(context, giaTri)`.
   - Tab chính trong `main_shell.dart` có `NotificationBell()` trong `AppBar.actions`.

3. **Thư viện mới**: hạn chế. Nếu cần thì `flutter pub add <goi>` và nhắc người dùng chạy lại app bằng ⏹ + F5 (hot reload không đủ).

4. **Kiểm tra**: `cd rentmate_mobile && flutter analyze` phải ra "No issues found!". Nhắc người dùng bấm ⏹ rồi F5 trong VS Code để xem.
