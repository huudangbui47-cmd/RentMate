using RentMate.Core.ViewModels;

namespace RentMate.Service.Interfaces
{
    public interface IPlatformWalletService
    {
        Task<PlatformWalletViewModel> GetAsync(string? typeFilter, string? searchTerm, int page = 1);

        Task WithdrawAsync(
            decimal amount,
            string bankName,
            string bankAccountNumber,
            string bankAccountName,
            string? note,
            string actorUserId,
            string ipAddress);
    }
}
