using Microsoft.AspNetCore.Identity;
using Microsoft.EntityFrameworkCore;
using RentMate.Core.Enums;
using RentMate.Core.Interfaces.Persistence;
using RentMate.Core.Models;
using RentMate.Core.ViewModels;
using RentMate.Service.Interfaces;
using System.Net;
using System.Security.Cryptography;

namespace RentMate.Service.Services
{
    // Khách hàng là tài khoản role "User" (vừa thuê vừa cho thuê được).
    // Không có chức năng xóa khách hàng: chỉ khóa, để giữ lịch sử giao dịch
    // và để email/SĐT cũ không đăng ký lại được.
    public class CustomerService : ICustomerService
    {
        // Đơn chưa kết thúc: còn tiền cọc hoặc đồ chưa trả xong
        private static readonly RentalStatus[] UnfinishedRentalStatuses =
        {
            RentalStatus.Pending,
            RentalStatus.Approved,
            RentalStatus.WaitingForPickup,
            RentalStatus.Rented,
            RentalStatus.Returned,
            RentalStatus.Overdue,
            RentalStatus.DamageClaimed,
            RentalStatus.Disputed
        };

        private readonly UserManager<ApplicationUser> _userManager;
        private readonly IUnitOfWork _unitOfWork;
        private readonly IAuditLogService _auditLogService;
        private readonly INotificationService _notificationService;
        private readonly IEmailService _emailService;

        public CustomerService(UserManager<ApplicationUser> userManager, IUnitOfWork unitOfWork, IAuditLogService auditLogService, INotificationService notificationService, IEmailService emailService)
        {
            _userManager = userManager;
            _unitOfWork = unitOfWork;
            _auditLogService = auditLogService;
            _notificationService = notificationService;
            _emailService = emailService;
        }

        public async Task<CustomerListViewModel> SearchAsync(string? searchTerm, bool? isActive, IdentityStatus? identityStatus = null, int page = 1)
        {
            var customerIds = (await _userManager.GetUsersInRoleAsync("User"))
                .Select(u => u.Id)
                .ToList();

            var baseQuery = _userManager.Users
                .AsNoTracking()
                .Where(u => customerIds.Contains(u.Id));

            int pendingIdentityCount = await baseQuery
                .CountAsync(u => u.IdentityStatus == IdentityStatus.Pending);

            var query = baseQuery;

            if (!string.IsNullOrWhiteSpace(searchTerm))
            {
                string keyword = searchTerm.Trim();

                query = query.Where(u =>
                    u.FullName.Contains(keyword) ||
                    (u.Email != null && u.Email.Contains(keyword)) ||
                    (u.PhoneNumber != null && u.PhoneNumber.Contains(keyword)) ||
                    (u.CitizenIdNumber != null && u.CitizenIdNumber.Contains(keyword)));
            }

            if (isActive.HasValue)
                query = query.Where(u => u.IsActive == isActive.Value);

            if (identityStatus.HasValue)
                query = query.Where(u => u.IdentityStatus == identityStatus.Value);

            int totalCount = await query.CountAsync();
            const int pageSize = 10;
            page = Math.Clamp(page, 1, Math.Max(1, (totalCount + pageSize - 1) / pageSize));

            var customers = await query
                .OrderByDescending(u => u.IdentityStatus == IdentityStatus.Pending)
                .ThenByDescending(u => u.CreatedAt)
                .Skip((page - 1) * pageSize).Take(pageSize)
                .Select(u => new CustomerViewModel
                {
                    Id = u.Id,
                    ConcurrencyStamp = u.ConcurrencyStamp,
                    FullName = u.FullName,
                    Email = u.Email ?? string.Empty,
                    PhoneNumber = u.PhoneNumber ?? string.Empty,
                    Address = u.Address,
                    IsActive = u.IsActive,
                    CreatedAt = u.CreatedAt,
                    ItemCount = u.Items.Count,
                    RentalCount = u.Rentals.Count,
                    CitizenIdNumber = u.CitizenIdNumber,
                    CitizenIdFrontUrl = u.CitizenIdFrontUrl,
                    CitizenIdBackUrl = u.CitizenIdBackUrl,
                    IdentityStatus = u.IdentityStatus,
                    IdentityRejectionReason = u.IdentityRejectionReason,
                    IdentityVerifiedAt = u.IdentityVerifiedAt,
                    UnpaidPenaltyAmount = u.UnpaidPenaltyAmount,
                    OwnerFaultCancelCount = u.OwnerFaultCancelCount
                })
                .ToListAsync();

            return new CustomerListViewModel
            {
                SearchTerm = searchTerm,
                IsActive = isActive,
                IdentityStatus = identityStatus,
                PendingIdentityCount = pendingIdentityCount,
                Customers = customers,
                Page = page, PageSize = pageSize, TotalCount = totalCount
            };
        }

