using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using RentMate.Service.Interfaces;

namespace RentMate.AdminSite.Areas.Management.Controllers
{
    [Area("Management")]
    [Authorize(Roles = "Admin,Manager")]
    public class DashboardController : Controller
    {
        private readonly IDashboardService _dashboardService;

        public DashboardController(IDashboardService dashboardService)
        {
            _dashboardService = dashboardService;
        }

        public async Task<IActionResult> Index()
        {
            var model = await _dashboardService.GetAsync();

            return View(model);
        }

        [HttpGet]
        public async Task<IActionResult> PendingCounts()
        {
            Response.Headers["Cache-Control"] = "no-store";
            var counts = await _dashboardService.GetPendingCountsAsync();
            return Json(counts);
        }
    }
}
