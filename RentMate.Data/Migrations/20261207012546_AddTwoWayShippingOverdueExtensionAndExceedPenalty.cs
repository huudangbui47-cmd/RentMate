using System;
using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace RentMate.Data.Migrations
{
    /// <inheritdoc />
    public partial class AddTwoWayShippingOverdueExtensionAndExceedPenalty : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.AddColumn<decimal>(
                name: "EarlyReturnRefund",
                table: "Rentals",
                type: "decimal(18,2)",
                precision: 18,
                scale: 2,
                nullable: false,
                defaultValue: 0m);

            migrationBuilder.AddColumn<decimal>(
                name: "ExceedDepositPenalty",
                table: "Rentals",
                type: "decimal(18,2)",
                precision: 18,
                scale: 2,
                nullable: false,
                defaultValue: 0m);

            migrationBuilder.AddColumn<int>(
                name: "LateDays",
                table: "Rentals",
                type: "int",
                nullable: false,
                defaultValue: 0);

            migrationBuilder.AddColumn<decimal>(
                name: "LateFee",
                table: "Rentals",
                type: "decimal(18,2)",
                precision: 18,
                scale: 2,
                nullable: false,
                defaultValue: 0m);

            migrationBuilder.AddColumn<DateTime>(
                name: "OwnerConfirmedReturnAt",
                table: "Rentals",
                type: "datetime2",
                nullable: true);

            migrationBuilder.AddColumn<decimal>(
                name: "PendingExtensionAmount",
                table: "Rentals",
                type: "decimal(18,2)",
                precision: 18,
                scale: 2,
                nullable: false,
                defaultValue: 0m);

            migrationBuilder.AddColumn<DateTime>(
                name: "PendingExtensionEndDate",
                table: "Rentals",
                type: "datetime2",
                nullable: true);

            migrationBuilder.AddColumn<DateTime>(
                name: "PendingExtensionRequestedAt",
                table: "Rentals",
                type: "datetime2",
                nullable: true);

            migrationBuilder.AddColumn<DateTime>(
                name: "ReturnDeliveredAt",
                table: "Rentals",
                type: "datetime2",
                nullable: true);

            migrationBuilder.AddColumn<int>(
                name: "ReturnDeliveryMethod",
                table: "Rentals",
                type: "int",
                nullable: false,
                defaultValue: 0);

            migrationBuilder.AddColumn<DateTime>(
                name: "ReturnPickedAt",
                table: "Rentals",
                type: "datetime2",
                nullable: true);

            migrationBuilder.AddColumn<DateTime>(
                name: "ReturnShippingCreatedAt",
                table: "Rentals",
                type: "datetime2",
                nullable: true);

            migrationBuilder.AddColumn<decimal>(
                name: "ReturnShippingFee",
                table: "Rentals",
                type: "decimal(18,2)",
                precision: 18,
                scale: 2,
                nullable: true);

            migrationBuilder.AddColumn<string>(
                name: "ReturnShippingOrderCode",
                table: "Rentals",
                type: "nvarchar(50)",
                maxLength: 50,
                nullable: true);
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropColumn(
                name: "EarlyReturnRefund",
                table: "Rentals");

            migrationBuilder.DropColumn(
                name: "ExceedDepositPenalty",
                table: "Rentals");

            migrationBuilder.DropColumn(
                name: "LateDays",
                table: "Rentals");

            migrationBuilder.DropColumn(
                name: "LateFee",
                table: "Rentals");

            migrationBuilder.DropColumn(
                name: "OwnerConfirmedReturnAt",
                table: "Rentals");

            migrationBuilder.DropColumn(
                name: "PendingExtensionAmount",
                table: "Rentals");

            migrationBuilder.DropColumn(
                name: "PendingExtensionEndDate",
                table: "Rentals");

            migrationBuilder.DropColumn(
                name: "PendingExtensionRequestedAt",
                table: "Rentals");

            migrationBuilder.DropColumn(
                name: "ReturnDeliveredAt",
                table: "Rentals");

            migrationBuilder.DropColumn(
                name: "ReturnDeliveryMethod",
                table: "Rentals");

            migrationBuilder.DropColumn(
                name: "ReturnPickedAt",
                table: "Rentals");

            migrationBuilder.DropColumn(
                name: "ReturnShippingCreatedAt",
                table: "Rentals");

            migrationBuilder.DropColumn(
                name: "ReturnShippingFee",
                table: "Rentals");

            migrationBuilder.DropColumn(
                name: "ReturnShippingOrderCode",
                table: "Rentals");
        }
    }
}
