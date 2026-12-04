using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using RentMate.Service.Interfaces;

namespace RentMate.AdminSite.Areas.Management.Controllers
{
    // Ví tạm giữ (Escrow) & xử lý mâu thuẫn phạt cọc: cả Admin và Manager đều xem và xử lý được
    [Area("Management")]
    [Authorize(Roles = "Admin,Manager")]
    public class EscrowController : ManagementControllerBase
    {
        private readonly IRentalService _rentalService;

        public EscrowController(IRentalService rentalService)
        {
            _rentalService = rentalService;
        }

        public async Task<IActionResult> Index(string? filter, string? searchTerm, int page = 1)
        {
            var model = await _rentalService.SearchEscrowAsync(filter, searchTerm, page);

            return View(model);
        }

        [HttpPost]
        [ValidateAntiForgeryToken]
        public async Task<IActionResult> ApprovePenalty(int id, string? note, string? filter, string? searchTerm, int page = 1)
        {
            try
            {
                await _rentalService.ApprovePenaltyAsync(id, note, GetCurrentUserId(), GetIpAddress());
                TempData["Success"] = $"Đã chấp nhận xử phạt đơn #{id}. Tiền bồi thường đã chuyển cho chủ đồ và phần cọc còn lại đã tự động hoàn về ví khách thuê.";
            }
            catch (InvalidOperationException ex)
            {
                TempData["Error"] = ex.Message;
            }
            catch (ArgumentException ex)
            {
                TempData["Error"] = ex.Message;
            }

            return RedirectToAction(nameof(Index), new { filter, searchTerm, page });
        }

        [HttpPost]
        [ValidateAntiForgeryToken]
        public async Task<IActionResult> RequestRenegotiate(int id, string reason, string? filter, string? searchTerm, int page = 1)
        {
            try
            {
                await _rentalService.RequestRenegotiatePenaltyAsync(id, reason, GetCurrentUserId(), GetIpAddress());
                TempData["Success"] = $"Đã gửi thông báo yêu cầu chủ đồ đơn #{id} điều chỉnh lại mức phạt. Tiền vẫn đang được giữ an toàn trong ví tạm giữ.";
            }
            catch (InvalidOperationException ex)
            {
                TempData["Error"] = ex.Message;
            }
            catch (ArgumentException ex)
            {
                TempData["Error"] = ex.Message;
            }

            return RedirectToAction(nameof(Index), new { filter, searchTerm, page });
        }
    }
}
