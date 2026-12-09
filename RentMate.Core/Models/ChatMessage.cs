namespace RentMate.Core.Models
{
    // Tin nhắn trao đổi giữa Chủ đồ và Người thuê trong một đơn thuê cụ thể
    public class ChatMessage : BaseEntity
    {
        public int RentalId { get; set; }

        public string SenderId { get; set; } = string.Empty;

        public string Content { get; set; } = string.Empty;

        public DateTime CreatedAt { get; set; } = DateTime.UtcNow;

        // Navigation
        public Rental Rental { get; set; } = null!;

        public ApplicationUser Sender { get; set; } = null!;
    }
}
