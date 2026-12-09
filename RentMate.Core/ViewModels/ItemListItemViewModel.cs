using RentMate.Core.Enums;

namespace RentMate.Core.ViewModels
{
    public class ItemListItemViewModel
    {
        public int Id { get; set; }
        public string ItemName { get; set; } = string.Empty;
        public string? Description { get; set; }
        public string? KnownDefects { get; set; }
        public bool RequireVerifiedRenter { get; set; }
        public string? ImageUrl { get; set; }
        public List<string> ImageUrls { get; set; } = new();
        public string CategoryName { get; set; } = string.Empty;
        public string OwnerName { get; set; } = string.Empty;
        public string? OwnerEmail { get; set; }
        public decimal PricePerDay { get; set; }
        public decimal DepositAmount { get; set; }
        public ItemCondition Condition { get; set; }
        public ItemStatus Status { get; set; }
        public string? RejectionReason { get; set; }
        public string? Province { get; set; }
        public string? Area { get; set; }
        public int RentalCount { get; set; }
        public DateTime CreatedAt { get; set; }

        public string StatusText => Status switch
        {
            ItemStatus.Available => "Sẵn sàng",
            ItemStatus.Rented => "Đang cho thuê",
            ItemStatus.Unavailable => "Tạm ngưng",
            ItemStatus.Hidden => "Đã ẩn",
            ItemStatus.PendingApproval => "Chờ duyệt",
            ItemStatus.Rejected => "Bị từ chối",
            _ => "Không xác định"
        };

        public string ConditionText => Condition switch
        {
            ItemCondition.New => "Mới",
            ItemCondition.LikeNew => "Như mới",
            ItemCondition.Good => "Tốt",
            ItemCondition.Fair => "Khá",
            ItemCondition.Damaged => "Hư hỏng",
            _ => "Không xác định"
        };
    }
}