        public async Task<CustomerViewModel?> GetByIdAsync(string id)
        {
            var user = await _userManager.FindByIdAsync(id);

            if (user == null || !await _userManager.IsInRoleAsync(user, "User"))
                return null;

            return new CustomerViewModel
            {
                Id = user.Id,
                FullName = user.FullName,
                Email = user.Email ?? string.Empty,
                PhoneNumber = user.PhoneNumber ?? string.Empty,
                Address = user.Address,
                IsActive = user.IsActive,
                CreatedAt = user.CreatedAt
            };
        }

        // Mật khẩu tạm chỉ gửi vào email của khách, người tạo không nhìn thấy.
        // Trả về false nếu đã tạo tài khoản nhưng gửi email thất bại.
        public async Task<bool> CreateAsync(CustomerViewModel model, string actorUserId, string ipAddress)
        {
            string email = model.Email.Trim();
            string phoneNumber = model.PhoneNumber.Trim();

            if (await _userManager.FindByEmailAsync(email) != null)
                throw new InvalidOperationException("Email đã tồn tại.");

            await EnsurePhoneNumberAvailableAsync(phoneNumber, null);

            var customer = new ApplicationUser
            {
                FullName = model.FullName.Trim(),
                Email = email,
                UserName = email,
                PhoneNumber = phoneNumber,
                Address = string.IsNullOrWhiteSpace(model.Address) ? null : model.Address.Trim(),
                IsActive = true,
                CreatedAt = DateTime.UtcNow
            };

            string temporaryPassword = GenerateTemporaryPassword();

            // Tạo tài khoản, gán role, ghi nhật ký là 3 lần lưu: lỗi ở bước nào cũng hoàn tác hết.
            // Gửi email nằm ngoài transaction: tài khoản đã tạo xong thì email lỗi cũng không hoàn tác.
            await _unitOfWork.BeginTransactionAsync();

            try
            {
                var result = await _userManager.CreateAsync(customer, temporaryPassword);

                if (!result.Succeeded)
                    throw new InvalidOperationException(string.Join(" ", result.Errors.Select(e => e.Description)));

                var roleResult = await _userManager.AddToRoleAsync(customer, "User");

                if (!roleResult.Succeeded)
                    throw new InvalidOperationException(string.Join(" ", roleResult.Errors.Select(e => e.Description)));

                await _auditLogService.RecordAsync("CreateCustomer", "Customer", customer.Id, $"Thêm khách hàng {customer.FullName} ({customer.Email}).", ipAddress, actorUserId);

                await _unitOfWork.SaveChangesAsync();

                await _unitOfWork.CommitTransactionAsync();
            }
            catch
            {
                await _unitOfWork.RollbackTransactionAsync();
                throw;
            }

            return await TrySendAsync(customer.Email!, "Tài khoản RentMate của bạn đã được tạo",
                $"<p>Xin chào {Encode(customer.FullName)},</p>" +
                "<p>Bộ phận quản trị RentMate vừa tạo tài khoản cho bạn.</p>" +
                $"<p>Email đăng nhập: <strong>{Encode(customer.Email)}</strong><br/>Mật khẩu tạm: <strong>{Encode(temporaryPassword)}</strong></p>" +
                "<p>Vui lòng đăng nhập ứng dụng RentMate và đổi mật khẩu ngay.</p>");
        }

