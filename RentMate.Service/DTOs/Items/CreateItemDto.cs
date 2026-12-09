namespace RentMate.Service.DTOs.Items
{
    public class CreateItemDto
    {
        public string ItemName { get; set; } = string.Empty;

        // Hãng / thương hiệu (không bắt buộc, tối đa 60 ký tự)
        public string? Brand { get; set; }

        public string? Description { get; set; }

        // Khuyết điểm / hiện trạng bên trong có sẵn (tối đa 1000 ký tự, để trống = hoạt động hoàn hảo 100%)
        public string? KnownDefects { get; set; }

        // Bắt buộc người thuê đã xác thực CCCD mới được đặt thuê (dùng cho đồ giá trị cao)
        public bool RequireVerifiedRenter { get; set; }

        public decimal PricePerDay { get; set; }

        public decimal DepositAmount { get; set; }

        public int CategoryId { get; set; }

        public int Condition { get; set; }

        // Một trong VietnamProvinces.All
        public string Province { get; set; } = string.Empty;

        // Phường/xã hoặc khu vực, không bắt buộc
        public string? Area { get; set; }

        // Ưu đãi thuê dài ngày: 0 = không giảm
        public int DiscountPercent { get; set; }

        public int DiscountMinDays { get; set; }
    }
}