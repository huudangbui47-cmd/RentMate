using System.ComponentModel.DataAnnotations;

namespace RentMate.Service.DTOs.Rentals
{
    public class ChatMessageDto
    {
        public int ChatMessageId { get; set; }
        public int RentalId { get; set; }
        public string SenderId { get; set; } = string.Empty;
        public string SenderName { get; set; } = string.Empty;
        public bool IsMine { get; set; }
        public string Content { get; set; } = string.Empty;
        public DateTime CreatedAt { get; set; }
    }

    public class SendChatMessageDto
    {
        [Required(ErrorMessage = "Vui lòng nhập nội dung tin nhắn.")]
        [MaxLength(1000, ErrorMessage = "Tin nhắn tối đa 1000 ký tự.")]
        public string Content { get; set; } = string.Empty;
    }
}
