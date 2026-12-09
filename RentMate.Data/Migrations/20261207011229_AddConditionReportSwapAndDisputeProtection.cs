using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace RentMate.Data.Migrations
{
    /// <inheritdoc />
    public partial class AddConditionReportSwapAndDisputeProtection : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<string>(
                name: "DisputeEvidenceUrls",
                table: "Rentals",
                type: "nvarchar(2000)",
                maxLength: 2000,
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "DisputeType",
                table: "Rentals",
                type: "nvarchar(50)",
                maxLength: 50,
                nullable: true);

            migrationBuilder.AddColumn<DateTime>(
                name: "HiddenDefectReportedAt",
                table: "Rentals",
                type: "datetime2",
                nullable: true);

            migrationBuilder.AddColumn<bool>(
                name: "SuspectedSwap",
                table: "ConditionReports",
                type: "bit",
                nullable: false,
                defaultValue: false);
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropColumn(
                name: "DisputeEvidenceUrls",
                table: "Rentals");

            migrationBuilder.DropColumn(
                name: "DisputeType",
                table: "Rentals");

            migrationBuilder.DropColumn(
                name: "HiddenDefectReportedAt",
                table: "Rentals");

            migrationBuilder.DropColumn(
                name: "SuspectedSwap",
                table: "ConditionReports");
        }
    }
}
