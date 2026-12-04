using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using RentMate.Service.Interfaces;

namespace RentMate.AdminSite.Areas.Management.Controllers
{
    // Ví phí nền tảng: chỉ riêng Admin được xem và rút tiền
    [Area("Management")]
    [Authorize(Roles = "Admin")]
    public class PlatformWalletController : ManagementControllerBase
    {
        private readonly IPlatformWalletService _platformWalletService;

        public PlatformWalletController(IPlatformWalletService platformWalletService)
        {
            _platformWalletService = platformWalletService;
        }

        public async Task<IActionResult> Index(string? typeFilter, string? searchTerm, int page = 1)
        {
            var model = await _platformWalletService.GetAsync(typeFilter, searchTerm, page);

            return View(model);
        }

        [HttpPost]
        [ValidateAntiForgeryToken]
        public async Task<IActionResult> Withdraw(
            decimal amount,
            string bankName,
            string bankAccountNumber,
            string bankAccountName,
            string? note)
        {
            try
            {
                await _platformWalletService.WithdrawAsync(
                    amount,
                    bankName,
                    bankAccountNumber,
                    bankAccountName,
                    note,
                    GetCurrentUserId(),
                    GetIpAddress());

                TempData["Success"] = $"Đã ghi nhận rút {amount:N0} đ từ ví sàn thành công.";
            }
            catch (InvalidOperationException ex)
            {
                TempData["Error"] = ex.Message;
            }
            catch (ArgumentException ex)
            {
                TempData["Error"] = ex.Message;
            }

            return RedirectToAction(nameof(Index));
        }
    }
}
