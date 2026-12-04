namespace RentMate.Core.ViewModels
{
    public class PlatformWalletViewModel
    {
        public decimal TotalEarned { get; set; }

        public decimal TotalWithdrawn { get; set; }

        public decimal AvailableBalance { get; set; }

        public int CompletedRentalCount { get; set; }

        public int WithdrawCount { get; set; }

        // Bộ lọc: "" (tất cả), "income" (phí sàn), "withdraw" (rút tiền)
        public string? TypeFilter { get; set; }

        public string? SearchTerm { get; set; }

        public int Page { get; set; } = 1;

        public int PageSize { get; set; } = 10;

        public int TotalCount { get; set; }

        public int TotalPages => Math.Max(1, (TotalCount + PageSize - 1) / PageSize);

        public List<PlatformWalletEntryViewModel> Entries { get; set; } = new();
    }
}
