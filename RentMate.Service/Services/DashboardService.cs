using Microsoft.AspNetCore.Identity;
using Microsoft.EntityFrameworkCore;
using RentMate.Core.Enums;
using RentMate.Core.Interfaces.Persistence;
using RentMate.Core.Models;
using RentMate.Core.ViewModels;
using RentMate.Service.Interfaces;

namespace RentMate.Service.Services
{
    public class DashboardService : IDashboardService
    {
        private readonly IUnitOfWork _unitOfWork;
        private readonly UserManager<ApplicationUser> _userManager;

        public DashboardService(IUnitOfWork unitOfWork, UserManager<ApplicationUser> userManager)
        {
            _unitOfWork = unitOfWork;
            _userManager = userManager;
        }

        public async Task<DashboardViewModel> GetAsync()
        {
            int totalUsers = await _userManager.Users.CountAsync();
            int totalItems = await _unitOfWork.Items.BuildQuery(i => i.Status != ItemStatus.Hidden).CountAsync();
            int availableItems = await _unitOfWork.Items.BuildQuery(i => i.Status == ItemStatus.Available).CountAsync();
            int pendingApprovalItems = await _unitOfWork.Items.BuildQuery(i => i.Status == ItemStatus.PendingApproval).CountAsync();
            int pendingRentals = await _unitOfWork.Rentals.BuildQuery(r => r.Status == RentalStatus.Pending).CountAsync();

            int activeRentals = await _unitOfWork.Rentals
                .BuildQuery(r =>
                    r.Status == RentalStatus.Approved ||
                    r.Status == RentalStatus.WaitingForPickup ||
                    r.Status == RentalStatus.Rented)
                .CountAsync();

            DateTime today = DateTime.UtcNow.Date;

            int overdueRentals = await _unitOfWork.Rentals
                .BuildQuery(r =>
                    r.Status == RentalStatus.Overdue ||
                    (r.Status == RentalStatus.Rented && r.EndDate < today))
                .CountAsync();

            // Doanh thu của RentMate = phí nền tảng trên tiền thuê của các đơn đã hoàn tất.
            // Tiền thuê còn lại thuộc về chủ đồ, tiền cọc trả lại người thuê nên không tính.
            // Tính phí trong bộ nhớ bằng đúng công thức lúc chia tiền (RentalService.PlatformFee) để khớp từng đồng.
            var completedRentals = await _unitOfWork.Rentals
                .BuildQuery(r => r.Status == RentalStatus.Completed)
                .Select(r => new { r.TotalPrice, r.PlatformFeeRate, Date = r.CompletedAt ?? r.RequestedAt })
                .ToListAsync();

            decimal totalRevenue = completedRentals.Sum(r => RentalService.PlatformFee(r.TotalPrice, r.PlatformFeeRate));
            decimal totalRentalValue = completedRentals.Sum(r => r.TotalPrice);

            var latestRentals = await _unitOfWork.Rentals
                .BuildQuery(r => true)
                .OrderByDescending(r => r.RequestedAt)
                .Take(5)
                .Select(r => new RentalListItemViewModel
                {
                    Id = r.Id,
                    ItemName = r.Item.ItemName,
                    RenterName = r.Renter.FullName,
                    OwnerName = r.Item.Owner.FullName,
                    StartDate = r.StartDate,
                    EndDate = r.EndDate,
                    TotalPrice = r.TotalPrice,
                    Status = r.Status,
                    RequestedAt = r.RequestedAt
                })
                .ToListAsync();

            // Doanh thu 6 tháng gần nhất, tháng không có giao dịch hiển thị 0
            DateTime firstMonth = new DateTime(today.Year, today.Month, 1, 0, 0, 0, DateTimeKind.Utc).AddMonths(-5);

            var revenueRaw = completedRentals
                .Where(r => r.Date >= firstMonth)
                .Select(r => new { r.Date.Year, r.Date.Month, Amount = RentalService.PlatformFee(r.TotalPrice, r.PlatformFeeRate) })
                .ToList();

            var monthlyRevenue = Enumerable.Range(0, 6)
                .Select(i => firstMonth.AddMonths(i))
                .Select(m => new MonthlyRevenueViewModel
                {
                    Year = m.Year,
                    Month = m.Month,
                    Revenue = revenueRaw.Where(x => x.Year == m.Year && x.Month == m.Month).Sum(x => x.Amount)
                })
                .ToList();

            var topItems = await _unitOfWork.Items
                .BuildQuery(i => i.Rentals.Any())
                .OrderByDescending(i => i.Rentals.Count)
                .Take(5)
                .Select(i => new TopRentedItemViewModel
                {
                    ItemName = i.ItemName,
                    OwnerName = i.Owner.FullName,
                    RentalCount = i.Rentals.Count
                })
                .ToListAsync();

            // Thống kê theo danh mục cha, tính cả đồ trong các danh mục con
            var categoryStats = await _unitOfWork.Categories
                .BuildQuery(c => c.IsActive && c.ParentCategoryId == null)
                .Select(c => new CategoryStatViewModel
                {
                    CategoryName = c.CategoryName,
                    ItemCount = c.Items.Count(i => i.Status != ItemStatus.Hidden)
                        + c.Children.SelectMany(child => child.Items).Count(i => i.Status != ItemStatus.Hidden)
                })
                .OrderByDescending(c => c.ItemCount)
                .Take(6)
                .ToListAsync();

            return new DashboardViewModel
            {
                TotalUsers = totalUsers,
                TotalItems = totalItems,
                AvailableItems = availableItems,
                PendingApprovalItems = pendingApprovalItems,
                PendingRentals = pendingRentals,
                ActiveRentals = activeRentals,
                OverdueRentals = overdueRentals,
                TotalRevenue = totalRevenue,
                TotalRentalValue = totalRentalValue,
                LatestRentals = latestRentals,
                MonthlyRevenue = monthlyRevenue,
                TopItems = topItems,
                CategoryStats = categoryStats
            };
        }

