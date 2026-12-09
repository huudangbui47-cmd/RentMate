using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using RentMate.Api.Infrastructure.Storage;
using RentMate.Api.Security;
using RentMate.Service.DTOs.Auth;
using RentMate.Service.DTOs.ConditionReports;
using RentMate.Service.Interfaces;
using System.Security.Claims;
using System.Text.RegularExpressions;

namespace RentMate.Api.Controllers
{
    // Tài khoản của người đang đăng nhập (trang "Tài khoản" trên app)
    [Route("api/[controller]")]
    [ApiController]
    [Authorize]
    public class AccountController : ControllerBase
    {
        private readonly IAuthService _authService;
        private readonly IJwtTokenService _jwtTokenService;
        private readonly IFileStorageService _fileStorageService;
        private readonly IConditionAiService _conditionAiService;

        public AccountController(
            IAuthService authService,
            IJwtTokenService jwtTokenService,
            IFileStorageService fileStorageService,
            IConditionAiService conditionAiService)
        {
            _authService = authService;
            _jwtTokenService = jwtTokenService;
            _fileStorageService = fileStorageService;
            _conditionAiService = conditionAiService;
        }

        // GET api/account/me
        [HttpGet("me")]
        public async Task<IActionResult> GetProfile()
        {
            var profile = await _authService.GetProfileAsync(GetUserId());

            return profile == null ? NotFound() : Ok(profile);
        }

        // PUT api/account/me
        [HttpPut("me")]
        public async Task<IActionResult> UpdateProfile(UpdateProfileDto dto)
        {
            try
            {
                await _authService.UpdateProfileAsync(GetUserId(), dto, GetIpAddress());

                return Ok(await _authService.GetProfileAsync(GetUserId()));
            }
            catch (ArgumentException ex)
            {
                return BadRequest(ex.Message);
            }
        }

        // POST api/account/avatar  (multipart, field "file")
        [HttpPost("avatar")]
        [RequestSizeLimit(5 * 1024 * 1024)]
        public async Task<IActionResult> UploadAvatar(IFormFile? file)
        {
            if (file == null || file.Length == 0)
                return BadRequest("Vui lòng chọn ảnh.");

            string? imageError = _fileStorageService.ValidateImage(file);

            if (imageError != null)
                return BadRequest(imageError);

            string newAvatarUrl;

            try
            {
                newAvatarUrl = await _fileStorageService.SaveAsync(file, "uploads/avatars");
            }
            catch (InvalidOperationException ex)
            {
                // Lỗi lưu ảnh (vd. Cloudinary) → báo lỗi cho app thay vì 500
                return BadRequest(ex.Message);
            }

            try
            {
                string? oldAvatarUrl = await _authService.UpdateAvatarAsync(GetUserId(), newAvatarUrl, GetIpAddress());

                _fileStorageService.Delete(oldAvatarUrl);

                return Ok(await _authService.GetProfileAsync(GetUserId()));
            }
            catch (ArgumentException ex)
            {
                _fileStorageService.Delete(newAvatarUrl);
                return BadRequest(ex.Message);
            }
            catch
            {
                _fileStorageService.Delete(newAvatarUrl);
                throw;
            }
        }

