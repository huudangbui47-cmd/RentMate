using Microsoft.AspNetCore.Identity;
using RentMate.Core.Enums;

namespace RentMate.Core.Models
{
    public class ApplicationUser : IdentityUser
    {
        public string FullName { get; set; } = string.Empty;

        public string? AvatarUrl { get; set; }

        public string? Address { get; set; }

        public bool IsActive { get; set; } = true;

        public DateTime CreatedAt { get; set; }
            = DateTime.UtcNow;

        // Thông tin ngân hàng để rút tiền (bắt buộc trước lần rút đầu tiên).
        // Họ tên chủ tài khoản lưu dạng không dấu, viết hoa: "NGUYEN VAN A".
        public string? BankAccountName { get; set; }

        public string? BankName { get; set; }

        public string? BankAccountNumber { get; set; }

        // Xác thực danh tính CCCD (eKYC)
        public string? CitizenIdNumber { get; set; }

        public string? CitizenIdFrontUrl { get; set; }

        public string? CitizenIdBackUrl { get; set; }

        public IdentityStatus IdentityStatus { get; set; } = IdentityStatus.None;

        public string? IdentityRejectionReason { get; set; }

        public DateTime? IdentityVerifiedAt { get; set; }

        // Khoản nợ bồi thường vượt tiền cọc chưa thanh toán
        public decimal UnpaidPenaltyAmount { get; set; }

        // Số lần chủ đồ giao trễ làm hủy đơn đã thanh toán
        public int OwnerFaultCancelCount { get; set; }

        public ICollection<Item> Items { get; set; }
            = new List<Item>();

        public ICollection<Rental> Rentals { get; set; }
            = new List<Rental>();

        public ICollection<Review> WrittenReviews { get; set; }
            = new List<Review>();

        public ICollection<Review> ReceivedReviews { get; set; }
            = new List<Review>();

        public ICollection<ConditionReport> ConditionReports { get; set; }
            = new List<ConditionReport>();

        public ICollection<Notification> Notifications { get; set; }
            = new List<Notification>();

        public ICollection<WalletTransaction> WalletTransactions { get; set; }
            = new List<WalletTransaction>();
    }
}
