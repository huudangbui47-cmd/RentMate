using RentMate.Core.ViewModels;
using RentMate.Service.DTOs.Settings;

namespace RentMate.Service.Interfaces
{
    public interface ISystemSettingService
    {
        // Nghiệp vụ và API
        Task<RentMateSettings> GetAsync();
        Task<PublicSettingsDto> GetPublicAsync();

        // Trang quản trị
        Task<List<SystemSettingViewModel>> GetAllForManagementAsync();
        Task UpdateAsync(Dictionary<string, string?> values, string actorUserId, string ipAddress);

        // Trang quản trị: Quy định cho thuê (Admin & Manager)
        Task<RentalPolicyViewModel> GetPoliciesForManagementAsync();
        Task UpdatePoliciesAsync(RentalPolicyViewModel model, string actorUserId, string ipAddress);
    }
}
