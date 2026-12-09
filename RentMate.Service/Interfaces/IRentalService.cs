using RentMate.Core.Enums;
using RentMate.Core.ViewModels;
using RentMate.Service.DTOs.Rentals;
using RentMate.Service.DTOs.Shipping;

namespace RentMate.Service.Interfaces
{
    public interface IRentalService
    {
        // API
        Task<RentalDto> CreateAsync(
            CreateRentalDto dto,
            string renterId);

        Task<List<RentalDto>> GetMyRentalsAsync(
            string userId);

        Task<RentalDto?> GetByIdAsync(
            int rentalId,
            string userId);

        Task<bool> ApproveAsync(
            int rentalId,
            string ownerId);

        Task<bool> RejectAsync(
            int rentalId,
            string ownerId);

        // Người thuê xác nhận đã nhận đồ (đồng ý biên bản lúc giao)
        Task<bool> PickupAsync(
            int rentalId,
            string renterId);

        Task<bool> ReturnAsync(
            int rentalId,
            string renterId);

        // Chủ đồ hoàn tất (kèm số tiền trừ cọc nếu có); người thuê tự hoàn tất khi chủ đồ quá hạn kiểm tra
        Task<bool> CompleteAsync(
            int rentalId,
            string userId,
            decimal damageAmount,
            string? damageNote);

        Task<bool> AcceptDamageAsync(int rentalId, string renterId);

        Task<bool> DisputeAsync(int rentalId, string renterId, string reason);

        // Người thuê từ chối nhận hàng (giao sai / hư hỏng sẵn) khi đang WaitingForPickup → chuyển Disputed
        Task<bool> RejectDeliveryAsync(int rentalId, string renterId, string reason, List<string> evidenceUrls);

        // Người thuê báo lỗi ẩn trong khung giờ vàng (InspectionWindowHours giờ đầu) khi đang Rented → chuyển Disputed
        Task<bool> ReportHiddenDefectAsync(int rentalId, string renterId, string reason, List<string> evidenceUrls);

        // Trang quản trị: phân xử khiếu nại & ví tạm giữ (Admin + Manager)
        Task ResolveDisputeAsync(int rentalId, decimal damageAmount, string? note, string adminId, string ipAddress);

        // Admin xác nhận lỗi chủ đồ (giao sai / hỏng sẵn / lỗi ẩn): hủy đơn, hoàn 100% tiền thuê + cọc (+ phí ship nếu có) cho người thuê
        Task ResolveDisputeRefundRenterAsync(int rentalId, string? note, string adminId, string ipAddress);

        Task<EscrowListViewModel> SearchEscrowAsync(string? filter, string? searchTerm, int page = 1);

        Task ApprovePenaltyAsync(int rentalId, string? note, string actorUserId, string ipAddress);

        Task RequestRenegotiatePenaltyAsync(int rentalId, string reason, string actorUserId, string ipAddress);

        // Trang quản trị
        Task<RentalListViewModel> SearchAsync(string? searchTerm, RentalStatus? status, int page = 1);

        Task<RentalDetailsViewModel?> GetDetailsAsync(int id);
        Task<bool> PayAsync(int rentalId, string renterId);
        Task<bool> CancelAsync(int rentalId, string userId, string? reason = null);

        // Giao hàng GHN 2 chiều: chủ đồ tạo vận đơn đi; người thuê chuyển/tạo vận đơn trả về; hai bên xem dòng thời gian
        Task<bool> CreateShipmentAsync(int rentalId, string ownerId, int weightGram);

        Task<bool> SwitchReturnToGhnAsync(int rentalId, string renterId);

        Task<bool> CreateReturnShipmentAsync(int rentalId, string renterId, CreateReturnShipmentDto dto);

        // Chống bấm "Đã trả đồ" khống: chủ đồ xác nhận đã nhận lại đồ hoặc báo chưa nhận được đồ
        Task<bool> ConfirmReturnReceivedAsync(int rentalId, string ownerId);

        Task<bool> ReportReturnNotReceivedAsync(int rentalId, string ownerId, string? reason);

        // Gia hạn thuê (tạm trừ ví người thuê vào Escrow chờ chủ đồ duyệt / từ chối)
        Task<bool> RequestExtensionAsync(int rentalId, string renterId, DateTime newEndDate);

        Task<bool> ApproveExtensionAsync(int rentalId, string ownerId);

        Task<bool> RejectExtensionAsync(int rentalId, string userId);

        // Người thuê hủy đơn khi chủ đồ chậm giao quá 24h sau StartDate (tăng OwnerFaultCancelCount)
        Task<bool> CancelOwnerDelayedAsync(int rentalId, string renterId);

        // Đồng bộ định kỳ: tự chuyển Rented quá hạn sang Overdue và tự đóng đơn Pending quá 24h / qua ngày bắt đầu
        Task SyncRentalStatesAsync();

        // Hỗ trợ môi trường thử GHN dev: Admin ghi nhận mốc GHN đã lấy hàng trả (picked) / đã giao trả (delivered)
        Task SimulateGhnReturnMilestoneAsync(int rentalId, string milestone, string adminId, string ipAddress);

        // Công cụ Dev (chỉ gọi khi IWebHostEnvironment.IsDevelopment() == true):
        // Tua thời gian hỗ trợ kiểm thử nhanh và dọn sạch toàn bộ đơn thuê + ảnh biên bản test
        Task<string> DevTimeTravelAsync(int rentalId, string actionType, string adminId, string ipAddress);

        Task<(int DeletedRentals, List<string> ImageUrlsToDelete)> DevCleanupAllRentalsAsync(string adminId, string ipAddress);

        // Chat trong đơn thuê giữa Chủ đồ & Người thuê (tự che SĐT trước khi thanh toán vào Ví tạm giữ)
        Task<List<ChatMessageDto>> GetMessagesAsync(int rentalId, string userId);

        Task<ChatMessageDto> SendMessageAsync(int rentalId, string userId, string content);

        Task<ShippingTrackingDto?> GetShippingAsync(int rentalId, string userId);

        // Đồ bị xóa/ẩn/tạm ngưng: từ chối hoặc hủy các đơn chưa giao, hoàn tiền đơn đã thanh toán, báo người thuê.
        // Chưa SaveChanges: hàm gọi tự lưu cùng lúc với việc đổi trạng thái đồ.
        Task<int> CloseOpenRentalsAsync(int itemId, string itemName, string reason);
    }
}
