namespace RentMate.Service.DTOs.Rentals
{
    public class RentalDto
    {
        public int RentalId { get; set; }

        public int ItemId { get; set; }

        public string ItemName { get; set; } = string.Empty;

        // Ảnh chính và danh mục của đồ, app hiện ảnh nhỏ trong danh sách đơn
        public string? ItemImageUrl { get; set; }

        public string CategoryName { get; set; } = string.Empty;

        public string RenterId { get; set; } = string.Empty;

        public string RenterName { get; set; } = string.Empty;

        // SĐT chỉ hiện sau khi đã thanh toán vào Ví tạm giữ (WaitingForPickup trở đi) để chống giao dịch ngoài luồng
        public string? RenterPhone { get; set; }

        public string OwnerId { get; set; } = string.Empty;

        public string OwnerName { get; set; } = string.Empty;

        public string? OwnerPhone { get; set; }

        public DateTime StartDate { get; set; }

        public DateTime EndDate { get; set; }

        public decimal PricePerDay { get; set; }

        public decimal DepositAmount { get; set; }

        public decimal TotalPrice { get; set; }

        // Phí nền tảng của đơn này (theo cài đặt lúc đặt), vd. 5
        public decimal PlatformFeePercent { get; set; }

        public string Status { get; set; } = string.Empty;

        public string? RequestNote { get; set; }

        public DateTime RequestedAt { get; set; }

        // Chủ đồ được hủy đơn đã duyệt nếu người thuê chưa thanh toán sau 24 giờ kể từ lúc này
        public DateTime? ApprovedAt { get; set; }

        public DateTime? ReceivedAt { get; set; }

        public DateTime? ReturnedAt { get; set; }

        public DateTime? CompletedAt { get; set; }

        // Bồi thường / khiếu nại
        public decimal DamageAmount { get; set; }

        public string? DamageNote { get; set; }

        public DateTime? DamageClaimedAt { get; set; }

        public string? DisputeReason { get; set; }

        public string? DisputeType { get; set; }

        public DateTime? HiddenDefectReportedAt { get; set; }

        public List<string> DisputeEvidenceUrls { get; set; } = new();

        public string? ResolutionNote { get; set; }

        // Hạn chót khung giờ vàng báo lỗi ẩn (ReceivedAt + InspectionWindowHours) khi đơn đang Rented
        public DateTime? InspectionDeadline { get; set; }

        // Hạn chót để app hiện nút đúng lúc: chủ đồ kiểm tra đồ / người thuê phản hồi bồi thường
        public DateTime? OwnerInspectionDeadline { get; set; }

        public DateTime? RenterResponseDeadline { get; set; }

        public string? CancelReason { get; set; }

        // Giao nhận
        public string DeliveryMethod { get; set; } = "Meetup";

        public string? ShipToName { get; set; }

        public string? ShipToPhone { get; set; }

        public string? ShipToAddress { get; set; }

        public string? ShipToAreaText { get; set; }

        public string? ShippingOrderCode { get; set; }

        public decimal? ShippingFee { get; set; }

        public DateTime? ExpectedDeliveryAt { get; set; }

        // Vận chuyển chiều trả & xác nhận nhận lại đồ
        public string ReturnDeliveryMethod { get; set; } = "Meetup";

        public string? ReturnShippingOrderCode { get; set; }

        public decimal? ReturnShippingFee { get; set; }

        public DateTime? ReturnShippingCreatedAt { get; set; }

        public DateTime? ReturnPickedAt { get; set; }

        public DateTime? ReturnDeliveredAt { get; set; }

        public DateTime? OwnerConfirmedReturnAt { get; set; }

        // Quá hạn, phí trả trễ, hoàn tiền trả sớm, vượt cọc
        public int LateDays { get; set; }

        public decimal LateFee { get; set; }

        public decimal EarlyReturnRefund { get; set; }

        public decimal ExceedDepositPenalty { get; set; }

        // Gia hạn thuê đang chờ chủ đồ duyệt
        public DateTime? PendingExtensionEndDate { get; set; }

        public decimal PendingExtensionAmount { get; set; }

        // Cho phép người thuê hủy do chủ đồ chậm giao quá 24h sau ngày bắt đầu thuê
        public bool CanCancelOwnerDelayed { get; set; }

        public int ShiftedDays { get; set; }

        public decimal LateDeliveryRefund { get; set; }

        // Ưu đãi thuê dài ngày đã trừ vào TotalPrice
        public int DiscountPercent { get; set; }

        public decimal DiscountAmount { get; set; }
    }
}