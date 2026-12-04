using System.Data;
using Microsoft.EntityFrameworkCore;
using RentMate.Core.Enums;
using RentMate.Core.Interfaces.Persistence;
using RentMate.Core.Models;
using RentMate.Core.ViewModels;
using RentMate.Service.Interfaces;

namespace RentMate.Service.Services
{
    public class PlatformWalletService : IPlatformWalletService
    {
        private readonly IUnitOfWork _unitOfWork;
        private readonly IAuditLogService _auditLogService;

        public PlatformWalletService(IUnitOfWork unitOfWork, IAuditLogService auditLogService)
        {
            _unitOfWork = unitOfWork;
            _auditLogService = auditLogService;
        }

        public async Task<PlatformWalletViewModel> GetAsync(string? typeFilter, string? searchTerm, int page = 1)
        {
            // Nguồn tiền vào: phí nền tảng của tất cả các đơn thuê đã hoàn tất (khớp đúng công thức Dashboard)
            var completedRentals = await _unitOfWork.Rentals
                .BuildQuery(r => r.Status == RentalStatus.Completed)
                .Select(r => new
                {
                    r.Id,
                    ItemName = r.Item.ItemName,
                    RenterName = r.Renter.FullName,
                    OwnerName = r.Item.Owner.FullName,
                    r.TotalPrice,
                    r.PlatformFeeRate,
                    CreatedAt = r.CompletedAt ?? r.RequestedAt
                })
                .ToListAsync();

            var incomeEntries = completedRentals
                .Select(r => new PlatformWalletEntryViewModel
                {
                    IsIncome = true,
                    Amount = RentalService.PlatformFee(r.TotalPrice, r.PlatformFeeRate),
                    CreatedAt = r.CreatedAt,
                    RentalId = r.Id,
                    ItemName = r.ItemName,
                    RenterName = r.RenterName,
                    OwnerName = r.OwnerName,
                    RentalTotalPrice = r.TotalPrice,
                    PlatformFeeRate = r.PlatformFeeRate
                })
                .Where(e => e.Amount > 0)
                .ToList();

            // Nguồn tiền ra: các giao dịch Admin rút từ ví sàn
            var withdrawRows = await _unitOfWork.WalletTransactions
                .BuildQuery(w =>
                    w.Type == WalletTransactionType.PlatformWithdraw &&
                    w.Status == WalletTransactionStatus.Completed)
                .Select(w => new
                {
                    w.Id,
                    w.Amount,
                    w.CreatedAt,
                    w.Note,
                    ActorName = w.User.FullName
                })
                .ToListAsync();

            var withdrawEntries = withdrawRows
                .Select(w => new PlatformWalletEntryViewModel
                {
                    IsIncome = false,
                    Amount = w.Amount, // số âm
                    CreatedAt = w.CreatedAt,
                    TransactionId = w.Id,
                    ActorName = w.ActorName,
                    Note = w.Note
                })
                .ToList();

            decimal totalEarned = incomeEntries.Sum(e => e.Amount);
            decimal totalWithdrawn = withdrawEntries.Sum(e => -e.Amount);
            decimal availableBalance = totalEarned - totalWithdrawn;

            IEnumerable<PlatformWalletEntryViewModel> combined = typeFilter switch
            {
                "income" => incomeEntries,
                "withdraw" => withdrawEntries,
                _ => incomeEntries.Concat(withdrawEntries)
            };

            if (!string.IsNullOrWhiteSpace(searchTerm))
            {
                string kw = searchTerm.Trim();
                combined = combined.Where(e =>
                    (e.RentalId.HasValue && ($"#{e.RentalId}".Contains(kw, StringComparison.OrdinalIgnoreCase) || e.RentalId.Value.ToString().Contains(kw))) ||
                    (!string.IsNullOrEmpty(e.ItemName) && e.ItemName.Contains(kw, StringComparison.OrdinalIgnoreCase)) ||
                    (!string.IsNullOrEmpty(e.RenterName) && e.RenterName.Contains(kw, StringComparison.OrdinalIgnoreCase)) ||
                    (!string.IsNullOrEmpty(e.OwnerName) && e.OwnerName.Contains(kw, StringComparison.OrdinalIgnoreCase)) ||
                    (!string.IsNullOrEmpty(e.ActorName) && e.ActorName.Contains(kw, StringComparison.OrdinalIgnoreCase)) ||
                    (!string.IsNullOrEmpty(e.Note) && e.Note.Contains(kw, StringComparison.OrdinalIgnoreCase)));
            }

            var ordered = combined
                .OrderByDescending(e => e.CreatedAt)
                .ToList();

            const int pageSize = 10;
            int totalCount = ordered.Count;
            int totalPages = Math.Max(1, (totalCount + pageSize - 1) / pageSize);
            page = Math.Clamp(page, 1, totalPages);

            return new PlatformWalletViewModel
            {
                TotalEarned = totalEarned,
                TotalWithdrawn = totalWithdrawn,
                AvailableBalance = availableBalance,
                CompletedRentalCount = incomeEntries.Count,
                WithdrawCount = withdrawEntries.Count,
                TypeFilter = typeFilter,
                SearchTerm = searchTerm,
                Page = page,
                PageSize = pageSize,
                TotalCount = totalCount,
                Entries = ordered.Skip((page - 1) * pageSize).Take(pageSize).ToList()
            };
        }

