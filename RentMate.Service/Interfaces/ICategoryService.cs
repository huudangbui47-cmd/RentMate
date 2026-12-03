using RentMate.Core.ViewModels;
using RentMate.Service.DTOs.Categories;

namespace RentMate.Service.Interfaces
{
    public interface ICategoryService
    {
        // API
        Task<List<CategoryDto>> GetAllAsync();
        Task<CategoryDto?> GetByIdAsync(int id);

        // Trang quản trị
        Task<List<CategoryViewModel>> GetAllForManagementAsync();
        Task<List<CategoryOptionViewModel>> GetParentOptionsAsync();
        Task CreateAsync(CategoryViewModel model, string? imageUrl, string actorUserId, string ipAddress);
        Task<string?> UpdateAsync(CategoryViewModel model, string? newImageUrl, string actorUserId, string ipAddress);
        Task SetActiveAsync(int id, bool isActive, string actorUserId, string ipAddress);
        Task<string?> DeleteAsync(int id, string actorUserId, string ipAddress);
    }
}
