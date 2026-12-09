using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using RentMate.AdminSite.Infrastructure.Storage;
using RentMate.Core.Enums;
using RentMate.Service.Interfaces;

namespace RentMate.AdminSite.Areas.Management.Controllers
{
    [Area("Management")]
    [Authorize(Roles = "Admin,Manager")]
    public class RentalController : ManagementControllerBase
    {
        private readonly IRentalService _rentalService;
        private readonly IWebHostEnvironment _env;
        private readonly IFileStorageService _fileStorageService;

        public RentalController(
            IRentalService rentalService,
            IWebHostEnvironment env,
            IFileStorageService fileStorageService)
        {
            _rentalService = rentalService;
            _env = env;
            _fileStorageService = fileStorageService;
        }

        public async Task<IActionResult> Index(string? searchTerm, RentalStatus? status, int page = 1)
        {
            var model = await _rentalService.SearchAsync(searchTerm, status, page);

            return View(model);
        }

        public async Task<IActionResult> Details(int id)
        {
            var model = await _rentalService.GetDetailsAsync(id);

            if (model == null)
                return NotFound();

            return View(model);
        }

        // Phân xử khiếu nại bồi thường: chốt số tiền trừ cọc
        [HttpPost]
        [ValidateAntiForgeryToken]
        public async Task<IActionResult> ResolveDispute(int id, decimal damageAmount, string? note)
        {
            try
            {
                await _rentalService.ResolveDisputeAsync(id, damageAmount, note, GetCurrentUserId(), GetIpAddress());
                TempData["Success"] = $"Đã phân xử đơn #{id}, tiền đã được chia cho hai bên.";
            }
            catch (InvalidOperationException ex)
            {
                TempData["Error"] = ex.Message;
            }

            return RedirectToAction(nameof(Details), new { id });
        }

        // Phân xử xác nhận lỗi chủ đồ (giao sai món / hỏng sẵn / lỗi ẩn khung giờ vàng): hoàn 100% cho người thuê
        [HttpPost]
        [ValidateAntiForgeryToken]
        public async Task<IActionResult> RefundRenterOwnerFault(int id, string? note)
        {
            try
            {
                await _rentalService.ResolveDisputeRefundRenterAsync(id, note, GetCurrentUserId(), GetIpAddress());
                TempData["Success"] = $"Đã xác nhận lỗi chủ đồ đơn #{id} và hoàn 100% tiền về ví người thuê.";
            }
            catch (InvalidOperationException ex)
            {
                TempData["Error"] = ex.Message;
            }

            return RedirectToAction(nameof(Details), new { id });
        }

        // Hỗ trợ kiểm thử trên môi trường GHN dev: ghi nhận mốc GHN đã lấy hàng trả (picked) / đã giao trả (delivered)
        [HttpPost]
        [ValidateAntiForgeryToken]
        public async Task<IActionResult> SimulateGhnReturnMilestone(int id, string milestone)
        {
            try
            {
                await _rentalService.SimulateGhnReturnMilestoneAsync(id, milestone, GetCurrentUserId(), GetIpAddress());
                TempData["Success"] = milestone == "delivered"
                    ? $"[GHN Dev] Đã ghi nhận GHN giao hàng trả tới chủ đồ cho đơn #{id} (đồng hồ kiểm tra đã bắt đầu)."
                    : $"[GHN Dev] Đã ghi nhận shipper GHN lấy hàng trả cho đơn #{id}.";
            }
            catch (Exception ex) when (ex is InvalidOperationException or ArgumentException)
            {
                TempData["Error"] = ex.Message;
            }

            return RedirectToAction(nameof(Details), new { id });
        }

        // Công cụ Dev: Tua thời gian hỗ trợ kiểm thử nhanh (CHỈ hoạt động ở Development)
        [HttpPost]
        [ValidateAntiForgeryToken]
        public async Task<IActionResult> DevTimeTravel(int id, string actionType)
        {
            if (!_env.IsDevelopment())
                return NotFound();

            try
            {
                var message = await _rentalService.DevTimeTravelAsync(id, actionType, GetCurrentUserId(), GetIpAddress());
                TempData["Success"] = message;
            }
            catch (Exception ex) when (ex is InvalidOperationException or ArgumentException)
            {
                TempData["Error"] = ex.Message;
            }

            return RedirectToAction(nameof(Details), new { id });
        }

        // Công cụ Dev: Dọn sạch toàn bộ đơn thuê test & ảnh biên bản/khiếu nại trên Cloudinary (CHỈ hoạt động ở Development)
        [HttpPost]
        [ValidateAntiForgeryToken]
        public async Task<IActionResult> DevCleanupTestRentals()
        {
            if (!_env.IsDevelopment())
                return NotFound();

            try
            {
                var (deletedRentals, imageUrls) = await _rentalService.DevCleanupAllRentalsAsync(GetCurrentUserId(), GetIpAddress());

                foreach (var url in imageUrls)
                {
                    _fileStorageService.Delete(url);
                }

                TempData["Success"] = $"[Dev] Đã dọn sạch {deletedRentals} đơn thuê test và {imageUrls.Count} ảnh biên bản/khiếu nại. Danh mục, sản phẩm, cài đặt và tài khoản được giữ nguyên.";
            }
            catch (Exception ex) when (ex is InvalidOperationException or ArgumentException)
            {
                TempData["Error"] = ex.Message;
            }

            return RedirectToAction(nameof(Index));
        }
    }
}
