using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;
using RentMate.Core.Models;

namespace RentMate.Data.Configurations.Rentals
{
    public class ChatMessageConfiguration : IEntityTypeConfiguration<ChatMessage>
    {
        public void Configure(EntityTypeBuilder<ChatMessage> builder)
        {
            builder.Property(m => m.Id).HasColumnName("ChatMessageId");

            builder.Property(m => m.Content)
                .IsRequired()
                .HasMaxLength(1000);

            builder.HasIndex(m => new { m.RentalId, m.CreatedAt });

            // Rental 1 - N ChatMessage
            builder.HasOne(m => m.Rental)
                .WithMany(r => r.ChatMessages)
                .HasForeignKey(m => m.RentalId)
                .OnDelete(DeleteBehavior.Cascade);

            // Sender (User) 1 - N ChatMessage
            builder.HasOne(m => m.Sender)
                .WithMany()
                .HasForeignKey(m => m.SenderId)
                .OnDelete(DeleteBehavior.Restrict);
        }
    }
}