        // Mọi thay đổi trong 1 lần lưu được gộp thành 1 dòng nhật ký
        public async Task UpdateAsync(CustomerViewModel model, string actorUserId, string ipAddress)
        {
            var customer = await FindCustomerAsync(model.Id);

            if (customer.ConcurrencyStamp != model.ConcurrencyStamp)
                throw new InvalidOperationException(ConcurrencyMessage);

            string fullName = model.FullName.Trim();
            string email = model.Email.Trim();
            string phoneNumber = model.PhoneNumber.Trim();
            string? address = string.IsNullOrWhiteSpace(model.Address) ? null : model.Address.Trim();

            var existingEmailUser = await _userManager.FindByEmailAsync(email);

            if (existingEmailUser != null && existingEmailUser.Id != customer.Id)
                throw new InvalidOperationException("Email đã được sử dụng bởi tài khoản khác.");

            await EnsurePhoneNumberAvailableAsync(phoneNumber, customer.Id);

            var changes = new List<string>();
            AddChange(changes, "họ tên", customer.FullName, fullName);
            AddChange(changes, "email", customer.Email, email);
            AddChange(changes, "số điện thoại", customer.PhoneNumber, phoneNumber);
            AddChange(changes, "địa chỉ", customer.Address, address);

            if (changes.Count == 0)
                return;

            string? oldEmail = customer.Email;

            customer.FullName = fullName;
            customer.Email = email;
            customer.UserName = email;
            customer.PhoneNumber = phoneNumber;
            customer.Address = address;

            await _auditLogService.RecordAsync("UpdateCustomer", "Customer", customer.Id, $"Cập nhật khách hàng {customer.FullName}. {string.Join(" ", changes)}", ipAddress, actorUserId);

            var result = await _userManager.UpdateAsync(customer);

            // Người khác lưu đúng lúc giữa bước kiểm tra và bước lưu
            if (result.Errors.Any(e => e.Code == nameof(IdentityErrorDescriber.ConcurrencyFailure)))
                throw new InvalidOperationException(ConcurrencyMessage);

            if (!result.Succeeded)
                throw new InvalidOperationException(string.Join(" ", result.Errors.Select(e => e.Description)));

            // Báo cho khách biết tài khoản vừa bị thay đổi; gửi lỗi thì vẫn giữ thay đổi đã lưu
            string body = $"<p>Xin chào {Encode(customer.FullName)},</p>" +
                "<p>Bộ phận quản trị RentMate vừa cập nhật thông tin tài khoản của bạn:</p>" +
                $"<ul>{string.Join("", changes.Select(c => $"<li>{Encode(c)}</li>"))}</ul>" +
                "<p>Nếu bạn không yêu cầu thay đổi này, vui lòng liên hệ bộ phận hỗ trợ RentMate.</p>";

            await TrySendAsync(email, "Thông tin tài khoản RentMate của bạn vừa được cập nhật", body);

            if (!string.IsNullOrEmpty(oldEmail) && !string.Equals(oldEmail, email, StringComparison.OrdinalIgnoreCase))
                await TrySendAsync(oldEmail, "Thông tin tài khoản RentMate của bạn vừa được cập nhật", body);
        }

