namespace RentMate.Core.ViewModels
{
    public class PlatformWalletEntryViewModel
    {
        public bool IsIncome { get; set; }

        public decimal Amount { get; set; }

        public DateTime CreatedAt { get; set; }

        // Thông tin đơn thuê (khi là giao dịch cộng phí sàn)
        public int? RentalId { get; set; }

        public string? ItemName { get; set; }

        public string? RenterName { get; set; }

        public string? OwnerName { get; set; }

        public decimal? RentalTotalPrice { get; set; }

        public decimal? PlatformFeeRate { get; set; }

        // Thông tin rút tiền (khi Admin rút từ ví sàn)
        public int? TransactionId { get; set; }

        public string? ActorName { get; set; }

        public string? Note { get; set; }

        public string TypeText => IsIncome ? "Phí sàn đơn thuê" : "Rút tiền ví sàn";
    }
}
