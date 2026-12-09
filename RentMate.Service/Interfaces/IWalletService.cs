using RentMate.Core.Enums;
using RentMate.Core.ViewModels;
using RentMate.Service.DTOs.Wallet;

namespace RentMate.Service.Interfaces
{
    public interface IWalletService
    {
        // ===== Người dùng =====
        Task<WalletSummaryDto> GetSummaryAsync(string userId);

        Task<List<WalletTransactionDto>> GetHistoryAsync(string userId);

        // Số dư dùng được (đã trừ tiền đang chờ rút) – RentalService dùng khi thanh toán đơn
        Task<decimal> GetAvailableBalanceAsync(string userId);

        // note = "VNPay": nạp online, không tính vào giới hạn yêu cầu chờ duyệt; rentalId: nạp để trả đơn đó
        Task<DepositRequestDto> CreateDepositAsync(string userId, decimal amount, int? rentalId = null, string? note = null);

        // Yêu cầu nạp đang chờ của chính người dùng (null nếu không có / đã xử lý)
        Task<DepositRequestDto?> GetPendingDepositAsync(string userId, int transactionId);

        Task UpdateBankInfoAsync(string userId, UpdateBankInfoDto dto);

        Task<WalletTransactionDto> CreateWithdrawAsync(string userId, decimal amount);

        // Thanh toán toàn bộ khoản nợ bồi thường vượt tiền cọc từ số dư khả dụng trong ví
        Task<WalletSummaryDto> PayPenaltyAsync(string userId, string ipAddress);

        // ===== Xác nhận nạp: dùng chung cho admin duyệt tay và webhook (sau này) =====
        Task ConfirmDepositAsync(string code, decimal receivedAmount, string? processedByUserId);

        // ===== Admin (trang quản trị) =====
        Task<WalletRequestListViewModel> SearchRequestsAsync(WalletTransactionType? type, WalletTransactionStatus? status, string? searchTerm, int page = 1);

        Task ApproveDepositAsync(int transactionId, string adminId, string ipAddress);

        Task CompleteWithdrawAsync(int transactionId, string adminId, string ipAddress);

        Task RejectRequestAsync(int transactionId, string adminId, string? reason, string ipAddress);
    }
}