        public async Task ApproveIdentityAsync(string id, string actorUserId, string ipAddress)
        {
            var customer = await FindCustomerAsync(id);

            if (customer.IdentityStatus != IdentityStatus.Pending)
                throw new InvalidOperationException("Khách hàng này không ở trạng thái chờ duyệt CCCD.");

            customer.IdentityStatus = IdentityStatus.Verified;
            customer.IdentityVerifiedAt = DateTime.UtcNow;
            customer.IdentityRejectionReason = null;

            await _unitOfWork.BeginTransactionAsync();
            try
            {
                var result = await _userManager.UpdateAsync(customer);
                if (!result.Succeeded)
                    throw new InvalidOperationException(string.Join(" ", result.Errors.Select(e => e.Description)));

                await _auditLogService.RecordAsync(
                    "ApproveIdentity",
                    "Customer",
                    customer.Id,
                    $"Duyệt xác thực CCCD cho khách hàng {customer.FullName} ({customer.Email}).",
                    ipAddress,
                    actorUserId);

                await _notificationService.AddAsync(
                    customer.Id,
                    NotificationType.System,
                    "Xác thực CCCD thành công",
                    "Hồ sơ CCCD của bạn đã được duyệt. Bạn có thể thuê các món đồ giá trị cao có yêu cầu xác thực danh tính.");

                await _unitOfWork.SaveChangesAsync();
                await _unitOfWork.CommitTransactionAsync();
            }
            catch
            {
                await _unitOfWork.RollbackTransactionAsync();
                throw;
            }
        }

        public async Task RejectIdentityAsync(string id, string reason, string actorUserId, string ipAddress)
        {
            reason = (reason ?? string.Empty).Trim();
            if (reason.Length == 0)
                throw new InvalidOperationException("Vui lòng nhập lý do từ chối CCCD để khách biết cần chụp lại gì.");
            if (reason.Length > 500)
                throw new InvalidOperationException("Lý do từ chối tối đa 500 ký tự.");

            var customer = await FindCustomerAsync(id);

            if (customer.IdentityStatus != IdentityStatus.Pending)
                throw new InvalidOperationException("Khách hàng này không ở trạng thái chờ duyệt CCCD.");

            customer.IdentityStatus = IdentityStatus.Rejected;
            customer.IdentityRejectionReason = reason;
            customer.IdentityVerifiedAt = null;
            // Giải phóng số CCCD nếu bị nhập sai / từ chối để khách nhập lại
            customer.CitizenIdNumber = null;

            await _unitOfWork.BeginTransactionAsync();
            try
            {
                var result = await _userManager.UpdateAsync(customer);
                if (!result.Succeeded)
                    throw new InvalidOperationException(string.Join(" ", result.Errors.Select(e => e.Description)));

                await _auditLogService.RecordAsync(
                    "RejectIdentity",
                    "Customer",
                    customer.Id,
                    $"Từ chối xác thực CCCD của {customer.FullName} ({customer.Email}). Lý do: {reason}",
                    ipAddress,
                    actorUserId);

                await _notificationService.AddAsync(
                    customer.Id,
                    NotificationType.System,
                    "Hồ sơ CCCD bị từ chối",
                    $"Lý do: {reason}. Vui lòng vào Tài khoản > Xác thực danh tính để gửi lại.");

                await _unitOfWork.SaveChangesAsync();
                await _unitOfWork.CommitTransactionAsync();
            }
            catch
            {
                await _unitOfWork.RollbackTransactionAsync();
                throw;
            }
        }

        public async Task<List<(string Id, string Label)>> GetCustomersWithIdentityAsync()
        {
            var rows = await _userManager.Users
                .AsNoTracking()
                .Where(u => u.IdentityStatus != IdentityStatus.None || u.CitizenIdNumber != null)
                .OrderBy(u => u.FullName)
                .Select(u => new { u.Id, u.FullName, u.Email, u.CitizenIdNumber, u.IdentityStatus })
                .ToListAsync();

            return rows.Select(u => (
                u.Id,
                $"{u.FullName} ({u.Email})" + (string.IsNullOrWhiteSpace(u.CitizenIdNumber) ? "" : $" · {u.CitizenIdNumber}")
            )).ToList();
        }

