# RentMate – hướng dẫn cho AI Agent

Hệ thống cho thuê đồ: khách đăng đồ, người khác thuê, thanh toán bằng ví, quản trị viên duyệt.
Nhóm làm việc bằng tiếng Việt: trả lời, ghi chú code, thông báo lỗi cho người dùng đều bằng tiếng Việt.

## Thứ tự ưu tiên khi quyết định cách làm

1. Quy ước mentor/công ty đã nói rõ (ghi ở mục "Quy ước bắt buộc" bên dưới).
2. Cách code đang có trong RentMate, và project mẫu EcommerceManagement (cùng cấu trúc 4 tầng).
3. "Best practice" chung trên mạng: chỉ dùng để **bổ sung**, không được thay cấu trúc đang có.

Không tự ý đổi kiến trúc (Clean Architecture, CQRS, MediatR, AutoMapper, chia lại thư mục...).
Cần lệch khỏi quy ước thì nói rõ lý do và hỏi trước.

## Cấu trúc

| Project | Vai trò |
|---|---|
| `RentMate.Core` | `Models` (entity), `Enums`, `Interfaces/Persistence` (IRepository, IUnitOfWork), `ViewModels` |
| `RentMate.Data` | `ApplicationDbContext`, `Configurations/<Nhóm>/` (Fluent API), `Repository`, `UnitOfWork`, `Migrations` |
| `RentMate.Service` | `Interfaces` + `Services` (toàn bộ nghiệp vụ), `DTOs/<Nhóm>/` cho API |
| `RentMate.Api` | Web API cho app, xác thực JWT, `Controllers`, `Security`, `Infrastructure/Storage` |
| `RentMate.AdminSite` | MVC trang quản trị, cookie auth, Area `Management`, giao diện Mazer |
| `rentmate_mobile` | App Flutter: `lib/screens`, `lib/services` (gọi API + model), `lib/widgets/ui.dart` (widget dùng chung) |

Tham chiếu: AdminSite/Api → Service → Data → Core. Service không biết gì về Api/AdminSite.

Vai trò: `Admin` (đúng 1 người), `Manager`, `User` (khách dùng app).

## Quy ước bắt buộc

- **ViewModel nằm trong Core** (mentor đã sửa điểm này). Service tạo và trả ViewModel cho AdminSite. Mỗi ViewModel một file; chữ hiển thị trạng thái để trong ViewModel (`StatusText`).
- **DTO** (`Service/DTOs`) dành cho Api/app; ViewModel dành cho AdminSite.
- **DI đăng ký trực tiếp trong `Program.cs`** của từng host (Api và AdminSite đều phải đăng ký nếu cả hai dùng). Không tạo lớp extension `AddXxx()`.
- **Controller mỏng**: chỉ gọi service, bắt lỗi, trả kết quả. Logic nghiệp vụ nằm trong Service.
- **Lỗi nghiệp vụ**:
  - Service ném `InvalidOperationException` / `ArgumentException` (thông báo tiếng Việt, người dùng đọc được), `UnauthorizedAccessException` khi không phải chủ sở hữu.
  - AdminSite bắt và gán `TempData["Error"]`; Api trả `BadRequest(ex.Message)` / `Forbid()`; không tìm thấy thì service trả `null`/`false` → `NotFound()`.
- **Transaction**: một thao tác ghi nhiều bảng (đổi trạng thái + ghi ví + thông báo...) phải gom vào **một lần `SaveChangesAsync()`**. Thao tác buộc phải lưu nhiều lần (vd. `UserManager.CreateAsync` rồi `AddToRoleAsync`) thì bọc transaction thủ công để lỗi giữa chừng được rollback:
  ```csharp
  await _unitOfWork.BeginTransactionAsync();
  try { /* các bước */ await _unitOfWork.CommitTransactionAsync(); }
  catch { await _unitOfWork.RollbackTransactionAsync(); throw; }
  ```
  Ví dụ đang dùng: `AuthService.RegisterAsync`, `AccountService.CreateAsync`, `CustomerService.CreateAsync`. Gửi email để ngoài transaction.
- **Xóa mềm** với dữ liệu có lịch sử (đồ cho thuê → `ItemStatus.Hidden`, tài khoản → `IsActive = false`, danh mục → `IsActive`). Chỉ xóa cứng khi không còn gì tham chiếu (ảnh, danh mục chưa có đồ).
- **`BuildQuery()` là AsNoTracking**: muốn sửa rồi lưu thì lấy entity bằng `GetByIdAsync` / `GetByIdsAsync`.
- **Tiền**: ví là sổ cái `WalletTransaction`, số dư = tổng các dòng `Completed`. Phí nền tảng 5% (`RentalService.PlatformFeeRate`), doanh thu Dashboard = phí, không phải tổng tiền thuê.
- **Thao tác của quản trị** ghi `AuditLog` (`IAuditLogService.RecordAsync`), thay đổi liên quan khách thì thêm `Notification` (`INotificationService.AddAsync`) trước lần SaveChanges.
- **Không commit `appsettings*.json`** (đã gitignore, chứa mật khẩu). Không in mật khẩu/khóa ra màn hình.
- **Không tự tạo dữ liệu thử trong database của người dùng**. Kiểm tra bằng build, `flutter analyze`, request chỉ đọc; cần ghi dữ liệu thì hỏi trước.
- Commit theo dạng `feat: ...`, `fix: ...` (tiếng Việt). Chỉ commit khi được yêu cầu.

## Lệnh thường dùng (chạy ở thư mục gốc)

```bash
# Build vào thư mục riêng để không đụng DLL đang bị Visual Studio khóa
dotnet build RentMate.Api -o ../rentmate-build/api
dotnet build RentMate.AdminSite -o ../rentmate-build/admin

# Migration (thêm --configuration Migrate khi Visual Studio đang chạy Api)
dotnet ef migrations add TenMigration --project RentMate.Data --startup-project RentMate.Api --configuration Migrate
dotnet ef database update --project RentMate.Data --startup-project RentMate.Api --configuration Migrate

# Flutter
cd rentmate_mobile && flutter analyze
```

Cổng chạy: Api `https://localhost:7130` / `http://localhost:5076` (máy ảo gọi `http://10.0.2.2:5076`), AdminSite `https://localhost:7140`.

## Flutter

- Flutter 3.44: dùng `DropdownButtonFormField.initialValue` (không dùng `value`), `color.withValues(alpha:)` (không dùng `withOpacity`).
- `setState(() { _future = ...; })` dạng khối. Không viết `setState(() => _future = ...)` vì closure trả về Future sẽ ném lỗi.
- Gọi API qua `lib/services/*_service.dart`, kiểm tra kết quả bằng `checkResponse(res)` (tự xử lý 401 → về màn hình đăng nhập).
- Dùng widget chung trong `widgets/ui.dart`: `LoadingView`, `ErrorView`, `EmptyView`, `NoticeBox`, `BusyButton`, `StatusBadge`, `showSnack`, `confirmDialog`, `errorText`.
- Ảnh từ Api là đường dẫn tương đối, hiển thị qua `imageFullUrl()`.

## Skills trong repo (`.agents/skills/`)

- `them-api`: thêm một chức năng xuyên các tầng (Core → Data → Service → Api).
- `them-trang-quan-tri`: thêm một trang trong AdminSite.
- `them-man-hinh-flutter`: thêm một màn hình trong app.

Tài liệu cài đặt cho người mới: `docs/HUONG-DAN-CAI-DAT.md`.
Postman: `docs/postman/` (thêm endpoint mới thì bổ sung request vào collection).
