using RentMate.Core.Enums;

namespace RentMate.Core.Models
{
    public class Rental : BaseEntity
    {
        public DateTime StartDate { get; set; }

        public DateTime EndDate { get; set; }

        public decimal PricePerDay { get; set; }

        public decimal DepositAmount { get; set; }

        public decimal TotalPrice { get; set; }

        // Tỉ lệ phí nền tảng lúc đặt đơn (0.05 = 5%). Admin đổi phí sau đó thì đơn cũ vẫn giữ tỉ lệ cũ.
        public decimal PlatformFeeRate { get; set; } = 0.05m;

        public string? RequestNote { get; set; }

        public RentalStatus Status { get; set; }
            = RentalStatus.Pending;

        public DateTime RequestedAt { get; set; }
            = DateTime.UtcNow;

        public DateTime? ApprovedAt { get; set; }

        public DateTime? ReceivedAt { get; set; }

        public DateTime? ReturnedAt { get; set; }

        public DateTime? CompletedAt { get; set; }

        // Bồi thường hư hỏng: trừ vào tiền cọc, chủ đồ nhận phần này
        public decimal DamageAmount { get; set; }

        public string? DamageNote { get; set; }

        public DateTime? DamageClaimedAt { get; set; }

        // Người thuê khiếu nại / tranh chấp, quản trị viên phân xử
        public string? DisputeReason { get; set; }

        public DateTime? DisputedAt { get; set; }

        // Phân loại tranh chấp: DamageClaim | SuspectedSwap | DeliveryRejected | HiddenDefect
        public string? DisputeType { get; set; }

        // Mốc thời gian người thuê báo lỗi ẩn trong khung giờ vàng (InspectionWindowHours giờ đầu)
        public DateTime? HiddenDefectReportedAt { get; set; }

        // Ảnh bằng chứng đính kèm khi từ chối nhận hàng hoặc báo lỗi ẩn (phân tách bằng ký tự xuống dòng)
        public string? DisputeEvidenceUrls { get; set; }

        public string? ResolutionNote { get; set; }

        // Lý do hủy (vd. người thuê từ chối nhận vì giao sai món)
        public string? CancelReason { get; set; }

        // Giao nhận: gặp trực tiếp hoặc giao qua GHN
        public DeliveryMethod DeliveryMethod { get; set; } = DeliveryMethod.Meetup;

        public string? ShipToName { get; set; }

        public string? ShipToPhone { get; set; }

        // Số nhà, tên đường
        public string? ShipToAddress { get; set; }

        // Mã quận/phường theo danh mục của GHN
        public int? ShipToDistrictId { get; set; }

        public string? ShipToWardCode { get; set; }

        // "Phường X, Quận Y, Tỉnh Z" để hiển thị
        public string? ShipToAreaText { get; set; }

        public string? ShippingOrderCode { get; set; }

        public decimal? ShippingFee { get; set; }

        public DateTime? ShippingCreatedAt { get; set; }

        public DateTime? ExpectedDeliveryAt { get; set; }

        // Vận chuyển chiều trả về & chống bấm trả khống
        public DeliveryMethod ReturnDeliveryMethod { get; set; } = DeliveryMethod.Meetup;

        public string? ReturnShippingOrderCode { get; set; }

        public decimal? ReturnShippingFee { get; set; }

        public DateTime? ReturnShippingCreatedAt { get; set; }

        // Mốc shipper GHN lấy hàng trả (dừng tính ngày trễ) & giao tới tay chủ đồ (bắt đầu tính 3 ngày kiểm tra)
        public DateTime? ReturnPickedAt { get; set; }

        public DateTime? ReturnDeliveredAt { get; set; }

        // Mốc chủ đồ xác nhận đã nhận lại đồ (cho đơn trả trực tiếp Meetup)
        public DateTime? OwnerConfirmedReturnAt { get; set; }

        // Quá hạn trả đồ & trả đồ sớm
        public int LateDays { get; set; }

        public decimal LateFee { get; set; }

        public decimal EarlyReturnRefund { get; set; }

        // Gia hạn thuê (đã tạm trừ PendingExtensionAmount vào ví tạm giữ chờ chủ đồ duyệt)
        public DateTime? PendingExtensionEndDate { get; set; }

        public decimal PendingExtensionAmount { get; set; }

        public DateTime? PendingExtensionRequestedAt { get; set; }

        // Phần thiệt hại / phí phạt vượt quá tiền cọc được ghi vào nợ UnpaidPenaltyAmount của người thuê
        public decimal ExceedDepositPenalty { get; set; }

        // Đồ đến tay trễ hơn ngày bắt đầu: số ngày đã lùi hạn trả,
        // hoặc tiền thuê hoàn lại khi không lùi được (vướng lịch người thuê sau)
        public int ShiftedDays { get; set; }

        public decimal LateDeliveryRefund { get; set; }

        // Ưu đãi thuê dài ngày áp dụng lúc đặt đơn (giữ lại để tính hoàn tiền), TotalPrice đã trừ DiscountAmount
        public int DiscountPercent { get; set; }

        public decimal DiscountAmount { get; set; }

        // Foreign Keys
        public int ItemId { get; set; }

        public string RenterId { get; set; } = string.Empty;

        // Navigation
        public Item Item { get; set; } = null!;

        public ApplicationUser Renter { get; set; } = null!;

        public ICollection<Payment> Payments { get; set; }
            = new List<Payment>();

        public ICollection<ConditionReport> ConditionReports { get; set; }
            = new List<ConditionReport>();

        public ICollection<Review> Reviews { get; set; }
            = new List<Review>();

        public ICollection<ChatMessage> ChatMessages { get; set; }
            = new List<ChatMessage>();
    }
}