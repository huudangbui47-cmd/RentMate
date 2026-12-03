namespace RentMate.Service.DTOs.Categories
{
    public class CategoryDto
    {
        public int CategoryId { get; set; }
        public string CategoryName { get; set; } = string.Empty;
        public string? Description { get; set; }
        public bool IsActive { get; set; }

        // Ảnh đại diện quản trị tải lên; null thì app dùng ảnh món đồ đầu tiên của danh mục
        public string? ImageUrl { get; set; }

        // null là danh mục cha; app dựng cây danh mục từ trường này
        public int? ParentCategoryId { get; set; }
    }
}