        // POST api/account/identity (multipart: citizenIdNumber, frontFile, backFile)
        [HttpPost("identity")]
        [RequestSizeLimit(10 * 1024 * 1024)]
        public async Task<IActionResult> SubmitIdentity(
            [FromForm] string? citizenIdNumber,
            IFormFile? frontFile,
            IFormFile? backFile)
        {
            if (frontFile == null || frontFile.Length == 0 || backFile == null || backFile.Length == 0)
                return BadRequest("Vui lòng chọn đủ ảnh mặt trước và mặt sau CCCD.");

            string? frontErr = _fileStorageService.ValidateImage(frontFile);
            if (frontErr != null)
                return BadRequest("Ảnh mặt trước CCCD: " + frontErr);

            string? backErr = _fileStorageService.ValidateImage(backFile);
            if (backErr != null)
                return BadRequest("Ảnh mặt sau CCCD: " + backErr);

            string cccd = (citizenIdNumber ?? string.Empty).Trim();
            if (!Regex.IsMatch(cccd, @"^\d{12}$"))
                return BadRequest("Số CCCD phải gồm đúng 12 chữ số.");

            // Dùng Gemini Vision kiểm tra sơ bộ ảnh CCCD + đối chiếu 12 chữ số trước khi tải lên Cloudinary và gửi Admin duyệt
            if (_conditionAiService.IsEnabled)
            {
                var frontImg = await ReadFormFileAsync(frontFile);
                var backImg = await ReadFormFileAsync(backFile);
                var ai = await _conditionAiService.VerifyCitizenIdAsync(frontImg, backImg, cccd);

                if (ai != null)
                {
                    if (!ai.IsValidFrontCard || !ai.IsReadable)
                    {
                        string reason = string.IsNullOrWhiteSpace(ai.Summary) ? "" : $" ({ai.Summary.Trim()})";
                        return BadRequest($"Ảnh mặt trước không phải thẻ CCCD/Căn cước Việt Nam hợp lệ hoặc quá mờ không đọc được chữ{reason}. Vui lòng chụp lại rõ nét 4 góc thẻ CCCD.");
                    }

                    if (!ai.IsValidBackCard)
                    {
                        string reason = string.IsNullOrWhiteSpace(ai.Summary) ? "" : $" ({ai.Summary.Trim()})";
                        return BadRequest($"Ảnh mặt sau không phải mặt sau thẻ CCCD/Căn cước Việt Nam hợp lệ hoặc quá mờ{reason}. Vui lòng chụp lại rõ nét mặt sau thẻ CCCD.");
                    }

                    string extractedDigits = new string((ai.ExtractedNumber ?? string.Empty).Where(char.IsDigit).ToArray());
                    if (extractedDigits.Length == 12 && extractedDigits != cccd)
                    {
                        return BadRequest($"Số CCCD bạn nhập ({cccd}) không khớp với số định danh trên ảnh mặt trước ({extractedDigits}). Vui lòng kiểm tra và nhập lại đúng 12 chữ số trên thẻ.");
                    }
                }
            }

            string? newFrontUrl = null;
            string? newBackUrl = null;

            try
            {
                newFrontUrl = await _fileStorageService.SaveAsync(frontFile, "uploads/kyc");
                newBackUrl = await _fileStorageService.SaveAsync(backFile, "uploads/kyc");
            }
            catch (InvalidOperationException ex)
            {
                _fileStorageService.Delete(newFrontUrl);
                _fileStorageService.Delete(newBackUrl);
                return BadRequest(ex.Message);
            }

            try
            {
                var (oldFront, oldBack) = await _authService.SubmitIdentityAsync(
                    GetUserId(),
                    citizenIdNumber ?? string.Empty,
                    newFrontUrl,
                    newBackUrl,
                    GetIpAddress());

                _fileStorageService.Delete(oldFront);
                _fileStorageService.Delete(oldBack);

                return Ok(await _authService.GetProfileAsync(GetUserId()));
            }
            catch (ArgumentException ex)
            {
                _fileStorageService.Delete(newFrontUrl);
                _fileStorageService.Delete(newBackUrl);
                return BadRequest(ex.Message);
            }
            catch (InvalidOperationException ex)
            {
                _fileStorageService.Delete(newFrontUrl);
                _fileStorageService.Delete(newBackUrl);
                return BadRequest(ex.Message);
            }
            catch
            {
                _fileStorageService.Delete(newFrontUrl);
                _fileStorageService.Delete(newBackUrl);
                throw;
            }
        }

        // PUT api/account/password
        // Đổi mật khẩu làm token cũ hết hiệu lực (máy khác bị đăng xuất), nên trả token mới cho máy đang dùng
        [HttpPut("password")]
        [ProducesResponseType(typeof(AuthResponseDto), StatusCodes.Status200OK)]
        public async Task<IActionResult> ChangePassword(ChangePasswordDto dto)
        {
            try
            {
                var user = await _authService.ChangePasswordAsync(GetUserId(), dto, GetIpAddress());

                return Ok(_jwtTokenService.GenerateToken(user));
            }
            catch (ArgumentException ex)
            {
                return BadRequest(ex.Message);
            }
        }

        private static async Task<ReportImageFile> ReadFormFileAsync(IFormFile file)
        {
            await using var memory = new MemoryStream();
            await file.CopyToAsync(memory);
            string mediaType = file.FileName.EndsWith(".png", StringComparison.OrdinalIgnoreCase) ? "image/png" : "image/jpeg";
            return new ReportImageFile(memory.ToArray(), mediaType);
        }

        private string GetUserId() => User.FindFirstValue(ClaimTypes.NameIdentifier)!;

        private string GetIpAddress() => HttpContext.Connection.RemoteIpAddress?.ToString() ?? "Không xác định";
    }
}
