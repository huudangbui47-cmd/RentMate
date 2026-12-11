using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using RentMate.AdminSite.Infrastructure.Storage;
using RentMate.Core.Enums;
using RentMate.Core.ViewModels;
using RentMate.Service.Interfaces;

namespace RentMate.AdminSite.Areas.Management.Controllers
{
    [Area("Management")]
    [Authorize(Roles = "Admin,Manager")]
    public class CustomerController : ManagementControllerBase
    {
        private readonly ICustomerService _customerService;
        private readonly IWebHostEnvironment _env;
        private readonly IFileStorageService _fileStorageService;

        public CustomerController(
            ICustomerService customerService,
            IWebHostEnvironment env,
            IFileStorageService fileStorageService)
        {
            _customerService = customerService;
            _env = env;
            _fileStorageService = fileStorageService;
        }

        public async Task<IActionResult> Index(string? searchTerm, bool? isActive, IdentityStatus? identityStatus, int page = 1)
        {
            var model = await _customerService.SearchAsync(searchTerm, isActive, identityStatus, page);

            return View(model);
        }

        // Thêm, sửa, đặt lại mật khẩu khách: chỉ Admin. Manager chỉ xem và khóa/mở khóa.
        [HttpGet]
        [Authorize(Roles = "Admin")]
        public IActionResult Create()
        {
            return View(new CustomerViewModel());
        }

        [HttpPost]
        [ValidateAntiForgeryToken]
        [Authorize(Roles = "Admin")]
        public async Task<IActionResult> Create(CustomerViewModel model)
        {
            // Khách mới chưa có Id; Id là string không null nên MVC tự coi là bắt buộc
            ModelState.Remove(nameof(CustomerViewModel.Id));

            if (!ModelState.IsValid)
                return View(model);

            try
            {
                bool emailSent = await _customerService.CreateAsync(model, GetCurrentUserId(), GetIpAddress());

                if (emailSent)
                    TempData["Success"] = "Thêm khách hàng thành công. Mật khẩu tạm đã được gửi vào email của khách.";
                else
                    TempData["Error"] = "Đã thêm khách hàng nhưng chưa gửi được email mật khẩu tạm. Hãy kiểm tra cấu hình email rồi bấm Đặt lại mật khẩu để gửi lại.";

                return RedirectToAction(nameof(Index));
            }
            catch (InvalidOperationException ex)
            {
                ModelState.AddModelError(string.Empty, ex.Message);

                return View(model);
            }
        }

        // Sửa bằng modal trên trang danh sách: trả JSON để modal giữ nguyên dữ liệu khi có lỗi
        [HttpPost]
        [ValidateAntiForgeryToken]
        [Authorize(Roles = "Admin")]
        public async Task<IActionResult> Edit(CustomerViewModel model)
        {
            if (!ModelState.IsValid)
                return BadRequest(new { message = GetFirstModelError() });

            try
            {
                await _customerService.UpdateAsync(model, GetCurrentUserId(), GetIpAddress());

                TempData["Success"] = "Cập nhật khách hàng thành công.";

                return Ok();
            }
            catch (InvalidOperationException ex)
            {
                return BadRequest(new { message = ex.Message });
            }
        }

        // Mật khẩu tạm được gửi thẳng vào email của khách, không hiện trên trang
        [HttpPost]
        [ValidateAntiForgeryToken]
        [Authorize(Roles = "Admin")]
        public async Task<IActionResult> ResetPassword(string id)
        {
            try
            {
                bool emailSent = await _customerService.ResetPasswordAsync(id, GetCurrentUserId(), GetIpAddress());

                if (emailSent)
                    TempData["Success"] = "Đặt lại mật khẩu thành công. Mật khẩu tạm đã được gửi vào email của khách.";
                else
                    TempData["Error"] = "Đã đặt lại mật khẩu nhưng chưa gửi được email cho khách. Hãy kiểm tra cấu hình email rồi thử lại.";
            }
            catch (InvalidOperationException ex)
            {
                TempData["Error"] = ex.Message;
            }

            return RedirectToAction(nameof(Index));
        }

        [HttpPost]
        [ValidateAntiForgeryToken]
        public async Task<IActionResult> ToggleActive(string id, bool isActive)
        {
            try
            {
                await _customerService.SetActiveAsync(id, isActive, GetCurrentUserId(), GetIpAddress());

                TempData["Success"] = isActive ? "Mở khóa khách hàng thành công." : "Khóa khách hàng thành công.";
            }
            catch (InvalidOperationException ex)
            {
                TempData["Error"] = ex.Message;
            }

            return RedirectToAction(nameof(Index));
        }

        [HttpPost]
        [ValidateAntiForgeryToken]
        public async Task<IActionResult> ApproveIdentity(string id, IdentityStatus? returnIdentityStatus)
        {
            try
            {
                await _customerService.ApproveIdentityAsync(id, GetCurrentUserId(), GetIpAddress());
                TempData["Success"] = "Đã duyệt xác thực CCCD cho khách hàng.";
            }
            catch (InvalidOperationException ex)
            {
                TempData["Error"] = ex.Message;
            }

            return RedirectToAction(nameof(Index), new { identityStatus = returnIdentityStatus });
        }

        [HttpPost]
        [ValidateAntiForgeryToken]
        public async Task<IActionResult> RejectIdentity(string id, string reason, IdentityStatus? returnIdentityStatus)
        {
            try
            {
                await _customerService.RejectIdentityAsync(id, reason, GetCurrentUserId(), GetIpAddress());
                TempData["Success"] = "Đã từ chối hồ sơ CCCD và thông báo cho khách hàng.";
            }
            catch (InvalidOperationException ex)
            {
                TempData["Error"] = ex.Message;
            }

            return RedirectToAction(nameof(Index), new { identityStatus = returnIdentityStatus });
        }

        // Công cụ Dev: đặt lại xác thực CCCD của 1 khách hàng để test lại nhiều lần (chỉ Development)
        [HttpPost]
        [ValidateAntiForgeryToken]
        public async Task<IActionResult> DevResetIdentity(string id, IdentityStatus? returnIdentityStatus)
        {
            if (!_env.IsDevelopment())
                return NotFound();

            try
            {
                var (_, urls) = await _customerService.DevResetIdentityAsync(id, GetCurrentUserId(), GetIpAddress());
                foreach (var url in urls) _fileStorageService.Delete(url);
                TempData["Success"] = "[Dev] Đã đặt lại trạng thái xác thực CCCD cho khách hàng.";
            }
            catch (InvalidOperationException ex)
            {
                TempData["Error"] = ex.Message;
            }

            return RedirectToAction(nameof(Index), new { identityStatus = returnIdentityStatus });
        }

        private string GetFirstModelError()
        {
            return ModelState.Values.SelectMany(v => v.Errors).Select(e => e.ErrorMessage).FirstOrDefault(message => !string.IsNullOrWhiteSpace(message)) ?? "Dữ liệu không hợp lệ.";
        }
    }
}
