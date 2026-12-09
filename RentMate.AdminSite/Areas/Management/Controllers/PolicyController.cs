using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using RentMate.Core.ViewModels;
using RentMate.Service.Interfaces;
using RentMate.Service.Services;

namespace RentMate.AdminSite.Areas.Management.Controllers
{
    // Bộ Quy định cho thuê động hiển thị trên app (Admin và Manager đều chỉnh được)
    [Area("Management")]
    [Authorize(Roles = "Admin,Manager")]
    public class PolicyController : ManagementControllerBase
    {
        private readonly ISystemSettingService _settingService;

        public PolicyController(ISystemSettingService settingService)
        {
            _settingService = settingService;
        }

        public async Task<IActionResult> Index()
        {
            return View(await _settingService.GetPoliciesForManagementAsync());
        }

        [HttpPost]
        [ValidateAntiForgeryToken]
        public async Task<IActionResult> Save(RentalPolicyViewModel model)
        {
            if (!ModelState.IsValid)
            {
                var current = await _settingService.GetPoliciesForManagementAsync();
                model.InspectionWindowHours = current.InspectionWindowHours;
                model.LateFeePercent = current.LateFeePercent;
                model.EarlyReturnRefundPercent = current.EarlyReturnRefundPercent;
                model.PendingTimeoutHours = current.PendingTimeoutHours;
                model.LastUpdatedAt = current.LastUpdatedAt;
                TempData["Error"] = ModelState.Values
                    .SelectMany(v => v.Errors)
                    .Select(e => e.ErrorMessage)
                    .FirstOrDefault(m => !string.IsNullOrWhiteSpace(m)) ?? "Vui lòng nhập đầy đủ nội dung quy định.";
                return View(nameof(Index), model);
            }

            try
            {
                await _settingService.UpdatePoliciesAsync(model, GetCurrentUserId(), GetIpAddress());
                TempData["Success"] = "Đã lưu Quy định cho thuê. App sẽ tự động hiển thị nội dung mới trong vòng 30 giây.";
            }
            catch (InvalidOperationException ex)
            {
                TempData["Error"] = ex.Message;
            }

            return RedirectToAction(nameof(Index));
        }

        [HttpPost]
        [ValidateAntiForgeryToken]
        public async Task<IActionResult> ResetDefaults()
        {
            try
            {
                await _settingService.UpdatePoliciesAsync(new RentalPolicyViewModel
                {
                    OwnerPolicy = SystemSettingService.DefaultOwnerPolicy,
                    RenterPolicy = SystemSettingService.DefaultRenterPolicy,
                    CompensationPolicy = SystemSettingService.DefaultCompensationPolicy
                }, GetCurrentUserId(), GetIpAddress());

                // Đồng thời đưa tỷ lệ hoàn trả sớm về mặc định thân thiện 100%
                await _settingService.UpdateAsync(
                    new Dictionary<string, string?> { ["Rental.EarlyReturnRefundPercent"] = "100" },
                    GetCurrentUserId(),
                    GetIpAddress());

                TempData["Success"] = "Đã khôi phục nội dung Quy định cho thuê và tỷ lệ hoàn trả sớm (100%) về mặc định.";
            }
            catch (InvalidOperationException ex)
            {
                TempData["Error"] = ex.Message;
            }

            return RedirectToAction(nameof(Index));
        }
    }
}
