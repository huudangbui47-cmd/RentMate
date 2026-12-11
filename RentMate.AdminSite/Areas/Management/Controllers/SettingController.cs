using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using RentMate.AdminSite.Infrastructure.Storage;
using RentMate.Service.Interfaces;

namespace RentMate.AdminSite.Areas.Management.Controllers
{
    // Cài đặt hệ thống (phí, giới hạn, tài khoản nhận tiền...): liên quan tiền nên chỉ Admin
    [Area("Management")]
    [Authorize(Roles = "Admin")]
    public class SettingController : ManagementControllerBase
    {
        // Ô nhập trên trang có tên "setting.<Key>"
        private const string FieldPrefix = "setting.";

        private readonly ISystemSettingService _settingService;
        private readonly ICustomerService _customerService;
        private readonly IRentalService _rentalService;
        private readonly IWebHostEnvironment _env;
        private readonly IFileStorageService _fileStorageService;

        public SettingController(
            ISystemSettingService settingService,
            ICustomerService customerService,
            IRentalService rentalService,
            IWebHostEnvironment env,
            IFileStorageService fileStorageService)
        {
            _settingService = settingService;
            _customerService = customerService;
            _rentalService = rentalService;
            _env = env;
            _fileStorageService = fileStorageService;
        }

        public async Task<IActionResult> Index()
        {
            if (_env.IsDevelopment())
            {
                ViewBag.IdentityCustomers = await _customerService.GetCustomersWithIdentityAsync();
            }

            return View(await _settingService.GetAllForManagementAsync());
        }

        [HttpPost]
        [ValidateAntiForgeryToken]
        public async Task<IActionResult> Save(IFormCollection form)
        {
            var values = form.Keys
                .Where(k => k.StartsWith(FieldPrefix, StringComparison.Ordinal))
                .ToDictionary(k => k[FieldPrefix.Length..], k => (string?)form[k].ToString());

            try
            {
                await _settingService.UpdateAsync(values, GetCurrentUserId(), GetIpAddress());

                TempData["Success"] = "Đã lưu cài đặt hệ thống.";
            }
            catch (InvalidOperationException ex)
            {
                TempData["Error"] = ex.Message;
            }

            return RedirectToAction(nameof(Index));
        }

        // Công cụ Dev (ẩn trong Cài đặt hệ thống): đặt lại xác thực CCCD cho 1 khách hoặc toàn bộ
        [HttpPost]
        [ValidateAntiForgeryToken]
        public async Task<IActionResult> DevResetIdentity(string? customerId)
        {
            if (!_env.IsDevelopment())
                return NotFound();

            try
            {
                var (count, urls) = await _customerService.DevResetIdentityAsync(customerId, GetCurrentUserId(), GetIpAddress());
                foreach (var url in urls) _fileStorageService.Delete(url);

                TempData["Success"] = count == 0
                    ? "[Dev] Không có tài khoản nào đang có dữ liệu CCCD để đặt lại."
                    : $"[Dev] Đã đặt lại xác thực CCCD cho {count} tài khoản và xóa {urls.Count} ảnh CCCD cũ.";
            }
            catch (InvalidOperationException ex)
            {
                TempData["Error"] = ex.Message;
            }

            return RedirectToAction(nameof(Index));
        }

        // Công cụ Dev (ẩn trong Cài đặt hệ thống): dọn sạch đơn thuê & ảnh biên bản test
        [HttpPost]
        [ValidateAntiForgeryToken]
        public async Task<IActionResult> DevCleanupTestRentals()
        {
            if (!_env.IsDevelopment())
                return NotFound();

            try
            {
                var (deletedRentals, imageUrls) = await _rentalService.DevCleanupAllRentalsAsync(GetCurrentUserId(), GetIpAddress());
                foreach (var url in imageUrls) _fileStorageService.Delete(url);

                TempData["Success"] = $"[Dev] Đã dọn sạch {deletedRentals} đơn thuê test và {imageUrls.Count} ảnh biên bản/khiếu nại. Danh mục, sản phẩm và tài khoản được giữ nguyên.";
            }
            catch (Exception ex) when (ex is InvalidOperationException or ArgumentException)
            {
                TempData["Error"] = ex.Message;
            }

            return RedirectToAction(nameof(Index));
        }
    }
}
