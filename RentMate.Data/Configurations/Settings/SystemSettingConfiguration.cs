using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Metadata.Builders;
using RentMate.Core.Models;

namespace RentMate.Data.Configurations.Settings
{
    public class SystemSettingConfiguration : IEntityTypeConfiguration<SystemSetting>
    {
        public void Configure(EntityTypeBuilder<SystemSetting> builder)
        {
            builder.Property(s => s.Id).HasColumnName("SystemSettingId");

            builder.Property(s => s.Key).HasMaxLength(100).IsRequired();
            // Cho phép lưu các văn bản Quy định cho thuê dài (nvarchar(max))
            builder.Property(s => s.Value).IsRequired();
            builder.Property(s => s.UpdatedByUserId).HasMaxLength(450);

            builder.HasIndex(s => s.Key).IsUnique();
        }
    }
}
