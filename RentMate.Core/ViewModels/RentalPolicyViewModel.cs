using System.ComponentModel.DataAnnotations;

namespace RentMate.Core.ViewModels
{
    // Trang quản trị "Quy định cho thuê": chỉnh sửa 3 nội dung quy định hiển thị động trên app
    public class RentalPolicyViewModel
    {
        [Required(ErrorMessage = "Vui lòng nhập Quy định dành cho Chủ đồ.")]
        [StringLength(8000, ErrorMessage = "Nội dung tối đa 8000 ký tự.")]
        public string OwnerPolicy { get; set; } = string.Empty;

        [Required(ErrorMessage = "Vui lòng nhập Quy định dành cho Người thuê.")]
        [StringLength(8000, ErrorMessage = "Nội dung tối đa 8000 ký tự.")]
        public string RenterPolicy { get; set; } = string.Empty;

        [Required(ErrorMessage = "Vui lòng nhập Khung xử lý bồi thường & Miễn trừ hao mòn tự nhiên.")]
        [StringLength(8000, ErrorMessage = "Nội dung tối đa 8000 ký tự.")]
        public string CompensationPolicy { get; set; } = string.Empty;

        // Tham số vận hành liên quan để hiển thị tóm tắt trên trang Quy định
        public int InspectionWindowHours { get; set; } = 4;
        public int LateFeePercent { get; set; } = 150;
        public int EarlyReturnRefundPercent { get; set; } = 50;
        public int PendingTimeoutHours { get; set; } = 24;

        public DateTime? LastUpdatedAt { get; set; }
    }
}
