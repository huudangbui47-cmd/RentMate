---
name: them-trang-quan-tri
description: Thêm hoặc sửa một trang trong trang quản trị RentMate.AdminSite (Area Management, giao diện Mazer): ViewModel trong Core, hàm Search trong Service, controller, view Razor, menu. Dùng khi cần màn hình quản lý mới cho Admin/Manager.
---

# Thêm trang quản trị (RentMate.AdminSite)

Đọc `AGENTS.md` trước. Trang mẫu tốt nhất để chép hình dạng: **Đồ cho thuê** (`ItemController.cs`, `Views/Item/Index.cshtml`, `ItemListViewModel`, `ItemService.SearchAsync`).

## Các bước

1. **ViewModel trong Core** (`RentMate.Core/ViewModels/`), mỗi lớp một file:
   - `<Ten>ListViewModel`: bộ lọc (`SearchTerm`, `Status`...), phân trang (`Page`, `PageSize`, `TotalCount`, `TotalPages`), danh sách.
   - `<Ten>ListItemViewModel`: chỉ các cột trang cần hiện, kèm `StatusText` (chữ tiếng Việt cho enum).

2. **Service** trả thẳng ViewModel:
   - `SearchAsync(...)`: lọc, đếm, `pageSize = 10`, kẹp `page` trong khoảng hợp lệ, `Select` sang ViewModel ngay trong truy vấn.
   - Hàm thao tác (duyệt, khóa...) nhận thêm `actorUserId`, `ipAddress`, ghi `AuditLog`, ném `InvalidOperationException` khi không hợp lệ (vd. đã có người khác xử lý).

3. **Controller** trong `Areas/Management/Controllers/`:
   - Kế thừa `ManagementControllerBase` (có `GetCurrentUserId()`, `GetIpAddress()`), gắn `[Area("Management")]` và `[Authorize(Roles = "Admin,Manager")]`, hoặc chỉ `"Admin"` với chức năng tiền/người dùng.
   - Action POST có `[HttpPost]` + `[ValidateAntiForgeryToken]`, bắt `InvalidOperationException` → `TempData["Error"]`, thành công → `TempData["Success"]`, rồi `RedirectToAction(nameof(Index), ...)` giữ lại bộ lọc.

4. **View** `Areas/Management/Views/<Ten>/Index.cshtml`:
   - Chép bố cục từ `Item/Index.cshtml`: thẻ lọc, bảng, badge trạng thái (`admin-badge-*`), phân trang viết trực tiếp trong view.
   - Hộp thoại cần nhập lý do: dùng modal có `data-reason-modal` + script `~/js/reason-modal.js`.
   - CSS riêng của dự án để trong `wwwroot/css/rentmate.css`. Icon dùng SVG nội tuyến (trang không nạp Bootstrap Icons).

5. **Menu**: thêm mục trong `Areas/Management/Views/Shared/_Layout.cshtml`, bọc điều kiện `@if (isAdmin)` (biến khai báo sẵn ở đầu layout) nếu chỉ Admin được thấy.

6. **Đăng ký DI** service mới trong `RentMate.AdminSite/Program.cs`.

7. **Kiểm tra**: `dotnet build RentMate.AdminSite -o ../rentmate-build/admin`, rồi nhắc người dùng chạy lại AdminSite để xem trang. Không tự tạo dữ liệu thử.