        public async Task<(int ResetCount, List<string> ImageUrlsToDelete)> DevResetIdentityAsync(
            string? customerId,
            string actorUserId,
            string ipAddress)
        {
            List<ApplicationUser> targets;

            if (!string.IsNullOrWhiteSpace(customerId))
            {
                var customer = await FindCustomerAsync(customerId);
                targets = new List<ApplicationUser> { customer };
            }
            else
            {
                targets = await _userManager.Users
                    .Where(u =>
                        u.IdentityStatus != IdentityStatus.None ||
                        u.CitizenIdNumber != null ||
                        u.CitizenIdFrontUrl != null ||
                        u.CitizenIdBackUrl != null)
                    .ToListAsync();
            }

            if (targets.Count == 0)
                return (0, new List<string>());

            var urls = new HashSet<string>(StringComparer.OrdinalIgnoreCase);

            await _unitOfWork.BeginTransactionAsync();
            try
            {
                foreach (var u in targets)
                {
                    if (!string.IsNullOrWhiteSpace(u.CitizenIdFrontUrl)) urls.Add(u.CitizenIdFrontUrl.Trim());
                    if (!string.IsNullOrWhiteSpace(u.CitizenIdBackUrl)) urls.Add(u.CitizenIdBackUrl.Trim());

                    u.CitizenIdNumber = null;
                    u.CitizenIdFrontUrl = null;
                    u.CitizenIdBackUrl = null;
                    u.IdentityStatus = IdentityStatus.None;
                    u.IdentityRejectionReason = null;
                    u.IdentityVerifiedAt = null;

                    var res = await _userManager.UpdateAsync(u);
                    if (!res.Succeeded)
                        throw new InvalidOperationException(string.Join(" ", res.Errors.Select(e => e.Description)));
                }

                await _auditLogService.RecordAsync(
                    "DevResetIdentity",
                    "Customer",
                    string.IsNullOrWhiteSpace(customerId) ? null : customerId,
                    string.IsNullOrWhiteSpace(customerId)
                        ? $"[Dev] Đặt lại xác thực CCCD cho toàn bộ {targets.Count} tài khoản."
                        : $"[Dev] Đặt lại xác thực CCCD cho {targets[0].FullName} ({targets[0].Email}).",
                    ipAddress,
                    actorUserId);

                await _unitOfWork.SaveChangesAsync();
                await _unitOfWork.CommitTransactionAsync();
            }
            catch
            {
                await _unitOfWork.RollbackTransactionAsync();
                throw;
            }

            return (targets.Count, urls.ToList());
        }

        private const string ConcurrencyMessage = "Khách hàng này vừa được cập nhật ở nơi khác. Vui lòng tải lại trang rồi sửa lại.";

        // Hệ thống sinh mật khẩu tạm và chỉ gửi vào email của khách; người bấm không nhìn thấy,
        // nhật ký chỉ ghi nhận hành động. Trả về false nếu đã đặt lại nhưng gửi email thất bại.
        public async Task<bool> ResetPasswordAsync(string id, string actorUserId, string ipAddress)
        {
            var customer = await FindCustomerAsync(id);

            string temporaryPassword = GenerateTemporaryPassword();

            var removeResult = await _userManager.RemovePasswordAsync(customer);

            if (!removeResult.Succeeded)
                throw new InvalidOperationException(string.Join(" ", removeResult.Errors.Select(e => e.Description)));

            var addResult = await _userManager.AddPasswordAsync(customer, temporaryPassword);

            if (!addResult.Succeeded)
                throw new InvalidOperationException(string.Join(" ", addResult.Errors.Select(e => e.Description)));

            await _userManager.ResetAccessFailedCountAsync(customer);
            await _userManager.SetLockoutEndDateAsync(customer, null);

            await _auditLogService.RecordAsync("ResetPassword", "Customer", customer.Id, $"Đặt lại mật khẩu cho khách hàng {customer.FullName} ({customer.Email}).", ipAddress, actorUserId);

            await _unitOfWork.SaveChangesAsync();

            return await TrySendAsync(customer.Email!, "Mật khẩu RentMate của bạn đã được đặt lại",
                $"<p>Xin chào {Encode(customer.FullName)},</p>" +
                "<p>Bộ phận quản trị RentMate vừa đặt lại mật khẩu cho tài khoản của bạn.</p>" +
                $"<p>Mật khẩu tạm: <strong>{Encode(temporaryPassword)}</strong></p>" +
                "<p>Vui lòng đăng nhập ứng dụng RentMate và đổi mật khẩu ngay. Nếu bạn không yêu cầu, hãy liên hệ bộ phận hỗ trợ.</p>");
        }