        public async Task<AdminPendingCountsViewModel> GetPendingCountsAsync()
        {
            DateTime todayVn = DateTime.UtcNow.AddHours(7).Date;

            var pendingRentalsQuery = _unitOfWork.Rentals.BuildQuery(r => r.Status == RentalStatus.Pending);
            var overdueRentalsQuery = _unitOfWork.Rentals.BuildQuery(r =>
                r.Status == RentalStatus.Overdue ||
                (r.Status == RentalStatus.Rented && r.EndDate < todayVn));
            var escrowQuery = _unitOfWork.Rentals.BuildQuery(r =>
                r.Status == RentalStatus.DamageClaimed || r.Status == RentalStatus.Disputed);
            var itemsQuery = _unitOfWork.Items.BuildQuery(i => i.Status == ItemStatus.PendingApproval);
            var customersQuery = _userManager.Users.Where(u => u.IdentityStatus == IdentityStatus.Pending);
            var walletQuery = _unitOfWork.WalletTransactions.BuildQuery(w => w.Status == WalletTransactionStatus.Pending);

            int pendingRentals = await pendingRentalsQuery.CountAsync();
            int overdueRentals = await overdueRentalsQuery.CountAsync();
            int escrow = await escrowQuery.CountAsync();
            int items = await itemsQuery.CountAsync();
            int customers = await customersQuery.CountAsync();
            int wallet = await walletQuery.CountAsync();

            DateTime? latestRentalAt = await _unitOfWork.Rentals
                .BuildQuery(r =>
                    r.Status == RentalStatus.Pending ||
                    r.Status == RentalStatus.Overdue ||
                    r.Status == RentalStatus.DamageClaimed ||
                    r.Status == RentalStatus.Disputed ||
                    (r.Status == RentalStatus.Rented && r.EndDate < todayVn))
                .MaxAsync(r => (DateTime?)r.RequestedAt);

            DateTime? latestItemAt = await itemsQuery.MaxAsync(i => (DateTime?)i.CreatedAt);
            DateTime? latestCustomerAt = await customersQuery.MaxAsync(u => (DateTime?)u.CreatedAt);
            DateTime? latestEscrowAt = await escrowQuery.MaxAsync(r => (DateTime?)(r.DisputedAt ?? r.DamageClaimedAt ?? r.RequestedAt));
            DateTime? latestWalletAt = await walletQuery.MaxAsync(w => (DateTime?)w.CreatedAt);

            int rentalsAttention = pendingRentals + overdueRentals + escrow;
            int total = items + customers + escrow + wallet + pendingRentals + overdueRentals;

            return new AdminPendingCountsViewModel
            {
                Rentals = rentalsAttention,
                PendingRentals = pendingRentals,
                OverdueRentals = overdueRentals,
                Items = items,
                Customers = customers,
                Escrow = escrow,
                Wallet = wallet,
                Total = total,
                LatestRentalAt = latestRentalAt,
                LatestItemAt = latestItemAt,
                LatestCustomerAt = latestCustomerAt,
                LatestEscrowAt = latestEscrowAt,
                LatestWalletAt = latestWalletAt
            };
        }
    }
}
