using RentMate.Core.Enums;

namespace RentMate.Core.ViewModels
{
    public class EscrowItemViewModel
    {
        public int RentalId { get; set; }

        public string ItemName { get; set; } = string.Empty;

        public string RenterName { get; set; } = string.Empty;

        public string OwnerName { get; set; } = string.Empty;

        public decimal TotalPrice { get; set; }

        public decimal DepositAmount { get; set; }

        public decimal HeldAmount => TotalPrice + DepositAmount;

        public RentalStatus Status { get; set; }

        public decimal DamageAmount { get; set; }

        public string? DamageNote { get; set; }

        public string? DisputeReason { get; set; }

        public string? ResolutionNote { get; set; }

        public DateTime UpdatedAt { get; set; }

        public bool HasConflict => Status == RentalStatus.Disputed || Status == RentalStatus.DamageClaimed;

        public string StatusText => Status switch
        {
            RentalStatus.WaitingForPickup => "Chờ giao đồ",
            RentalStatus.Rented => "Đang thuê",
            RentalStatus.Returned => "Đã trả, chờ kiểm tra",
            RentalStatus.Overdue => "Quá hạn trả",
            RentalStatus.DamageClaimed => "Chủ đồ yêu cầu phạt cọc",
            RentalStatus.Disputed => "Đang khiếu nại phạt cọc",
            _ => Status.ToString()
        };
    }
}
