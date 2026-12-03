using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace RentMate.Data.Migrations
{
    /// <inheritdoc />
    public partial class AddBannerPlacement : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropIndex(
                name: "IX_Banners_IsActive_SortOrder",
                table: "Banners");

            migrationBuilder.AddColumn<int>(
                name: "Placement",
                table: "Banners",
                type: "int",
                nullable: false,
                defaultValue: 0);

            migrationBuilder.CreateIndex(
                name: "IX_Banners_IsActive_Placement_SortOrder",
                table: "Banners",
                columns: new[] { "IsActive", "Placement", "SortOrder" });
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropIndex(
                name: "IX_Banners_IsActive_Placement_SortOrder",
                table: "Banners");

            migrationBuilder.DropColumn(
                name: "Placement",
                table: "Banners");

            migrationBuilder.CreateIndex(
                name: "IX_Banners_IsActive_SortOrder",
                table: "Banners",
                columns: new[] { "IsActive", "SortOrder" });
        }
    }
}
