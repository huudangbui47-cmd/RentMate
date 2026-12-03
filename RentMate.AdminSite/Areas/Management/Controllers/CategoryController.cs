using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using RentMate.AdminSite.Infrastructure.Storage;
using RentMate.Core.ViewModels;
using RentMate.Service.Interfaces;

namespace RentMate.AdminSite.Areas.Management.Controllers
{
    [Area("Management")]
    [Authorize(Roles = "Admin,Manager")]
    public class CategoryController : ManagementControllerBase
    {
        private const long MaxImageSize = 5 * 1024 * 1024;
        private const string ImageFolder = "categories";

        private readonly ICategoryService _categoryService;
        private readonly IFileStorageService _fileStorageService;

        public CategoryController(ICategoryService categoryService, IFileStorageService fileStorageService)
        {
            _categoryService = categoryService;
            _fileStorageService = fileStorageService;
        }

        public async Task<IActionResult> Index()
        {
            var categories = await _categoryService.GetAllForManagementAsync();

            // Danh sách danh mục cha cho ô "Thuộc danh mục" trong modal sửa
            ViewData["ParentOptions"] = await _categoryService.GetParentOptionsAsync();

            return View(categories);
        }

        // parentId có giá trị khi bấm "Thêm danh mục con" ở một danh mục cha
        [HttpGet]
        public async Task<IActionResult> Create(int? parentId)
        {
            ViewData["ParentOptions"] = await _categoryService.GetParentOptionsAsync();

            return View(new CategoryViewModel { ParentCategoryId = parentId });
        }

        [HttpPost]
        [ValidateAntiForgeryToken]
        public async Task<IActionResult> Create(CategoryViewModel model, IFormFile? image)
        {
            ViewData["ParentOptions"] = await _categoryService.GetParentOptionsAsync();

            string? imageError = image == null || image.Length == 0 ? null : _fileStorageService.ValidateImage(image, MaxImageSize);

            if (imageError != null)
                ModelState.AddModelError(string.Empty, imageError);

            if (!ModelState.IsValid)
                return View(model);

            // Lưu ảnh vào chỗ dùng chung để Api phục vụ được cho app; lỗi nghiệp vụ thì xóa lại
            string? imageUrl;

            try
            {
                imageUrl = image == null || image.Length == 0 ? null : await _fileStorageService.SaveSharedAsync(image, ImageFolder);
            }
            catch (InvalidOperationException ex)
            {
                ModelState.AddModelError(string.Empty, ex.Message);
                return View(model);
            }

            try
            {
                await _categoryService.CreateAsync(model, imageUrl, GetCurrentUserId(), GetIpAddress());

                TempData["Success"] = "Thêm danh mục thành công.";

                return RedirectToAction(nameof(Index));
            }
            catch (InvalidOperationException ex)
            {
                _fileStorageService.Delete(imageUrl);
                ModelState.AddModelError(string.Empty, ex.Message);

                return View(model);
            }
        }

        // Sửa bằng modal trên trang danh sách: trả JSON để modal giữ nguyên dữ liệu khi có lỗi.
        // Trạng thái hoạt động đổi bằng nút ổ khóa, không sửa ở đây.
        [HttpPost]
        [ValidateAntiForgeryToken]
        public async Task<IActionResult> Edit(CategoryViewModel model, IFormFile? image)
        {
            if (!ModelState.IsValid)
                return BadRequest(new { message = GetFirstModelError() });

            bool hasImage = image != null && image.Length > 0;

            if (hasImage && _fileStorageService.ValidateImage(image, MaxImageSize) is string imageError)
                return BadRequest(new { message = imageError });

            string? newImageUrl;

            try
            {
                newImageUrl = hasImage ? await _fileStorageService.SaveSharedAsync(image!, ImageFolder) : null;
            }
            catch (InvalidOperationException ex)
            {
                return BadRequest(new { message = ex.Message });
            }

            try
            {
                string? oldImageUrl = await _categoryService.UpdateAsync(model, newImageUrl, GetCurrentUserId(), GetIpAddress());

                // Ảnh cũ không còn dùng: xóa sau khi đã lưu database
                _fileStorageService.Delete(oldImageUrl);

                TempData["Success"] = "Cập nhật danh mục thành công.";

                return Ok();
            }
            catch (InvalidOperationException ex)
            {
                _fileStorageService.Delete(newImageUrl);

                return BadRequest(new { message = ex.Message });
            }
        }

        [HttpPost]
        [ValidateAntiForgeryToken]
        public async Task<IActionResult> ToggleActive(int id, bool isActive)
        {
            try
            {
                await _categoryService.SetActiveAsync(id, isActive, GetCurrentUserId(), GetIpAddress());

                TempData["Success"] = isActive ? "Mở lại hoạt động danh mục thành công." : "Ngừng hoạt động danh mục thành công.";
            }
            catch (InvalidOperationException ex)
            {
                TempData["Error"] = ex.Message;
            }

            return RedirectToAction(nameof(Index));
        }

        [HttpPost]
        [ValidateAntiForgeryToken]
        public async Task<IActionResult> Delete(int id)
        {
            try
            {
                string? imageUrl = await _categoryService.DeleteAsync(id, GetCurrentUserId(), GetIpAddress());

                _fileStorageService.Delete(imageUrl);

                TempData["Success"] = "Xóa danh mục thành công.";
            }
            catch (InvalidOperationException ex)
            {
                TempData["Error"] = ex.Message;
            }

            return RedirectToAction(nameof(Index));
        }

        private string GetFirstModelError()
        {
            return ModelState.Values.SelectMany(v => v.Errors).Select(e => e.ErrorMessage).FirstOrDefault(message => !string.IsNullOrWhiteSpace(message)) ?? "Dữ liệu không hợp lệ.";
        }
    }
}
