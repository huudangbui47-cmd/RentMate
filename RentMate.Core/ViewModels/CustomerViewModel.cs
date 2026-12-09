using System.ComponentModel.DataAnnotations;
using RentMate.Core.Enums;

namespace RentMate.Core.ViewModels
{
    public class CustomerViewModel
    {
        public string Id { get; set; } = string.Empty;

        // Mã phiên bản lúc mở form, dùng để phát hiện người khác đã sửa trước
        public string? ConcurrencyStamp { get; set; }

        [Required(ErrorMessage = "Họ tên không được để trống.")]
        [StringLength(100, ErrorMessage = "Họ tên tối đa 100 ký tự.")]
        public string FullName { get; set; } = string.Empty;

        [Required(ErrorMessage = "Email không được để trống.")]
        [EmailAddress(ErrorMessage = "Email không hợp lệ.")]
        [StringLength(100, ErrorMessage = "Email tối đa 100 ký tự.")]
        public string Email { get; set; } = string.Empty;

        [Required(ErrorMessage = "Số điện thoại không được để trống.")]
        [RegularExpression(@"^0[0-9]{9}$", ErrorMessage = "Số điện thoại phải gồm 10 chữ số và bắt đầu bằng 0.")]
        public string PhoneNumber { get; set; } = string.Empty;

        [StringLength(200, ErrorMessage = "Địa chỉ tối đa 200 ký tự.")]
        public string? Address { get; set; }

        public bool IsActive { get; set; } = true;

        public DateTime CreatedAt { get; set; }

        public int ItemCount { get; set; }

        public int RentalCount { get; set; }

        // Xác thực danh tính CCCD (eKYC) & công nợ bồi thường
        public string? CitizenIdNumber { get; set; }
        public string? CitizenIdFrontUrl { get; set; }
        public string? CitizenIdBackUrl { get; set; }
        public IdentityStatus IdentityStatus { get; set; } = IdentityStatus.None;
        public string? IdentityRejectionReason { get; set; }
        public DateTime? IdentityVerifiedAt { get; set; }
        public decimal UnpaidPenaltyAmount { get; set; }
        public int OwnerFaultCancelCount { get; set; }

        public string IdentityStatusText => IdentityStatus switch
        {
            IdentityStatus.Pending => "Chờ duyệt CCCD",
            IdentityStatus.Verified => "Đã xác thực",
            IdentityStatus.Rejected => "Từ chối CCCD",
            _ => "Chưa xác thực"
        };
    }
}
