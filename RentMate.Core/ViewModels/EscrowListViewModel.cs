namespace RentMate.Core.ViewModels
{
    public class EscrowListViewModel
    {
        public decimal TotalHeldAmount { get; set; }

        public decimal TotalRentalHeld { get; set; }

        public decimal TotalDepositHeld { get; set; }

        public int HeldRentalCount { get; set; }

        public int ConflictCount { get; set; }

        // Bộ lọc: "" (tất cả đang giữ tiền) hoặc "conflict" (chỉ đơn có mâu thuẫn phạt cọc)
        public string? Filter { get; set; }

        public string? SearchTerm { get; set; }

        public int Page { get; set; } = 1;

        public int PageSize { get; set; } = 10;

        public int TotalCount { get; set; }

        public int TotalPages => Math.Max(1, (TotalCount + PageSize - 1) / PageSize);

        public List<EscrowItemViewModel> Items { get; set; } = new();
    }
}
