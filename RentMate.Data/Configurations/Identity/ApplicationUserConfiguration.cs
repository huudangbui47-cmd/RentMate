using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;
using RentMate.Core.Models;

namespace RentMate.Data.Configurations.Identity
{
    public class ApplicationUserConfiguration : IEntityTypeConfiguration<ApplicationUser>
    {
        public void Configure(EntityTypeBuilder<ApplicationUser> builder)
        {
            // Mỗi số điện thoại chỉ thuộc 1 tài khoản, để tài khoản bị khóa
            // không đăng ký lại được bằng SĐT cũ
            builder.Property(u => u.PhoneNumber).HasMaxLength(20);

            builder.HasIndex(u => u.PhoneNumber)
                .IsUnique()
                .HasFilter("[PhoneNumber] IS NOT NULL");

            // Mỗi số CCCD chỉ gắn 1 tài khoản (chặn tài khoản bị khóa lập nick mới bằng CCCD cũ)
            builder.Property(u => u.CitizenIdNumber).HasMaxLength(20);
            builder.Property(u => u.CitizenIdFrontUrl).HasMaxLength(500);
            builder.Property(u => u.CitizenIdBackUrl).HasMaxLength(500);
            builder.Property(u => u.IdentityRejectionReason).HasMaxLength(500);
            builder.Property(u => u.UnpaidPenaltyAmount).HasPrecision(18, 2);

            builder.HasIndex(u => u.CitizenIdNumber)
                .IsUnique()
                .HasFilter("[CitizenIdNumber] IS NOT NULL");
        }
    }
}
