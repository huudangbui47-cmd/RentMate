namespace RentMate.Core.ViewModels
{
    public class AdminPendingCountsViewModel
    {
        public int Rentals { get; set; }
        public int PendingRentals { get; set; }
        public int OverdueRentals { get; set; }
        public int Items { get; set; }
        public int Customers { get; set; }
        public int Escrow { get; set; }
        public int Wallet { get; set; }
        public int Total { get; set; }

        public DateTime? LatestRentalAt { get; set; }
        public DateTime? LatestItemAt { get; set; }
        public DateTime? LatestCustomerAt { get; set; }
        public DateTime? LatestEscrowAt { get; set; }
        public DateTime? LatestWalletAt { get; set; }
    }
}
