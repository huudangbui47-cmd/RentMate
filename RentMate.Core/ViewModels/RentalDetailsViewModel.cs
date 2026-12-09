using RentMate.Core.Enums;

namespace RentMate.Core.ViewModels
{
    public class RentalDetailsViewModel
    {
        public int Id { get; set; }
        public string ItemName { get; set; } = string.Empty;
        public string CategoryName { get; set; } = string.Empty;

        public string RenterName { get; set; } = string.Empty;
        public string? RenterEmail { get; set; }
        public string? RenterPhone { get; set; }
        public string? RenterCitizenIdNumber { get; set; }
        public IdentityStatus RenterIdentityStatus { get; set; }
        public decimal RenterUnpaidPenaltyAmount { get; set; }

        public string RenterIdentityStatusText => RenterIdentityStatus switch
        {
            IdentityStatus.Verified => "Đã xác thực CCCD",
            IdentityStatus.Pending => "Chờ duyệt CCCD",
            IdentityStatus.Rejected => "CCCD bị từ chối",
            _ => "Chưa xác thực CCCD"
        };

        public string OwnerName { get; set; } = string.Empty;
        public string? OwnerEmail { get; set; }
        public string? OwnerPhone { get; set; }

        public DateTime StartDate { get; set; }
        public DateTime EndDate { get; set; }
        public decimal PricePerDay { get; set; }
        public decimal DepositAmount { get; set; }
        public decimal TotalPrice { get; set; }
        public string? RequestNote { get; set; }
        public RentalStatus Status { get; set; }

        public DateTime RequestedAt { get; set; }
        public DateTime? ApprovedAt { get; set; }
        public DateTime? ReceivedAt { get; set; }
        public DateTime? ReturnedAt { get; set; }
        public DateTime? CompletedAt { get; set; }

        public decimal DamageAmount { get; set; }
        public string? DamageNote { get; set; }
        public DateTime? DamageClaimedAt { get; set; }
        public string? DisputeReason { get; set; }
        public DateTime? DisputedAt { get; set; }
        public string? DisputeType { get; set; }
        public DateTime? HiddenDefectReportedAt { get; set; }
        public string? DisputeEvidenceUrls { get; set; }
        public string? ResolutionNote { get; set; }
        public string? ItemKnownDefects { get; set; }

        public string? CancelReason { get; set; }
        public DeliveryMethod DeliveryMethod { get; set; }
        public string? ShipToText { get; set; }
        public string? ShippingOrderCode { get; set; }
        public decimal? ShippingFee { get; set; }
        public DeliveryMethod ReturnDeliveryMethod { get; set; }
        public string? ReturnShippingOrderCode { get; set; }
        public decimal? ReturnShippingFee { get; set; }
        public DateTime? ReturnPickedAt { get; set; }
        public DateTime? ReturnDeliveredAt { get; set; }
        public DateTime? OwnerConfirmedReturnAt { get; set; }
        public bool IsGhnDevMode { get; set; }
        public int LateDays { get; set; }
        public decimal LateFee { get; set; }
        public decimal EarlyReturnRefund { get; set; }
        public DateTime? PendingExtensionEndDate { get; set; }
        public decimal PendingExtensionAmount { get; set; }
        public decimal ExceedDepositPenalty { get; set; }
        public int ShiftedDays { get; set; }
        public decimal LateDeliveryRefund { get; set; }
        public int DiscountPercent { get; set; }
        public decimal DiscountAmount { get; set; }

        public string DeliveryMethodText => DeliveryMethod == DeliveryMethod.Ghn ? "Giao hàng GHN" : "Gặp trực tiếp";
        public string ReturnDeliveryMethodText => ReturnDeliveryMethod == DeliveryMethod.Ghn ? "Trả qua GHN" : "Trả trực tiếp";

        public bool HasDamageClaim => DamageClaimedAt.HasValue;

        public bool HasDisputeOrClaim =>
            HasDamageClaim ||
            Status == RentalStatus.Disputed ||
            !string.IsNullOrWhiteSpace(DisputeReason) ||
            !string.IsNullOrWhiteSpace(ResolutionNote);

        public bool HasSuspectedSwap => ConditionReports.Any(c => c.SuspectedSwap);

        public List<string> DisputeEvidenceList => string.IsNullOrWhiteSpace(DisputeEvidenceUrls)
            ? new List<string>()
            : DisputeEvidenceUrls.Split('\n', StringSplitOptions.RemoveEmptyEntries).ToList();

        public string DisputeTypeText => DisputeType switch
        {
            "SuspectedSwap" => "Cảnh báo nghi tráo / giao sai đồ",
            "DeliveryRejected" => "Người thuê từ chối nhận hàng",
            "HiddenDefect" => "Báo lỗi ẩn trong khung giờ vàng",
            "DamageClaim" => "Khiếu nại bồi thường hư hỏng",
            "ReturnNotReceived" => "Chủ đồ báo chưa nhận lại được đồ",
            "SilentOwnerReturn" => "Chủ đồ im lặng quá hạn sau khi khách báo trả",
            _ => HasSuspectedSwap ? "Cảnh báo nghi tráo / giao sai đồ" : "Tranh chấp / Bồi thường"
        };

        public List<PaymentViewModel> Payments { get; set; } = new();
        public List<ConditionReportViewModel> ConditionReports { get; set; } = new();

        public int NumberOfDays => (EndDate.Date - StartDate.Date).Days + 1;

        public string StatusText => Status switch
        {
            RentalStatus.Pending => "Chờ duyệt",
            RentalStatus.Approved => "Đã duyệt",
            RentalStatus.Rejected => "Từ chối",
            RentalStatus.Cancelled => "Đã hủy",
            RentalStatus.WaitingForPickup => "Chờ nhận đồ",
            RentalStatus.Rented => "Đang thuê",
            RentalStatus.Returned => "Đã trả đồ",
            RentalStatus.Completed => "Hoàn tất",
            RentalStatus.Overdue => "Quá hạn",
            RentalStatus.DamageClaimed => "Chờ xác nhận bồi thường",
            RentalStatus.Disputed => "Đang khiếu nại",
            _ => "Không xác định"
        };
    }
}
