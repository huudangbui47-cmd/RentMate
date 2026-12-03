---
name: them-api
description: Thêm hoặc sửa một chức năng backend của RentMate xuyên các tầng Core → Data → Service → Api (entity, migration, DTO, service, controller, đăng ký DI). Dùng khi cần API mới cho app Flutter hoặc thêm cột/bảng mới.
---

# Thêm chức năng backend (RentMate)

Đọc `AGENTS.md` trước. Mở một chức năng tương tự đang có (vd. Item: `Models/Item.cs`, `ItemConfiguration.cs`, `ItemService.cs`, `ItemsController.cs`) và làm theo đúng hình dạng đó.

## Các bước

1. **Core**
   - Entity mới: `RentMate.Core/Models/<Ten>.cs`, kế thừa `BaseEntity`, navigation property khởi tạo `= new List<...>()`.
   - Enum mới: `RentMate.Core/Enums/<Ten>.cs`, gán số rõ ràng (`= 1, = 2`), không đổi số của giá trị cũ.
   - Bảng mới: thêm `IRepository<Ten>` vào `IUnitOfWork` và `UnitOfWork`.

2. **Data**
   - Cấu hình Fluent API trong `RentMate.Data/Configurations/<Nhóm>/<Ten>Configuration.cs` (độ dài chuỗi, `HasPrecision(18, 2)` cho tiền, quan hệ và `OnDelete`).
   - Tạo migration (thêm `--configuration Migrate` nếu Visual Studio đang chạy):
     ```bash
     dotnet ef migrations add TenMigration --project RentMate.Data --startup-project RentMate.Api --configuration Migrate
     ```
   - Đọc file migration vừa tạo, chắc chắn không có lệnh xóa cột/bảng ngoài ý muốn.

3. **Service**
   - DTO trong `RentMate.Service/DTOs/<Nhóm>/` (request và response tách riêng).
   - Thêm hàm vào `Interfaces/I<Ten>Service.cs` rồi cài đặt trong `Services/<Ten>Service.cs`.
   - Kiểm tra dữ liệu và quyền trong service, ném `ArgumentException`/`InvalidOperationException` (tiếng Việt) hoặc `UnauthorizedAccessException`. Không tìm thấy thì trả `null`/`false`.
   - Ghi nhiều bảng → gom vào **một** `SaveChangesAsync()`. Buộc phải lưu nhiều lần → bọc transaction.
   - Muốn sửa entity: lấy bằng `GetByIdAsync`/`GetByIdsAsync` (`BuildQuery` không tracking).
   - Ảnh hưởng tới khách khác → `INotificationService.AddAsync(...)` trước SaveChanges.

4. **Api**
   - Controller trong `RentMate.Api/Controllers/`, `[Route("api/[controller]")]`, `[Authorize]` cho chức năng cần đăng nhập.
   - Lấy userId bằng `User.FindFirstValue(ClaimTypes.NameIdentifier)`.
   - Bắt `ArgumentException`/`InvalidOperationException` → `BadRequest(ex.Message)`, `UnauthorizedAccessException` → `Forbid()`, `null` → `NotFound()`.
   - Service mới: đăng ký trong `RentMate.Api/Program.cs` (và `RentMate.AdminSite/Program.cs` nếu AdminSite cũng dùng hoặc service khác phụ thuộc vào nó).

5. **Kiểm tra**
   - Build cả hai host vào thư mục riêng: `dotnet build RentMate.Api -o ../rentmate-build/api`, `dotnet build RentMate.AdminSite -o ../rentmate-build/admin`.
   - Chạy thử bằng request chỉ đọc hoặc request thiếu token (mong đợi 401). Không tự tạo dữ liệu trong database của người dùng.
   - Có migration mới → nhắc người dùng chạy `dotnet ef database update` và báo cả nhóm.
   - Thêm request cho endpoint mới vào `docs/postman/RentMate.postman_collection.json`.
