namespace RentMate.Service.DTOs.Items
{
    public class CreateItemDto
    {
        public string ItemName { get; set; } = string.Empty;

        // Hãng / thương hiệu (không bắt buộc, tối đa 60 ký tự)
        public string? Brand { get; set; }

        public string? Description { get; set; }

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