        public async Task WithdrawAsync(
            decimal amount,
            string bankName,
            string bankAccountNumber,
            string bankAccountName,
            string? note,
            string actorUserId,
            string ipAddress)
        {
            if (amount <= 0)
                throw new ArgumentException("Số tiền rút phải lớn hơn 0.");

            bankName = bankName?.Trim() ?? string.Empty;
            bankAccountNumber = bankAccountNumber?.Trim() ?? string.Empty;
            bankAccountName = bankAccountName?.Trim() ?? string.Empty;

            if (string.IsNullOrWhiteSpace(bankName) ||
                string.IsNullOrWhiteSpace(bankAccountNumber) ||
                string.IsNullOrWhiteSpace(bankAccountName))
            {
                throw new ArgumentException("Vui lòng nhập đầy đủ tên ngân hàng, số tài khoản và tên chủ tài khoản.");
            }

            if (bankName.Length > 100 || bankAccountNumber.Length > 50 || bankAccountName.Length > 100)
                throw new ArgumentException("Thông tin tài khoản ngân hàng quá dài.");

            // Khóa Serializable để 2 thao tác rút gửi cùng lúc không rút vượt số dư ví sàn
            await _unitOfWork.BeginTransactionAsync(IsolationLevel.Serializable);
            try
            {
                var completedRentals = await _unitOfWork.Rentals
                    .BuildQuery(r => r.Status == RentalStatus.Completed)
                    .Select(r => new { r.TotalPrice, r.PlatformFeeRate })
                    .ToListAsync();

                decimal totalEarned = completedRentals.Sum(r => RentalService.PlatformFee(r.TotalPrice, r.PlatformFeeRate));

                decimal totalWithdrawn = await _unitOfWork.WalletTransactions
                    .BuildQuery(w =>
                        w.Type == WalletTransactionType.PlatformWithdraw &&
                        w.Status == WalletTransactionStatus.Completed)
                    .SumAsync(w => (decimal?)(-w.Amount)) ?? 0m;

                decimal availableBalance = totalEarned - totalWithdrawn;

                if (amount > availableBalance)
                {
                    throw new InvalidOperationException(
                        $"Số tiền rút vượt quá số dư ví sàn hiện có ({availableBalance:N0} đ).");
                }

                string cleanNote = string.IsNullOrWhiteSpace(note)
                    ? $"{bankName} · {bankAccountNumber} · {bankAccountName}"
                    : $"{bankName} · {bankAccountNumber} · {bankAccountName} — {note.Trim()}";

                if (cleanNote.Length > 500)
                    cleanNote = cleanNote[..500];

                DateTime now = DateTime.UtcNow;

                var transaction = new WalletTransaction
                {
                    UserId = actorUserId,
                    Amount = -amount,
                    Type = WalletTransactionType.PlatformWithdraw,
                    Status = WalletTransactionStatus.Completed,
                    Note = cleanNote,
                    ProcessedByUserId = actorUserId,
                    ProcessedAt = now,
                    CreatedAt = now
                };

                await _unitOfWork.WalletTransactions.AddAsync(transaction);
                await _unitOfWork.SaveChangesAsync();

                await _auditLogService.RecordAsync(
                    "PlatformWithdraw",
                    "PlatformWallet",
                    transaction.Id.ToString(),
                    $"Rút {amount:N0} đ từ ví sàn về {bankName} ({bankAccountNumber} - {bankAccountName}).",
                    ipAddress,
                    actorUserId);

                await _unitOfWork.CommitTransactionAsync();
            }
            catch
            {
                await _unitOfWork.RollbackTransactionAsync();
                throw;
            }
        }
    }
}