        public async Task<bool> SetActiveAsync(string id, bool isActive, string actorUserId, string ipAddress)
        {
            var customer = await FindCustomerAsync(id);

            // Trang của người bấm có thể đã cũ: người khác vừa khóa/mở trước đó
            if (customer.IsActive == isActive)
                throw new InvalidOperationException(isActive ? "Khách hàng này đã được mở khóa trước đó." : "Khách hàng này đã bị khóa trước đó.");

            bool newIsActive = isActive;

            if (!newIsActive)
            {
                // Khách đang thuê đồ hoặc đang có người thuê đồ của mình thì chưa được khóa
                bool hasUnfinishedRentals = await _unitOfWork.Rentals
                    .BuildQuery(r =>
                        (r.RenterId == customer.Id || r.Item.OwnerId == customer.Id) &&
                        UnfinishedRentalStatuses.Contains(r.Status))
                    .AnyAsync();

                if (hasUnfinishedRentals)
                    throw new InvalidOperationException("Khách hàng đang có đơn thuê chưa hoàn tất nên chưa thể khóa.");
            }

            customer.IsActive = newIsActive;

            if (newIsActive)
            {
                customer.AccessFailedCount = 0;
                customer.LockoutEnd = null;
            }

            await _auditLogService.RecordAsync(newIsActive ? "UnlockUser" : "LockUser", "Customer", customer.Id, newIsActive ? $"Mở khóa khách hàng {customer.FullName} ({customer.Email})." : $"Khóa khách hàng {customer.FullName} ({customer.Email}).", ipAddress, actorUserId);

            await _userManager.UpdateAsync(customer);

            return newIsActive;
        }

        private async Task<ApplicationUser> FindCustomerAsync(string id)
        {
            var user = await _userManager.FindByIdAsync(id);

            if (user == null || !await _userManager.IsInRoleAsync(user, "User"))
                throw new InvalidOperationException("Khách hàng không tồn tại.");

            return user;
        }

        private async Task EnsurePhoneNumberAvailableAsync(string phoneNumber, string? excludeUserId)
        {
            bool phoneExists = await _userManager.Users
                .AnyAsync(u => u.PhoneNumber == phoneNumber && u.Id != excludeUserId);

            if (phoneExists)
                throw new InvalidOperationException("Số điện thoại đã được sử dụng bởi tài khoản khác.");
        }

        // Đủ yêu cầu mặc định của Identity: chữ hoa, chữ thường, số, ký tự đặc biệt
        private static string GenerateTemporaryPassword()
        {
            return $"Rm@{RandomNumberGenerator.GetInt32(100000, 1000000)}x";
        }

        private async Task<bool> TrySendAsync(string toEmail, string subject, string htmlBody)
        {
            try
            {
                await _emailService.SendAsync(toEmail, subject, htmlBody);
                return true;
            }
            catch (InvalidOperationException)
            {
                return false;
            }
        }

        private static string Encode(string? value) => WebUtility.HtmlEncode(value ?? string.Empty);

        private static void AddChange(List<string> changes, string label, string? oldValue, string? newValue)
        {
            if (oldValue == newValue)
                return;

            changes.Add($"Thay đổi {label} từ {oldValue ?? "(trống)"} sang {newValue ?? "(trống)"}.");
        }
    }
}
