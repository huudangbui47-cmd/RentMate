using System.Data;
using System.Text.RegularExpressions;
using Microsoft.AspNetCore.Identity;
using Microsoft.EntityFrameworkCore;
using RentMate.Core.Enums;
using RentMate.Core.Interfaces.Persistence;
using RentMate.Core.Models;
using RentMate.Core.ViewModels;
using RentMate.Service.DTOs.Rentals;
using RentMate.Service.DTOs.Settings;
using RentMate.Service.DTOs.Shipping;
using RentMate.Service.Interfaces;

namespace RentMate.Service.Services
{
    public class RentalService : IRentalService
    {
        // Phí nền tảng trừ trên tiền thuê lúc hoàn tất (không tính trên tiền cọc).
        // Tỉ lệ phí lưu trong từng đơn (Rental.PlatformFeeRate) theo cài đặt lúc đặt đơn.
        // Phần chủ đồ nhận và phần RentMate giữ lại của một đơn (Dashboard dùng để tính doanh thu)
        public static decimal OwnerIncome(decimal totalPrice, decimal feeRate) => Math.Round(totalPrice * (1 - feeRate), 0);

        public static decimal PlatformFee(decimal totalPrice, decimal feeRate) => totalPrice - OwnerIncome(totalPrice, feeRate);

        // 0.05 → "5%", 0.025 → "2,5%"
        public static string FeeText(decimal feeRate) => (feeRate * 100).ToString("0.##", System.Globalization.CultureInfo.GetCultureInfo("vi-VN")) + "%";

        // Giới hạn đơn thuê, hạn thanh toán, hạn kiểm tra... lấy từ cài đặt hệ thống (ISystemSettingService)

        private readonly IUnitOfWork _unitOfWork;
        private readonly IWalletService _walletService;
        private readonly INotificationService _notificationService;
        private readonly IAuditLogService _auditLogService;

        private readonly IShippingService _shippingService;
        private readonly ISystemSettingService _settingService;
        private readonly UserManager<ApplicationUser> _userManager;

        public RentalService(IUnitOfWork unitOfWork, IWalletService walletService, INotificationService notificationService, IAuditLogService auditLogService, IShippingService shippingService, ISystemSettingService settingService, UserManager<ApplicationUser> userManager)
        {
            _settingService = settingService;
            _shippingService = shippingService;
            _unitOfWork = unitOfWork;
            _walletService = walletService;
            _notificationService = notificationService;
            _auditLogService = auditLogService;
            _userManager = userManager;
        }

        // =========================
        // CREATE RENTAL REQUEST
        // =========================
        public async Task<RentalDto> CreateAsync(
            CreateRentalDto dto,
            string renterId)
        {
            if (dto.StartDate.Date < DateTime.UtcNow.Date)
            {
                throw new ArgumentException(
                    "Ngày bắt đầu thuê không được ở trong quá khứ.");
            }

            if (dto.EndDate.Date < dto.StartDate.Date)
            {
                throw new ArgumentException(
                    "Ngày trả phải sau hoặc trùng ngày nhận.");
            }

            var settings = await _settingService.GetAsync();

            if (dto.StartDate.Date > DateTime.UtcNow.Date.AddDays(settings.MaxDaysAhead))
            {
                throw new ArgumentException(
                    $"Chỉ đặt thuê trước tối đa {settings.MaxDaysAhead} ngày.");
            }

            var numberOfDays =
                (dto.EndDate.Date - dto.StartDate.Date).Days + 1;

            if (numberOfDays > settings.MaxRentalDays)
            {
                throw new ArgumentException(
                    $"Mỗi đơn thuê tối đa {settings.MaxRentalDays} ngày.");
            }

            var item = await _unitOfWork.Items
                .BuildQuery(i => i.Id == dto.ItemId)
                .FirstOrDefaultAsync();

            // Chỉ thuê được đồ đã duyệt (đang trống hoặc đang có người thuê thì đặt lịch khác)
            if (item == null ||
                (item.Status != ItemStatus.Available && item.Status != ItemStatus.Rented))
            {
                throw new ArgumentException(
                    "Đồ không tồn tại hoặc hiện không cho thuê.");
            }

            // Không được thuê đồ của chính mình
            if (item.OwnerId == renterId)
            {
                throw new InvalidOperationException(
                    "Bạn không thể thuê đồ của chính mình.");
            }

            var renter = await _userManager.FindByIdAsync(renterId)
                ?? throw new ArgumentException("Tài khoản người thuê không tồn tại.");

            // Chặn đặt thuê mới nếu người thuê còn nợ bồi thường vượt tiền cọc chưa thanh toán
            if (renter.UnpaidPenaltyAmount > 0)
            {
                throw new InvalidOperationException(
                    $"Bạn đang có khoản nợ bồi thường {NotificationService.Money(renter.UnpaidPenaltyAmount)} chưa thanh toán. Vui lòng vào Ví thanh toán trước khi đặt thuê mới.");
            }

            // Món đồ giá trị cao yêu cầu người thuê phải xác thực CCCD trước
            if (item.RequireVerifiedRenter && renter.IdentityStatus != IdentityStatus.Verified)
            {
                throw new InvalidOperationException(
                    "Món đồ này yêu cầu người thuê xác thực CCCD trước khi đặt thuê. Vui lòng vào Tài khoản > Xác thực danh tính.");
            }

            // Mỗi người chỉ có một yêu cầu đang mở cho cùng một món đồ (chống gửi trùng/spam)
            var hasOpenRequest = await _unitOfWork.Rentals
                .BuildQuery(r =>
                    r.ItemId == item.Id &&
                    r.RenterId == renterId &&
                    (r.Status == RentalStatus.Pending ||
                     r.Status == RentalStatus.Approved ||
                     r.Status == RentalStatus.WaitingForPickup))
                .AnyAsync();

            if (hasOpenRequest)
            {
                throw new InvalidOperationException(
                    "Bạn đã có một đơn thuê món đồ này đang xử lý. Hãy xem trong mục Đơn thuê.");
            }

            // Ngày đã có người thuê chắc chắn thì báo ngay, không đợi chủ đồ duyệt mới biết
            var startDate = dto.StartDate.Date;
            var endDate = dto.EndDate.Date;

            var busy = await _unitOfWork.Rentals
                .BuildQuery(r =>
                    r.ItemId == item.Id &&
                    (r.Status == RentalStatus.Approved ||
                     r.Status == RentalStatus.WaitingForPickup ||
                     r.Status == RentalStatus.Rented ||
                     r.Status == RentalStatus.Overdue) &&
                    startDate <= r.EndDate &&
                    endDate >= r.StartDate)
                .OrderBy(r => r.StartDate)
                .Select(r => new { r.StartDate, r.EndDate })
                .FirstOrDefaultAsync();

            if (busy != null)
            {
                throw new InvalidOperationException(
                    $"Đồ đã có người thuê từ {busy.StartDate:dd/MM} đến {busy.EndDate:dd/MM}. Vui lòng chọn ngày khác.");
            }

            if (!Enum.IsDefined(typeof(DeliveryMethod), dto.DeliveryMethod))
            {
                throw new ArgumentException("Cách nhận đồ không hợp lệ.");
            }

            bool ship = dto.DeliveryMethod == DeliveryMethod.Ghn;

            if (ship)
            {
                if (!_shippingService.IsEnabled)
                {
                    throw new InvalidOperationException("Giao hàng GHN chưa được bật, vui lòng chọn nhận đồ trực tiếp.");
                }

                var phone = dto.ShipToPhone?.Trim() ?? "";

                if (string.IsNullOrWhiteSpace(dto.ShipToName) ||
                    string.IsNullOrWhiteSpace(dto.ShipToAddress) ||
                    string.IsNullOrWhiteSpace(dto.ShipToWardCode) ||
                    dto.ShipToDistrictId is null or <= 0)
                {
                    throw new ArgumentException("Vui lòng nhập đủ tên người nhận, địa chỉ và chọn tỉnh, quận, phường.");
                }

                if (phone.Length < 10 || phone.Length > 11 || !phone.All(char.IsDigit) || phone[0] != '0')
                {
                    throw new ArgumentException("Số điện thoại người nhận không hợp lệ.");
                }
            }

            int discountPercent = item.DiscountPercent > 0 && numberOfDays >= item.DiscountMinDays
                ? item.DiscountPercent
                : 0;
            decimal discountAmount = Math.Round(item.PricePerDay * numberOfDays * discountPercent / 100m, 0);

            // Ước tính phí ship GHN chiều đi (người thuê chịu; thu vào Escrow khi thanh toán và hoàn cho chủ đồ khi tất toán)
            decimal? estimatedShippingFee = ship
                ? await _shippingService.EstimateFeeAsync(dto.ShipToDistrictId!.Value, dto.ShipToWardCode!.Trim(), 1000)
                : null;

            var rental = new Rental
            {
                PlatformFeeRate = settings.PlatformFeeRate,
                ItemId = item.Id,
                RenterId = renterId,

                DeliveryMethod = dto.DeliveryMethod,
                ReturnDeliveryMethod = dto.DeliveryMethod,
                ShippingFee = estimatedShippingFee,
                ShipToName = ship ? Cut(dto.ShipToName!.Trim(), 100) : null,
                ShipToPhone = ship ? dto.ShipToPhone!.Trim() : null,
                ShipToAddress = ship ? Cut(dto.ShipToAddress!.Trim(), 300) : null,
                ShipToDistrictId = ship ? dto.ShipToDistrictId : null,
                ShipToWardCode = ship ? dto.ShipToWardCode!.Trim() : null,
                ShipToAreaText = ship ? Cut(dto.ShipToAreaText?.Trim() ?? "", 300) : null,

                StartDate = dto.StartDate.Date,
                EndDate = dto.EndDate.Date,

                // Giữ giá tại thời điểm tạo đơn
                PricePerDay = item.PricePerDay,
                DepositAmount = item.DepositAmount,

                // Ưu đãi thuê dài ngày của chủ đồ, làm tròn tới đồng
                DiscountPercent = discountPercent,
                DiscountAmount = discountAmount,

                TotalPrice =
                    item.PricePerDay * numberOfDays - discountAmount,

                RequestNote = dto.RequestNote,

                Status = RentalStatus.Pending,

                RequestedAt = DateTime.UtcNow
            };

            await _unitOfWork.Rentals.AddAsync(rental);

            await _notificationService.AddAsync(item.OwnerId, NotificationType.RentalRequest,
                "Có yêu cầu thuê mới",
                $"Có người muốn thuê '{item.ItemName}' từ {rental.StartDate:dd/MM} đến {rental.EndDate:dd/MM}. Vào Đơn thuê để duyệt.");

            await _unitOfWork.SaveChangesAsync();

            var result =
                await GetRentalDtoAsync(rental.Id);

            return result!;
        }

        // =========================
        // GET MY RENTALS
        // =========================
        public async Task<List<RentalDto>> GetMyRentalsAsync(
            string userId)
        {
            var rentals = await RentalQuery()
                .Where(r =>
                    r.RenterId == userId ||
                    r.Item.OwnerId == userId)
                .OrderByDescending(r => r.RequestedAt)
                .ToListAsync();

            var settings = await _settingService.GetAsync();

            return rentals
                .Select(r => ToDto(r, settings))
                .ToList();
        }

        // =========================
        // GET RENTAL DETAIL
        // =========================
        public async Task<RentalDto?> GetByIdAsync(
            int rentalId,
            string userId)
        {
            var rental = await RentalQuery()
                .FirstOrDefaultAsync(r =>
                    r.Id == rentalId &&
                    (
                        r.RenterId == userId ||
                        r.Item.OwnerId == userId
                    ));

            if (rental == null)
            {
                return null;
            }

            return ToDto(rental, await _settingService.GetAsync());
        }

        // =========================
        // APPROVE
        // =========================
        public Task<bool> ApproveAsync(int rentalId, string ownerId) =>
            RunSeriallyAsync(() => ApproveCoreAsync(rentalId, ownerId));

        private async Task<bool> ApproveCoreAsync(
            int rentalId,
            string ownerId)
        {
            var rental = await GetRentalWithItemAsync(rentalId);

            if (rental == null)
            {
                return false;
            }

            if (rental.Item.OwnerId != ownerId)
            {
                throw new UnauthorizedAccessException();
            }

            if (rental.Status != RentalStatus.Pending)
            {
                throw new InvalidOperationException(
                    "Chỉ duyệt được đơn đang chờ duyệt.");
            }

            // Chỉ đồ đang hiện trên app (trống hoặc đang có người thuê) mới duyệt được.
            // Đồ bị ẩn, tạm ngưng, chờ duyệt lại sau khi sửa hoặc bị từ chối thì chặn.
            if (!IsRentable(rental.Item.Status))
            {
                throw new InvalidOperationException(
                    "Đồ đang bị ẩn, tạm ngưng hoặc chờ quản lý duyệt lại, chưa duyệt đơn được.");
            }

            // Kiểm tra lịch thuê trùng
            var hasConflict = await _unitOfWork.Rentals
                .BuildQuery(r =>
                    r.Id != rentalId &&
                    r.ItemId == rental.ItemId &&

                    (
                        r.Status == RentalStatus.Approved ||
                        r.Status == RentalStatus.WaitingForPickup ||
                        r.Status == RentalStatus.Rented ||
                        r.Status == RentalStatus.Overdue
                    ) &&

                    rental.StartDate <= r.EndDate &&
                    rental.EndDate >= r.StartDate)
                .AnyAsync();

            if (hasConflict)
            {
                throw new InvalidOperationException(
                    "Đồ đã có người thuê trong khoảng thời gian này.");
            }

            rental.Status = RentalStatus.Approved;
            rental.ApprovedAt = DateTime.UtcNow;

            // Tự động từ chối tất cả các đơn Pending khác cùng món đồ có khoảng ngày giao thoa
            var overlappingIds = await _unitOfWork.Rentals
                .BuildQuery(r =>
                    r.Id != rentalId &&
                    r.ItemId == rental.ItemId &&
                    r.Status == RentalStatus.Pending &&
                    r.StartDate <= rental.EndDate &&
                    r.EndDate >= rental.StartDate)
                .Select(r => r.Id)
                .ToListAsync();

            if (overlappingIds.Count > 0)
            {
                var overlapping = await _unitOfWork.Rentals.GetByIdsAsync(overlappingIds);
                foreach (var other in overlapping)
                {
                    if (other.Status != RentalStatus.Pending) continue;

                    other.Status = RentalStatus.Rejected;
                    other.CancelReason = "Chủ đồ đã duyệt một yêu cầu thuê khác trùng khoảng thời gian này.";

                    await _notificationService.AddAsync(other.RenterId, NotificationType.RentalRejected,
                        "Yêu cầu thuê không được duyệt",
                        $"Đơn #{other.Id} '{rental.Item.ItemName}' ({other.StartDate:dd/MM} – {other.EndDate:dd/MM}) đã tự động đóng vì chủ đồ vừa duyệt một yêu cầu khác trùng khoảng thời gian này.");
                }
            }

            // Nếu món đồ yêu cầu xác thực CCCD mà người thuê chưa Verified, nhắc hoàn tất trước khi bấm Thanh toán
            string kycReminder = string.Empty;
            if (rental.Item.RequireVerifiedRenter)
            {
                var renter = await _userManager.FindByIdAsync(rental.RenterId);
                if (renter == null || renter.IdentityStatus != IdentityStatus.Verified)
                {
                    kycReminder = " Lưu ý: Chủ đồ yêu cầu tài khoản đã xác thực CCCD — vui lòng vào Tài khoản → Xác thực danh tính trước khi bấm Thanh toán.";
                }
            }

            var settings = await _settingService.GetAsync();
            await _notificationService.AddAsync(rental.RenterId, NotificationType.RentalApproved,
                "Đơn thuê đã được đồng ý",
                $"Chủ đồ đã đồng ý cho thuê '{rental.Item.ItemName}'. Hãy thanh toán trong {settings.PaymentTimeoutHours} giờ để giữ lịch.{kycReminder}");

            await _unitOfWork.SaveChangesAsync();

            return true;
        }

        // =========================
        // REJECT
        // =========================
        public async Task<bool> RejectAsync(
            int rentalId,
            string ownerId)
        {
            var rental = await GetRentalWithItemAsync(rentalId);

            if (rental == null)
            {
                return false;
            }

            if (rental.Item.OwnerId != ownerId)
            {
                throw new UnauthorizedAccessException();
            }

            if (rental.Status != RentalStatus.Pending)
            {
                throw new InvalidOperationException(
                    "Chỉ từ chối được đơn đang chờ duyệt.");
            }

            rental.Status = RentalStatus.Rejected;

            await _notificationService.AddAsync(rental.RenterId, NotificationType.RentalRejected,
                "Đơn thuê bị từ chối",
                $"Chủ đồ đã từ chối yêu cầu thuê '{rental.Item.ItemName}'. Bạn có thể tìm món đồ khác trên trang Khám phá.");

            await _unitOfWork.SaveChangesAsync();

            return true;
        }

        // =========================
        // PICKUP (người thuê xác nhận đã nhận đồ = đồng ý biên bản lúc giao)
        // =========================
        public Task<bool> PickupAsync(int rentalId, string renterId) =>
            RunSeriallyAsync(() => PickupCoreAsync(rentalId, renterId));

        private async Task<bool> PickupCoreAsync(
            int rentalId,
            string renterId)
        {
            var rental = await GetRentalWithItemAsync(rentalId);

            if (rental == null)
            {
                return false;
            }

            // Người nhận đồ xác nhận, không để chủ đồ tự bấm "đã giao" khi chưa đưa đồ
            if (rental.RenterId != renterId)
            {
                throw new UnauthorizedAccessException();
            }

            if (rental.Status != RentalStatus.WaitingForPickup)
            {
                throw new InvalidOperationException(
                    "Chỉ xác nhận nhận đồ được khi đơn đã thanh toán và chưa nhận.");
            }

            // Người thuê phải tự chụp ảnh lúc nhận (biên bản này chỉ lập được sau biên bản lúc giao của chủ đồ)
            var hasRenterReport = await _unitOfWork.ConditionReports
                .BuildQuery(c =>
                    c.RentalId == rentalId &&
                    c.ReportType == ConditionReportType.RenterReceived)
                .AnyAsync();

            if (!hasRenterReport)
            {
                throw new InvalidOperationException(
                    "Hãy chụp ảnh biên bản lúc nhận đồ (nút Biên bản) trước khi bấm Đã nhận đồ.");
            }

            var now = DateTime.UtcNow;

            rental.Status = RentalStatus.Rented;
            rental.ReceivedAt = now;

            string shiftNote = await ApplyLateDeliveryAsync(rental, now);

            if (shiftNote.Length > 0)
            {
                await _notificationService.AddAsync(rental.RenterId, NotificationType.System,
                    "Đã tính lại ngày thuê", $"Đơn #{rental.Id} '{rental.Item.ItemName}':{shiftNote}");
            }

            // Không ghi đè khi đồ đang bị ẩn/chờ duyệt lại
            if (rental.Item.Status == ItemStatus.Available)
            {
                rental.Item.Status = ItemStatus.Rented;
            }

            await _notificationService.AddAsync(rental.Item.OwnerId, NotificationType.System,
                "Người thuê đã nhận đồ",
                $"Đơn #{rental.Id} '{rental.Item.ItemName}': người thuê đã nhận đồ và đồng ý biên bản lúc giao. Hạn trả {rental.EndDate:dd/MM/yyyy}.{shiftNote}");

            await _unitOfWork.SaveChangesAsync();

            return true;
        }

        // =========================
        // RETURN
        // =========================
        public async Task<bool> ReturnAsync(
            int rentalId,
            string renterId)
        {
            var rental = await GetRentalWithItemAsync(rentalId);

            if (rental == null)
            {
                return false;
            }

            if (rental.RenterId != renterId)
            {
                throw new UnauthorizedAccessException();
            }

            if (rental.Status != RentalStatus.Rented && rental.Status != RentalStatus.Overdue)
            {
                throw new InvalidOperationException(
                    "Chỉ trả được đồ đang thuê hoặc đang quá hạn.");
            }

            // Đơn trả qua GHN bắt buộc người thuê lập biên bản đóng gói gửi trả (RenterReturned) và tạo vận đơn GHN chiều về
            if (EffectiveReturnMethod(rental) == DeliveryMethod.Ghn)
            {
                var hasReturnReport = await _unitOfWork.ConditionReports
                    .BuildQuery(c =>
                        c.RentalId == rentalId &&
                        c.ReportType == ConditionReportType.RenterReturned)
                    .AnyAsync();

                if (!hasReturnReport)
                {
                    throw new InvalidOperationException(
                        "Đơn trả qua GHN cần chụp ảnh biên bản tình trạng & đóng gói gửi trả (nút Biên bản) trước khi gửi trả.");
                }

                if (string.IsNullOrWhiteSpace(rental.ReturnShippingOrderCode))
                {
                    throw new InvalidOperationException(
                        "Đơn trả qua GHN cần bấm \"Tạo vận đơn trả GHN\" để tạo mã vận đơn chiều về trước.");
                }
            }

            rental.Status = RentalStatus.Returned;
            rental.ReturnedAt = DateTime.UtcNow;

            var settings = await _settingService.GetAsync();

            string ownerReturnMsg = EffectiveReturnMethod(rental) == DeliveryMethod.Ghn
                ? $"Đơn #{rental.Id} '{rental.Item.ItemName}': người thuê đã gửi trả qua GHN (mã {rental.ReturnShippingOrderCode}). Khi nhận được hàng, hãy chụp ảnh biên bản nhận lại rồi bấm Hoàn tất."
                : $"Đơn #{rental.Id} '{rental.Item.ItemName}': người thuê báo đã bàn giao trả đồ trực tiếp. Hãy vào Đơn thuê để Xác nhận đã nhận lại đồ (hoặc báo Chưa nhận được đồ nếu chưa thấy hàng).";

            await _notificationService.AddAsync(rental.Item.OwnerId, NotificationType.ReturnReminder,
                "Người thuê đã trả đồ",
                ownerReturnMsg);

            await _unitOfWork.SaveChangesAsync();

            return true;
        }

        // =========================
        // CHỐNG TRẢ KHỐNG: CHỦ ĐỒ XÁC NHẬN ĐÃ NHẬN LẠI ĐỒ / BÁO CHƯA NHẬN ĐƯỢC ĐỒ
        // =========================
        public Task<bool> ConfirmReturnReceivedAsync(int rentalId, string ownerId) =>
            RunSeriallyAsync(async () =>
            {
                var rental = await GetRentalWithItemAsync(rentalId);
                if (rental == null) return false;
                if (rental.Item.OwnerId != ownerId) throw new UnauthorizedAccessException();

                if (rental.Status != RentalStatus.Returned)
                {
                    throw new InvalidOperationException("Chỉ xác nhận nhận lại đồ khi người thuê đã báo trả.");
                }

                var now = DateTime.UtcNow;
                rental.OwnerConfirmedReturnAt ??= now;

                if (EffectiveReturnMethod(rental) == DeliveryMethod.Ghn)
                {
                    // Trên GHN dev không có shipper thật chuyển trạng thái: gán mốc Picked (nếu chưa có) và Delivered để chốt ngày trả & đồng hồ 3 ngày công bằng
                    rental.ReturnPickedAt ??= rental.ReturnShippingCreatedAt ?? rental.ReturnedAt ?? now;
                    rental.ReturnDeliveredAt ??= now;
                }

                await _notificationService.AddAsync(rental.RenterId, NotificationType.System,
                    "Chủ đồ đã xác nhận nhận lại đồ",
                    $"Đơn #{rental.Id} '{rental.Item.ItemName}': chủ đồ đã xác nhận nhận lại đồ và đang kiểm tra tình trạng để hoàn tất đơn.");

                await _unitOfWork.SaveChangesAsync();
                return true;
            });

        public Task<bool> ReportReturnNotReceivedAsync(int rentalId, string ownerId, string? reason) =>
            RunSeriallyAsync(async () =>
            {
                var rental = await GetRentalWithItemAsync(rentalId);
                if (rental == null) return false;
                if (rental.Item.OwnerId != ownerId) throw new UnauthorizedAccessException();

                if (rental.Status != RentalStatus.Returned)
                {
                    throw new InvalidOperationException("Chỉ báo chưa nhận được đồ khi người thuê đang ở trạng thái đã báo trả.");
                }

                if (rental.OwnerConfirmedReturnAt != null)
                {
                    throw new InvalidOperationException("Bạn đã xác nhận nhận lại đồ trước đó rồi.");
                }

                string detail = string.IsNullOrWhiteSpace(reason)
                    ? "Chủ đồ báo chưa nhận lại được đồ dù người thuê đã bấm Đã trả đồ."
                    : Cut(reason.Trim(), 1000);

                rental.Status = RentalStatus.Disputed;
                rental.DisputeType = "ReturnNotReceived";
                rental.DisputeReason = detail;
                rental.DisputedAt = DateTime.UtcNow;

                await _notificationService.AddAsync(rental.RenterId, NotificationType.System,
                    "Chủ đồ báo chưa nhận được đồ trả",
                    $"Đơn #{rental.Id} '{rental.Item.ItemName}': {detail}. Tiền cọc đang được khóa trong Ví tạm giữ để Quản trị viên xác minh.");

                await _unitOfWork.SaveChangesAsync();
                return true;
            });

        // =========================
        // GIA HẠN THUÊ (EXTEND RENTAL)
        // =========================
        public Task<bool> RequestExtensionAsync(int rentalId, string renterId, DateTime newEndDate) =>
            RunSeriallyAsync(async () =>
            {
                var rental = await GetRentalWithItemAsync(rentalId);
                if (rental == null) return false;
                if (rental.RenterId != renterId) throw new UnauthorizedAccessException();

                if (rental.Status != RentalStatus.Rented)
                {
                    throw new InvalidOperationException("Chỉ xin gia hạn được khi đơn đang thuê và chưa quá hạn.");
                }

                var now = DateTime.UtcNow;
                var todayVn = VietnamToday(now);
                var targetEnd = newEndDate.Date;

                if (todayVn > rental.EndDate.Date)
                {
                    throw new InvalidOperationException("Đơn đã quá ngày trả, không thể xin gia hạn. Vui lòng trả đồ sớm nhất để tránh tăng phí trễ hạn.");
                }

                if (rental.PendingExtensionEndDate != null)
                {
                    throw new InvalidOperationException("Bạn đang có một yêu cầu gia hạn chờ chủ đồ duyệt.");
                }

                if (targetEnd <= rental.EndDate.Date)
                {
                    throw new InvalidOperationException("Ngày trả mới phải sau ngày trả hiện tại.");
                }

                var settings = await _settingService.GetAsync();
                int totalDays = (targetEnd - rental.StartDate.Date).Days + 1;

                if (totalDays > settings.MaxRentalDays)
                {
                    throw new InvalidOperationException($"Tổng thời gian thuê (gồm cả gia hạn) tối đa {settings.MaxRentalDays} ngày.");
                }

                // Kiểm tra lịch gia hạn không trùng đơn Approved / WaitingForPickup / Rented / Overdue nào khác
                var extStart = rental.EndDate.Date.AddDays(1);
                bool hasConflict = await _unitOfWork.Rentals
                    .BuildQuery(r =>
                        r.Id != rentalId &&
                        r.ItemId == rental.ItemId &&
                        (r.Status == RentalStatus.Approved ||
                         r.Status == RentalStatus.WaitingForPickup ||
                         r.Status == RentalStatus.Rented ||
                         r.Status == RentalStatus.Overdue) &&
                        extStart <= r.EndDate &&
                        targetEnd >= r.StartDate)
                    .AnyAsync();

                if (hasConflict)
                {
                    throw new InvalidOperationException("Khoảng ngày gia hạn bị trùng lịch của người thuê tiếp theo.");
                }

                int extraDays = (targetEnd - rental.EndDate.Date).Days;
                decimal extraAmount = Math.Round(extraDays * rental.PricePerDay * (100 - rental.DiscountPercent) / 100m, 0);

                if (await _walletService.GetAvailableBalanceAsync(renterId) < extraAmount)
                {
                    throw new InvalidOperationException(
                        $"Số dư ví không đủ {NotificationService.Money(extraAmount)} để tạm giữ phí gia hạn {extraDays} ngày.");
                }

                await AddWalletEntryAsync(
                    renterId,
                    -extraAmount,
                    WalletTransactionType.RentalPayment,
                    rental.Id,
                    $"Tạm giữ phí gia hạn đơn #{rental.Id} ({extraDays} ngày đến {targetEnd:dd/MM/yyyy})");

                rental.PendingExtensionEndDate = targetEnd;
                rental.PendingExtensionAmount = extraAmount;
                rental.PendingExtensionRequestedAt = now;

                await _notificationService.AddAsync(rental.Item.OwnerId, NotificationType.RentalRequest,
                    "Yêu cầu gia hạn thuê",
                    $"Đơn #{rental.Id} '{rental.Item.ItemName}': người thuê muốn gia hạn thêm {extraDays} ngày (đến {targetEnd:dd/MM/yyyy}, +{NotificationService.Money(extraAmount)} đã tạm giữ trong ví). Vào Đơn thuê để duyệt hoặc từ chối.");

                await _unitOfWork.SaveChangesAsync();
                return true;
            });

        public Task<bool> ApproveExtensionAsync(int rentalId, string ownerId) =>
            RunSeriallyAsync(async () =>
            {
                var rental = await GetRentalWithItemAsync(rentalId);
                if (rental == null) return false;
                if (rental.Item.OwnerId != ownerId) throw new UnauthorizedAccessException();

                if (rental.Status != RentalStatus.Rented || rental.PendingExtensionEndDate == null)
                {
                    throw new InvalidOperationException("Đơn này không có yêu cầu gia hạn đang chờ duyệt.");
                }

                var targetEnd = rental.PendingExtensionEndDate.Value.Date;
                var extStart = rental.EndDate.Date.AddDays(1);

                bool hasConflict = await _unitOfWork.Rentals
                    .BuildQuery(r =>
                        r.Id != rentalId &&
                        r.ItemId == rental.ItemId &&
                        (r.Status == RentalStatus.Approved ||
                         r.Status == RentalStatus.WaitingForPickup ||
                         r.Status == RentalStatus.Rented ||
                         r.Status == RentalStatus.Overdue) &&
                        extStart <= r.EndDate &&
                        targetEnd >= r.StartDate)
                    .AnyAsync();

                if (hasConflict)
                {
                    throw new InvalidOperationException("Khoảng ngày gia hạn đã bị trùng lịch thuê khác, vui lòng từ chối để hoàn tiền cho người thuê.");
                }

                decimal approvedAmount = rental.PendingExtensionAmount;
                rental.EndDate = targetEnd;
                rental.TotalPrice += approvedAmount;
                rental.PendingExtensionEndDate = null;
                rental.PendingExtensionAmount = 0;
                rental.PendingExtensionRequestedAt = null;

                await AddPaymentAsync(rental.Id, approvedAmount, PaymentType.RentalFee);

                await _notificationService.AddAsync(rental.RenterId, NotificationType.RentalApproved,
                    "Đã duyệt gia hạn thuê",
                    $"Đơn #{rental.Id} '{rental.Item.ItemName}': chủ đồ đã đồng ý gia hạn. Hạn trả mới của bạn là {targetEnd:dd/MM/yyyy}.");

                await _unitOfWork.SaveChangesAsync();
                return true;
            });

        public Task<bool> RejectExtensionAsync(int rentalId, string userId) =>
            RunSeriallyAsync(async () =>
            {
                var rental = await GetRentalWithItemAsync(rentalId);
                if (rental == null) return false;

                bool isOwner = rental.Item.OwnerId == userId;
                bool isRenter = rental.RenterId == userId;
                if (!isOwner && !isRenter) throw new UnauthorizedAccessException();

                if (rental.PendingExtensionEndDate == null || rental.PendingExtensionAmount <= 0)
                {
                    throw new InvalidOperationException("Đơn này không có yêu cầu gia hạn đang chờ.");
                }

                decimal refund = rental.PendingExtensionAmount;
                var requestedEnd = rental.PendingExtensionEndDate.Value;

                rental.PendingExtensionEndDate = null;
                rental.PendingExtensionAmount = 0;
                rental.PendingExtensionRequestedAt = null;

                await AddWalletEntryAsync(
                    rental.RenterId,
                    refund,
                    WalletTransactionType.Refund,
                    rental.Id,
                    isOwner
                        ? $"Hoàn phí gia hạn đơn #{rental.Id} (chủ đồ từ chối)"
                        : $"Hoàn phí gia hạn đơn #{rental.Id} (người thuê hủy yêu cầu)");

                if (isOwner)
                {
                    await _notificationService.AddAsync(rental.RenterId, NotificationType.RentalRejected,
                        "Từ chối gia hạn thuê",
                        $"Đơn #{rental.Id} '{rental.Item.ItemName}': chủ đồ không đồng ý gia hạn đến {requestedEnd:dd/MM/yyyy}. Đã hoàn {NotificationService.Money(refund)} vào ví của bạn.");
                }
                else
                {
                    await _notificationService.AddAsync(rental.Item.OwnerId, NotificationType.System,
                        "Người thuê đã hủy yêu cầu gia hạn",
                        $"Đơn #{rental.Id} '{rental.Item.ItemName}': người thuê đã rút yêu cầu gia hạn đến {requestedEnd:dd/MM/yyyy}.");
                }

                await _unitOfWork.SaveChangesAsync();
                return true;
            });

        // =========================
        // NGƯỜI THUÊ HỦY DO CHỦ ĐỒ CHẬM GIAO (> 24H SAU STARTDATE)
        // =========================
        public Task<bool> CancelOwnerDelayedAsync(int rentalId, string renterId) =>
            RunSeriallyAsync(async () =>
            {
                var rental = await GetRentalWithItemAsync(rentalId);
                if (rental == null) return false;
                if (rental.RenterId != renterId) throw new UnauthorizedAccessException();

                if (rental.Status != RentalStatus.WaitingForPickup)
                {
                    throw new InvalidOperationException("Chỉ hủy do chậm giao được khi đơn đã thanh toán và đang chờ giao.");
                }

                if (!string.IsNullOrWhiteSpace(rental.ShippingOrderCode))
                {
                    throw new InvalidOperationException("Chủ đồ đã tạo vận đơn giao hàng GHN, không thể hủy theo lý do chậm giao.");
                }

                var hasAnyHandoverReport = await _unitOfWork.ConditionReports
                    .BuildQuery(c => c.RentalId == rentalId &&
                        (c.ReportType == ConditionReportType.BeforeRental || c.ReportType == ConditionReportType.RenterReceived))
                    .AnyAsync();

                if (hasAnyHandoverReport)
                {
                    throw new InvalidOperationException("Đơn đã có biên bản giao nhận, không thể hủy theo lý do chậm giao.");
                }

                // Quá 24h kể từ ngày bắt đầu thuê (theo giờ VN)
                var deadlineUtc = rental.StartDate.Date.AddDays(1).AddHours(-7);
                if (DateTime.UtcNow < deadlineUtc)
                {
                    throw new InvalidOperationException("Chưa quá 24 giờ kể từ ngày bắt đầu thuê để hủy do chủ đồ chậm giao.");
                }

                decimal refundTotal = rental.TotalPrice + rental.DepositAmount + rental.ShippingFee.GetValueOrDefault(0m);

                await AddWalletEntryAsync(
                    rental.RenterId,
                    refundTotal,
                    WalletTransactionType.Refund,
                    rental.Id,
                    $"Hoàn 100% đơn #{rental.Id} do chủ đồ chậm giao quá 24 giờ");

                rental.Status = RentalStatus.Cancelled;
                rental.CancelReason = "Người thuê hủy do chủ đồ chậm giao quá 24 giờ sau ngày bắt đầu thuê.";

                var owner = await _userManager.FindByIdAsync(rental.Item.OwnerId);
                bool autoSuspended = false;

                if (owner != null)
                {
                    owner.OwnerFaultCancelCount++;
                    await _userManager.UpdateAsync(owner);

                    if (owner.OwnerFaultCancelCount >= 3 && rental.Item.Status != ItemStatus.Unavailable)
                    {
                        rental.Item.Status = ItemStatus.Unavailable;
                        autoSuspended = true;

                        await _auditLogService.RecordAsync(
                            "AutoSuspendItemOwnerFault",
                            "Item",
                            rental.ItemId.ToString(),
                            $"Tự động tạm ẩn đồ '{rental.Item.ItemName}' vì chủ đồ đạt {owner.OwnerFaultCancelCount} lần lỗi bom/chậm giao đơn (đơn #{rental.Id}).",
                            "system",
                            owner.Id);
                    }
                }

                await _notificationService.AddAsync(rental.Item.OwnerId, NotificationType.System,
                    "Đơn bị hủy do chậm giao hàng",
                    $"Đơn #{rental.Id} '{rental.Item.ItemName}': người thuê đã hủy do quá 24h sau ngày bắt đầu chưa giao hàng. Tiền đã hoàn 100% cho người thuê." +
                    (autoSuspended ? " Do vi phạm chậm/bom đơn từ 3 lần trở lên, món đồ đã tự động chuyển sang Tạm ngưng." : ""));

                await _unitOfWork.SaveChangesAsync();
                return true;
            });

        // =========================
        // COMPLETE / BỒI THƯỜNG / KHIẾU NẠI
        // =========================

        // Chủ đồ: không trừ cọc thì hoàn tất ngay; có trừ cọc thì chờ người thuê đồng ý hoặc khiếu nại.
        // Chủ đồ quá 3 ngày không kiểm tra: người thuê được tự hoàn tất và nhận đủ cọc.
        // Người thuê quá 2 ngày không phản hồi bồi thường: chủ đồ được chốt mức đã đề nghị.
        public Task<bool> CompleteAsync(int rentalId, string userId, decimal damageAmount, string? damageNote) =>
            RunSeriallyAsync(() => CompleteCoreAsync(rentalId, userId, damageAmount, damageNote));

        private async Task<bool> CompleteCoreAsync(
            int rentalId,
            string userId,
            decimal damageAmount,
            string? damageNote)
        {
            var rental = await GetRentalWithItemAsync(rentalId);

            if (rental == null)
            {
                return false;
            }

            bool isOwner = rental.Item.OwnerId == userId;
            bool isRenter = rental.RenterId == userId;

            if (!isOwner && !isRenter)
            {
                throw new UnauthorizedAccessException();
            }

            var now = DateTime.UtcNow;
            var settings = await _settingService.GetAsync();

            if (isRenter)
            {
                if (rental.Status != RentalStatus.Returned)
                {
                    throw new InvalidOperationException(
                        "Chỉ yêu cầu hoàn tất/giải quyết được khi đã trả đồ mà chủ đồ chưa xử lý.");
                }

                // Tách rõ GHN vs Meetup để chống bấm "Đã trả đồ" khống lừa lấy cọc sau 3 ngày
                if (EffectiveReturnMethod(rental) == DeliveryMethod.Ghn)
                {
                    await SyncReturnTrackingInternalAsync(rental);

                    var deliveredAnchor = rental.ReturnDeliveredAt ?? rental.OwnerConfirmedReturnAt;
                    if (deliveredAnchor == null)
                    {
                        throw new InvalidOperationException(
                            "GHN chưa xác nhận đã giao kiện hàng trả tới tay chủ đồ. Đồng hồ kiểm tra chỉ bắt đầu khi chủ đồ thực sự nhận được hàng.");
                    }

                    var deadline = deliveredAnchor.Value.AddDays(settings.OwnerInspectionDays);
                    if (now < deadline)
                    {
                        throw new InvalidOperationException(
                            $"Chủ đồ có {settings.OwnerInspectionDays} ngày kiểm tra kể từ khi nhận lại hàng GHN. Bạn tự hoàn tất được sau {deadline.ToLocalTime():dd/MM HH:mm}.");
                    }

                    await SettleAsync(rental, 0,
                        $"Chủ đồ không kiểm tra sau {settings.OwnerInspectionDays} ngày kể từ khi GHN giao trả thành công nên đơn tự hoàn tất.");
                    return true;
                }
                else
                {
                    // Trả trực tiếp (Meetup): nếu chủ đồ CHƯA bấm xác nhận đã nhận lại đồ, TUYỆT ĐỐI không tự nhả cọc → chuyển Disputed cho Admin xác minh!
                    if (rental.OwnerConfirmedReturnAt == null)
                    {
                        var silentDeadline = (rental.ReturnedAt ?? now).AddDays(settings.OwnerInspectionDays);
                        if (now < silentDeadline)
                        {
                            throw new InvalidOperationException(
                                $"Đang chờ chủ đồ xác nhận đã nhận lại đồ trực tiếp (tối đa {settings.OwnerInspectionDays} ngày, đến {silentDeadline.ToLocalTime():dd/MM HH:mm}).");
                        }

                        rental.Status = RentalStatus.Disputed;
                        rental.DisputeType = "SilentOwnerReturn";
                        rental.DisputedAt = now;
                        rental.DisputeReason =
                            $"Người thuê báo đã bàn giao trả đồ trực tiếp nhưng chủ đồ không xác nhận nhận lại sau {settings.OwnerInspectionDays} ngày. Cần Quản trị viên xác minh trước khi giải ngân cọc.";

                        await _notificationService.AddAsync(rental.Item.OwnerId, NotificationType.System,
                            "Đơn chuyển Tranh chấp do quá hạn xác nhận trả đồ",
                            $"Đơn #{rental.Id} '{rental.Item.ItemName}': quá {settings.OwnerInspectionDays} ngày bạn chưa xác nhận nhận lại đồ. Quản trị viên sẽ liên hệ xác minh.");

                        await _notificationService.AddAsync(rental.RenterId, NotificationType.System,
                            "Đã chuyển Quản trị viên xác minh trả đồ",
                            $"Đơn #{rental.Id} '{rental.Item.ItemName}': do trả trực tiếp chưa có xác nhận nhận lại từ chủ đồ, hệ thống đã chuyển sang Tranh chấp để Quản trị viên xác minh an toàn.");

                        await _unitOfWork.SaveChangesAsync();
                        return true;
                    }

                    var meetupDeadline = rental.OwnerConfirmedReturnAt.Value.AddDays(settings.OwnerInspectionDays);
                    if (now < meetupDeadline)
                    {
                        throw new InvalidOperationException(
                            $"Chủ đồ đã nhận lại đồ và có {settings.OwnerInspectionDays} ngày kiểm tra. Bạn tự hoàn tất được sau {meetupDeadline.ToLocalTime():dd/MM HH:mm}.");
                    }

                    await SettleAsync(rental, 0,
                        $"Chủ đồ đã xác nhận nhận lại đồ nhưng không hoàn tất kiểm tra trong {settings.OwnerInspectionDays} ngày nên đơn tự hoàn tất.");
                    return true;
                }
            }

            if (rental.Status == RentalStatus.DamageClaimed)
            {
                var deadline = (rental.DamageClaimedAt ?? now).AddDays(settings.RenterResponseDays);

                if (now < deadline)
                {
                    throw new InvalidOperationException(
                        $"Đang chờ người thuê phản hồi yêu cầu bồi thường (đến {deadline.ToLocalTime():dd/MM HH:mm}).");
                }

                await SettleAsync(rental, rental.DamageAmount,
                    $"Người thuê không phản hồi trong {settings.RenterResponseDays} ngày nên áp dụng mức bồi thường chủ đồ đề nghị.");

                return true;
            }

            if (rental.Status != RentalStatus.Returned)
            {
                throw new InvalidOperationException(
                    "Người thuê chưa trả đồ, chưa hoàn tất được.");
            }

            var hasAfterReport = await _unitOfWork.ConditionReports
                .BuildQuery(c =>
                    c.RentalId == rentalId &&
                    c.ReportType == ConditionReportType.AfterRental)
                .AnyAsync();

            if (!hasAfterReport)
            {
                throw new InvalidOperationException(
                    "Cần chụp ảnh lập biên bản lúc nhận lại đồ trước khi hoàn tất.");
            }

            ValidateDamage(rental, damageAmount);

            if (damageAmount == 0)
            {
                await SettleAsync(rental, 0, null);
                return true;
            }

            damageNote = damageNote?.Trim();

            if (string.IsNullOrEmpty(damageNote))
            {
                throw new InvalidOperationException(
                    "Vui lòng ghi lý do trừ cọc để người thuê biết.");
            }

            rental.Status = RentalStatus.DamageClaimed;
            rental.DamageAmount = damageAmount;
            rental.DamageNote = damageNote.Length > 1000 ? damageNote[..1000] : damageNote;
            rental.DamageClaimedAt = now;

            int responseDays = (await _settingService.GetAsync()).RenterResponseDays;

            await _notificationService.AddAsync(rental.RenterId, NotificationType.Payment,
                "Chủ đồ yêu cầu bồi thường",
                $"Đơn #{rental.Id} '{rental.Item.ItemName}': chủ đồ đề nghị trừ {NotificationService.Money(damageAmount)} tiền cọc. " +
                $"Lý do: {rental.DamageNote}. Vào Đơn thuê để đồng ý hoặc khiếu nại trong {responseDays} ngày.");

            await _unitOfWork.SaveChangesAsync();

            return true;
        }

        // Người thuê đồng ý mức bồi thường: hoàn tất, trừ cọc
        public Task<bool> AcceptDamageAsync(int rentalId, string renterId) =>
            RunSeriallyAsync(async () =>
            {
                var rental = await GetRentalWithItemAsync(rentalId);

                if (rental == null)
                {
                    return false;
                }

                if (rental.RenterId != renterId)
                {
                    throw new UnauthorizedAccessException();
                }

                if (rental.Status != RentalStatus.DamageClaimed)
                {
                    throw new InvalidOperationException("Đơn này không có yêu cầu bồi thường đang chờ.");
                }

                await SettleAsync(rental, rental.DamageAmount, "Người thuê đã đồng ý mức bồi thường.");

                return true;
            });

        // Người thuê không đồng ý: chuyển quản trị viên phân xử, tiền cọc giữ nguyên tới khi có kết luận
        public Task<bool> DisputeAsync(int rentalId, string renterId, string reason) =>
            RunSeriallyAsync(async () =>
            {
                var rental = await GetRentalWithItemAsync(rentalId);

                if (rental == null)
                {
                    return false;
                }

                if (rental.RenterId != renterId)
                {
                    throw new UnauthorizedAccessException();
                }

                if (rental.Status != RentalStatus.DamageClaimed)
                {
                    throw new InvalidOperationException("Chỉ khiếu nại được khi chủ đồ đang yêu cầu bồi thường.");
                }

                reason = reason?.Trim() ?? string.Empty;

                if (reason.Length == 0)
                {
                    throw new InvalidOperationException("Vui lòng nhập lý do khiếu nại.");
                }

                rental.Status = RentalStatus.Disputed;
                rental.DisputeType = "DamageClaim";
                rental.DisputeReason = reason.Length > 1000 ? reason[..1000] : reason;
                rental.DisputedAt = DateTime.UtcNow;

                await _notificationService.AddAsync(rental.Item.OwnerId, NotificationType.System,
                    "Người thuê khiếu nại bồi thường",
                    $"Đơn #{rental.Id} '{rental.Item.ItemName}': người thuê không đồng ý trừ cọc. Quản trị viên RentMate sẽ xem ảnh biên bản và phân xử.");

                await _unitOfWork.SaveChangesAsync();

                return true;
            });

        // Người thuê từ chối nhận hàng (giao sai món / hư hỏng sẵn) khi đang WaitingForPickup → khóa tiền tạm giữ, chuyển Disputed để Admin xác minh
        public Task<bool> RejectDeliveryAsync(int rentalId, string renterId, string reason, List<string> evidenceUrls) =>
            RunSeriallyAsync(async () =>
            {
                var rental = await GetRentalWithItemAsync(rentalId);

                if (rental == null)
                {
                    return false;
                }

                if (rental.RenterId != renterId)
                {
                    throw new UnauthorizedAccessException();
                }

                if (rental.Status != RentalStatus.WaitingForPickup)
                {
                    throw new InvalidOperationException("Chỉ từ chối nhận hàng được khi đơn đã thanh toán và bạn chưa bấm Đã nhận đồ.");
                }

                reason = reason?.Trim() ?? string.Empty;

                if (reason.Length == 0)
                {
                    throw new InvalidOperationException("Vui lòng nhập lý do từ chối nhận hàng (giao sai món, hư hỏng sẵn...).");
                }

                var hasRenterReport = await _unitOfWork.ConditionReports
                    .BuildQuery(c => c.RentalId == rentalId && c.ReportType == ConditionReportType.RenterReceived)
                    .AnyAsync();

                if (!hasRenterReport && evidenceUrls.Count == 0)
                {
                    throw new InvalidOperationException(
                        "Vui lòng chụp biên bản lúc nhận hoặc đính kèm ít nhất 1 ảnh bằng chứng mở hộp trước khi từ chối nhận hàng.");
                }

                rental.Status = RentalStatus.Disputed;
                rental.DisputeType = "DeliveryRejected";
                rental.DisputeReason = Cut(reason, 1000);
                rental.DisputedAt = DateTime.UtcNow;

                if (evidenceUrls.Count > 0)
                {
                    rental.DisputeEvidenceUrls = Cut(string.Join("\n", evidenceUrls), 2000);
                }

                await _notificationService.AddAsync(rental.Item.OwnerId, NotificationType.System,
                    "Người thuê từ chối nhận hàng",
                    $"Đơn #{rental.Id} '{rental.Item.ItemName}': người thuê từ chối nhận hàng với lý do: {rental.DisputeReason}. Tiền đang được giữ trong Ví tạm giữ để Quản trị viên xác minh.");

                await _notificationService.AddAsync(rental.RenterId, NotificationType.System,
                    "Đã ghi nhận từ chối nhận hàng",
                    $"Đơn #{rental.Id} '{rental.Item.ItemName}': đã chuyển sang Tranh chấp để Quản trị viên xác minh. Nếu lỗi từ chủ đồ, bạn sẽ được hoàn 100% tiền thuê, tiền cọc và phí ship.");

                await _unitOfWork.SaveChangesAsync();

                return true;
            });

        // Người thuê báo lỗi ẩn trong khung giờ vàng (InspectionWindowHours giờ đầu kể từ lúc nhận đồ) → chuyển Disputed
        public Task<bool> ReportHiddenDefectAsync(int rentalId, string renterId, string reason, List<string> evidenceUrls) =>
            RunSeriallyAsync(async () =>
            {
                var rental = await GetRentalWithItemAsync(rentalId);

                if (rental == null)
                {
                    return false;
                }

                if (rental.RenterId != renterId)
                {
                    throw new UnauthorizedAccessException();
                }

                if (rental.Status != RentalStatus.Rented)
                {
                    throw new InvalidOperationException("Chỉ báo lỗi ẩn được khi bạn đang trong thời gian thuê đồ.");
                }

                var settings = await _settingService.GetAsync();
                var now = DateTime.UtcNow;

                if (rental.ReceivedAt == null || now > rental.ReceivedAt.Value.AddHours(settings.InspectionWindowHours))
                {
                    throw new InvalidOperationException(
                        $"Đã quá khung giờ vàng {settings.InspectionWindowHours} giờ đầu kể từ lúc nhận đồ để báo lỗi ẩn từ trước.");
                }

                reason = reason?.Trim() ?? string.Empty;

                if (reason.Length == 0)
                {
                    throw new InvalidOperationException("Vui lòng mô tả cụ thể lỗi ẩn bên trong bạn phát hiện.");
                }

                if (evidenceUrls.Count == 0)
                {
                    throw new InvalidOperationException("Vui lòng chụp ít nhất 1 ảnh bằng chứng thể hiện lỗi ẩn bên trong món đồ.");
                }

                var elapsed = now - rental.ReceivedAt.Value;
                int elapsedMinutes = Math.Max(1, (int)Math.Round(elapsed.TotalMinutes));

                rental.Status = RentalStatus.Disputed;
                rental.DisputeType = "HiddenDefect";
                rental.DisputeReason = Cut(reason, 1000);
                rental.DisputedAt = now;
                rental.HiddenDefectReportedAt = now;
                rental.DisputeEvidenceUrls = Cut(string.Join("\n", evidenceUrls), 2000);

                await _notificationService.AddAsync(rental.Item.OwnerId, NotificationType.System,
                    "Người thuê báo lỗi ẩn trong khung giờ vàng",
                    $"Đơn #{rental.Id} '{rental.Item.ItemName}': người thuê báo lỗi ẩn sau {elapsedMinutes} phút kể từ lúc nhận (trong khung {settings.InspectionWindowHours}h). Lý do: {rental.DisputeReason}. Giao dịch đã tạm khóa để Quản trị viên xác minh.");

                await _notificationService.AddAsync(rental.RenterId, NotificationType.System,
                    "Đã ghi nhận báo lỗi ẩn",
                    $"Đơn #{rental.Id} '{rental.Item.ItemName}': đã ghi nhận mốc báo lỗi lúc {now.AddHours(7):HH:mm dd/MM} và đóng băng giao dịch. Quản trị viên sẽ xem bằng chứng và phân xử công bằng.");

                await _unitOfWork.SaveChangesAsync();

                return true;
            });

        // Quản trị viên phân xử xác nhận lỗi chủ đồ (giao sai / hỏng sẵn / lỗi ẩn): hủy đơn, hoàn 100% tiền thuê + cọc (+ phí ship nếu có) cho người thuê
        public Task ResolveDisputeRefundRenterAsync(int rentalId, string? note, string adminId, string ipAddress) =>
            RunSeriallyAsync(async () =>
            {
                var rental = await GetRentalWithItemAsync(rentalId)
                    ?? throw new InvalidOperationException("Đơn thuê không tồn tại.");

                if (rental.Status != RentalStatus.Disputed)
                {
                    throw new InvalidOperationException("Đơn này không ở trạng thái tranh chấp (có thể đã được người khác xử lý).");
                }

                note = note?.Trim();

                if (string.IsNullOrEmpty(note))
                {
                    throw new InvalidOperationException("Vui lòng ghi kết luận xác minh để hai bên biết lý do.");
                }

                decimal shippingRefund = rental.ShippingFee.GetValueOrDefault(0m);
                decimal totalRefund = rental.TotalPrice + rental.DepositAmount + shippingRefund;

                rental.Status = RentalStatus.Cancelled;
                rental.ResolutionNote = Cut(note, 1000);
                rental.CancelReason = Cut($"Quản trị viên xác nhận lỗi chủ đồ: {note}", 500);

                if (rental.Item.Status == ItemStatus.Rented)
                {
                    rental.Item.Status = ItemStatus.Available;
                }

                await AddWalletEntryAsync(
                    rental.RenterId,
                    totalRefund,
                    WalletTransactionType.Refund,
                    rental.Id,
                    shippingRefund > 0
                        ? $"Hoàn 100% tiền thuê + cọc + phí ship đơn #{rental.Id} (xác nhận lỗi chủ đồ)"
                        : $"Hoàn 100% tiền thuê + cọc đơn #{rental.Id} (xác nhận lỗi chủ đồ)");

                // Tăng bộ đếm lỗi phía chủ đồ để theo dõi uy tín
                var owner = await _userManager.FindByIdAsync(rental.Item.OwnerId);
                if (owner != null)
                {
                    owner.OwnerFaultCancelCount++;
                    await _userManager.UpdateAsync(owner);
                }

                await _auditLogService.RecordAsync(
                    "ResolveDisputeRefundRenter",
                    "Rental",
                    rental.Id.ToString(),
                    $"Phân xử lỗi chủ đồ đơn #{rental.Id}: hoàn 100% ({NotificationService.Money(totalRefund)}) cho người thuê. Kết luận: {rental.ResolutionNote}",
                    ipAddress,
                    adminId);

                await _notificationService.AddAsync(rental.RenterId, NotificationType.Payment,
                    "Đã hoàn 100% tiền đơn tranh chấp",
                    $"Đơn #{rental.Id} '{rental.Item.ItemName}': Quản trị viên xác nhận lỗi từ chủ đồ và đã hoàn {NotificationService.Money(totalRefund)} vào ví của bạn. Kết luận: {rental.ResolutionNote}");

                await _notificationService.AddAsync(rental.Item.OwnerId, NotificationType.System,
                    "Kết luận tranh chấp: hoàn tiền cho người thuê",
                    $"Đơn #{rental.Id} '{rental.Item.ItemName}': Quản trị viên xác nhận sự cố giao sai/lỗi có sẵn và hoàn 100% tiền cho người thuê. Kết luận: {rental.ResolutionNote}");

                await _unitOfWork.SaveChangesAsync();

                return true;
            });

        // Quản trị viên phân xử khiếu nại: chốt mức thiệt hại thực tế (được phép lớn hơn tiền cọc; phần vượt cọc cộng vào UnpaidPenaltyAmount của người thuê)
        public Task ResolveDisputeAsync(int rentalId, decimal damageAmount, string? note, string adminId, string ipAddress) =>
            RunSeriallyAsync(async () =>
            {
                var rental = await GetRentalWithItemAsync(rentalId)
                    ?? throw new InvalidOperationException("Đơn thuê không tồn tại.");

                if (rental.Status != RentalStatus.Disputed)
                {
                    throw new InvalidOperationException("Đơn này không ở trạng thái khiếu nại (có thể đã được người khác xử lý).");
                }

                if (damageAmount < 0 || damageAmount > 500_000_000m)
                {
                    throw new InvalidOperationException("Số tiền bồi thường không hợp lệ (từ 0 đến 500.000.000 đ).");
                }

                note = note?.Trim();

                if (string.IsNullOrEmpty(note))
                {
                    throw new InvalidOperationException("Vui lòng ghi kết luận để hai bên biết lý do.");
                }

                rental.ResolutionNote = note.Length > 1000 ? note[..1000] : note;

                await _auditLogService.RecordAsync("ResolveDispute", "Rental", rental.Id.ToString(),
                    $"Phân xử khiếu nại đơn #{rental.Id}: chốt thiệt hại {NotificationService.Money(damageAmount)} / cọc {NotificationService.Money(rental.DepositAmount)} (chủ đồ đề nghị {NotificationService.Money(rental.DamageAmount)}). Kết luận: {rental.ResolutionNote}",
                    ipAddress, adminId);

                await SettleAsync(rental, damageAmount, $"Quản trị viên đã phân xử: {rental.ResolutionNote}", allowExceedDeposit: true);

                return true;
            });

        // =========================
        // VÍ TẠM GIỮ (ESCROW) & XỬ LÝ MÂU THUẪN PHẠT CỌC (Admin + Manager)
        // =========================
        public async Task<EscrowListViewModel> SearchEscrowAsync(string? filter, string? searchTerm, int page = 1)
        {
            var heldRentals = await _unitOfWork.Rentals
                .BuildQuery(r =>
                    r.Status == RentalStatus.WaitingForPickup ||
                    r.Status == RentalStatus.Rented ||
                    r.Status == RentalStatus.Returned ||
                    r.Status == RentalStatus.Overdue ||
                    r.Status == RentalStatus.DamageClaimed ||
                    r.Status == RentalStatus.Disputed)
                .Select(r => new EscrowItemViewModel
                {
                    RentalId = r.Id,
                    ItemName = r.Item.ItemName,
                    RenterName = r.Renter.FullName,
                    OwnerName = r.Item.Owner.FullName,
                    TotalPrice = r.TotalPrice,
                    DepositAmount = r.DepositAmount,
                    ShippingFee = r.ShippingFee ?? 0m,
                    PendingExtensionAmount = r.PendingExtensionAmount,
                    Status = r.Status,
                    DamageAmount = r.DamageAmount,
                    DamageNote = r.DamageNote,
                    DisputeReason = r.DisputeReason,
                    DisputeType = r.DisputeType,
                    HasSuspectedSwap = r.ConditionReports.Any(c => c.SuspectedSwap),
                    ResolutionNote = r.ResolutionNote,
                    UpdatedAt = r.DisputedAt ?? r.DamageClaimedAt ?? r.ReturnedAt ?? r.ReceivedAt ?? r.RequestedAt
                })
                .ToListAsync();

            decimal totalRentalHeld = heldRentals.Sum(x => x.TotalPrice);
            decimal totalDepositHeld = heldRentals.Sum(x => x.DepositAmount);
            int conflictCount = heldRentals.Count(x => x.HasConflict);

            IEnumerable<EscrowItemViewModel> query = heldRentals;

            if (filter == "conflict")
            {
                query = query.Where(x => x.HasConflict);
            }

            if (!string.IsNullOrWhiteSpace(searchTerm))
            {
                string kw = searchTerm.Trim();
                query = query.Where(x =>
                    $"#{x.RentalId}".Contains(kw, StringComparison.OrdinalIgnoreCase) ||
                    x.RentalId.ToString().Contains(kw) ||
                    x.ItemName.Contains(kw, StringComparison.OrdinalIgnoreCase) ||
                    x.RenterName.Contains(kw, StringComparison.OrdinalIgnoreCase) ||
                    x.OwnerName.Contains(kw, StringComparison.OrdinalIgnoreCase));
            }

            var ordered = query
                .OrderBy(x => x.Status == RentalStatus.Disputed ? 0 : x.Status == RentalStatus.DamageClaimed ? 1 : 2)
                .ThenByDescending(x => x.UpdatedAt)
                .ToList();

            const int pageSize = 10;
            int totalCount = ordered.Count;
            int totalPages = Math.Max(1, (totalCount + pageSize - 1) / pageSize);
            page = Math.Clamp(page, 1, totalPages);

            return new EscrowListViewModel
            {
                TotalRentalHeld = totalRentalHeld,
                TotalDepositHeld = totalDepositHeld,
                TotalHeldAmount = totalRentalHeld + totalDepositHeld,
                HeldRentalCount = heldRentals.Count,
                ConflictCount = conflictCount,
                Filter = filter,
                SearchTerm = searchTerm,
                Page = page,
                PageSize = pageSize,
                TotalCount = totalCount,
                Items = ordered.Skip((page - 1) * pageSize).Take(pageSize).ToList()
            };
        }

        // Chấp nhận mức phạt cọc chủ đồ yêu cầu: trừ cọc theo yêu cầu và tự động hoàn phần còn lại cho khách
        public Task ApprovePenaltyAsync(int rentalId, string? note, string actorUserId, string ipAddress) =>
            RunSeriallyAsync(async () =>
            {
                var rental = await GetRentalWithItemAsync(rentalId)
                    ?? throw new InvalidOperationException("Đơn thuê không tồn tại.");

                if (rental.Status != RentalStatus.Disputed && rental.Status != RentalStatus.DamageClaimed)
                {
                    throw new InvalidOperationException("Đơn này hiện không có yêu cầu xử phạt cọc cần duyệt.");
                }

                if (rental.DamageAmount <= 0)
                {
                    throw new InvalidOperationException("Đơn này không có số tiền phạt cọc hợp lệ.");
                }

                ValidateDamage(rental, rental.DamageAmount);

                string resolution = string.IsNullOrWhiteSpace(note)
                    ? "Quản trị viên đã chấp nhận mức phạt cọc chủ đồ yêu cầu."
                    : note.Trim();

                rental.ResolutionNote = resolution.Length > 1000 ? resolution[..1000] : resolution;

                await _auditLogService.RecordAsync(
                    "ApprovePenalty",
                    "Rental",
                    rental.Id.ToString(),
                    $"Chấp nhận phạt cọc đơn #{rental.Id}: trừ {NotificationService.Money(rental.DamageAmount)} / cọc {NotificationService.Money(rental.DepositAmount)}. Ghi chú: {rental.ResolutionNote}",
                    ipAddress,
                    actorUserId);

                await SettleAsync(rental, rental.DamageAmount, rental.ResolutionNote);

                return true;
            });

        // Yêu cầu chủ đồ deal lại mức phạt: giữ nguyên tiền ở ví tạm giữ, không hoàn cho bên nào cho tới khi được duyệt
        public Task RequestRenegotiatePenaltyAsync(int rentalId, string reason, string actorUserId, string ipAddress) =>
            RunSeriallyAsync(async () =>
            {
                var rental = await GetRentalWithItemAsync(rentalId)
                    ?? throw new InvalidOperationException("Đơn thuê không tồn tại.");

                if (rental.Status != RentalStatus.Disputed && rental.Status != RentalStatus.DamageClaimed)
                {
                    throw new InvalidOperationException("Đơn này hiện không có yêu cầu xử phạt cọc cần xử lý.");
                }

                reason = reason?.Trim() ?? string.Empty;

                if (string.IsNullOrWhiteSpace(reason))
                {
                    throw new ArgumentException("Vui lòng nhập lý do gửi cho chủ đồ để yêu cầu điều chỉnh mức phạt.");
                }

                if (reason.Length > 1000)
                {
                    reason = reason[..1000];
                }

                decimal previousDamage = rental.DamageAmount;

                // Trả về trạng thái Returned để chủ đồ gửi lại mức phạt hợp lý hơn; làm mới ReturnedAt để tiền vẫn giữ ở ví tạm giữ
                rental.Status = RentalStatus.Returned;
                rental.ReturnedAt = DateTime.UtcNow;
                rental.ResolutionNote = reason;
                rental.DisputeReason = null;
                rental.DisputedAt = null;

                await _notificationService.AddAsync(
                    rental.Item.OwnerId,
                    NotificationType.System,
                    "Yêu cầu điều chỉnh mức phạt cọc",
                    $"Đơn #{rental.Id} '{rental.Item.ItemName}': quản trị viên đánh giá mức phạt {NotificationService.Money(previousDamage)} chưa hợp lý. Lý do: {reason}. Tiền cọc vẫn đang được tạm giữ; vui lòng thương lượng và gửi lại mức phạt phù hợp.");

                await _notificationService.AddAsync(
                    rental.RenterId,
                    NotificationType.System,
                    "Đang yêu cầu chủ đồ điều chỉnh mức phạt",
                    $"Đơn #{rental.Id} '{rental.Item.ItemName}': quản trị viên đã yêu cầu chủ đồ xem xét lại mức phạt {NotificationService.Money(previousDamage)}. Tiền cọc của bạn vẫn đang được giữ an toàn trong ví tạm giữ.");

                await _auditLogService.RecordAsync(
                    "RequestRenegotiatePenalty",
                    "Rental",
                    rental.Id.ToString(),
                    $"Yêu cầu chủ đồ deal lại mức phạt đơn #{rental.Id} (mức cũ {NotificationService.Money(previousDamage)}). Lý do: {reason}",
                    ipAddress,
                    actorUserId);

                await _unitOfWork.SaveChangesAsync();

                return true;
            });

        private static void ValidateDamage(Rental rental, decimal damageAmount)
        {
            if (damageAmount < 0 || damageAmount > rental.DepositAmount)
            {
                throw new InvalidOperationException(
                    $"Tiền bồi thường từ 0 đến {NotificationService.Money(rental.DepositAmount)} (không vượt tiền cọc).");
            }
        }

        // Chốt đơn toàn diện:
        // - Hoàn lại phí gia hạn đang chờ (nếu chưa được duyệt)
        // - Tính trả sớm (hoàn EarlyReturnRefundPercent% ngày chưa dùng, chống lách giảm giá dài ngày) hoặc phí trễ hạn (LateFeePercent%/ngày theo EffectiveReturnDate)
        // - Khấu trừ DamageAmount + LateFee + ReturnShippingFee từ cọc; phần vượt cọc ghi vào UnpaidPenaltyAmount của người thuê
        // - Hoàn phí ship chiều đi cho chủ đồ (vì chủ đồ là bên gửi hàng GHN)
        private async Task SettleAsync(Rental rental, decimal damageAmount, string? extraNote, bool allowExceedDeposit = false)
        {
            var now = DateTime.UtcNow;
            var settings = await _settingService.GetAsync();

            // 1. Hoàn phí gia hạn đang treo (nếu có) trước khi chốt đơn
            if (rental.PendingExtensionAmount > 0)
            {
                decimal extRefund = rental.PendingExtensionAmount;
                rental.PendingExtensionAmount = 0;
                rental.PendingExtensionEndDate = null;
                rental.PendingExtensionRequestedAt = null;

                await AddWalletEntryAsync(
                    rental.RenterId,
                    extRefund,
                    WalletTransactionType.Refund,
                    rental.Id,
                    $"Hoàn phí gia hạn chưa duyệt đơn #{rental.Id}");
            }

            // 2. Xác định ngày trả thực tế (EffectiveReturnDate, giờ VN):
            // - GHN trả về: lấy mốc shipper lấy hàng (ReturnPickedAt) để khách không chịu thời gian vận chuyển
            // - Meetup: lấy mốc bàn giao thực tế (ReturnedAt)
            bool isReturnGhn = EffectiveReturnMethod(rental) == DeliveryMethod.Ghn;
            var returnUtc = isReturnGhn
                ? (rental.ReturnPickedAt ?? rental.ReturnShippingCreatedAt ?? rental.ReturnedAt ?? now)
                : (rental.ReturnedAt ?? rental.OwnerConfirmedReturnAt ?? now);
            var effectiveReturnDate = VietnamToday(returnUtc);

            // 3. Tính phí trả trễ (LateFee) hoặc hoàn tiền trả sớm (EarlyReturnRefund)
            int lateDays = 0;
            decimal lateFee = 0m;
            decimal earlyReturnRefund = 0m;

            if (effectiveReturnDate > rental.EndDate.Date)
            {
                lateDays = (effectiveReturnDate - rental.EndDate.Date).Days;
                lateFee = Math.Round(lateDays * rental.PricePerDay * (settings.LateFeePercent / 100m), 0);
            }
            else if (effectiveReturnDate < rental.EndDate.Date && rental.ReceivedAt != null)
            {
                int usedDays = Math.Max(1, (effectiveReturnDate - rental.StartDate.Date).Days + 1);
                // Chống lách luật đặt dài ngày hưởng chiết khấu rồi trả sớm:
                // nếu số ngày thực dùng < DiscountMinDays thì tính lại những ngày đã dùng theo PricePerDay gốc
                bool keepsDiscount = rental.DiscountPercent > 0 && usedDays >= rental.Item.DiscountMinDays;
                decimal effectiveUsedRent = keepsDiscount
                    ? Math.Round(usedDays * rental.PricePerDay * (100 - rental.DiscountPercent) / 100m, 0)
                    : usedDays * rental.PricePerDay;

                decimal unusedAmount = Math.Max(0m, rental.TotalPrice - effectiveUsedRent);
                if (unusedAmount > 0)
                {
                    earlyReturnRefund = Math.Round(unusedAmount * (settings.EarlyReturnRefundPercent / 100m), 0);
                }
            }

            rental.LateDays = lateDays;
            rental.LateFee = lateFee;
            rental.EarlyReturnRefund = earlyReturnRefund;
            rental.Status = RentalStatus.Completed;
            rental.CompletedAt = now;
            rental.DamageAmount = damageAmount;

            // Chỉ trả về "Còn trống" khi đồ đang ở trạng thái "Đang cho thuê"
            if (rental.Item.Status == ItemStatus.Rented)
            {
                rental.Item.Status = ItemStatus.Available;
            }

            // 4. Phân bổ khấu trừ từ tiền cọc: ReturnShippingFee → LateFee → DamageAmount
            decimal returnShipFee = isReturnGhn ? rental.ReturnShippingFee.GetValueOrDefault(0m) : 0m;
            decimal totalDeductionNeeded = damageAmount + lateFee + returnShipFee;

            decimal depositUsed = Math.Min(rental.DepositAmount, totalDeductionNeeded);
            decimal depositRefund = rental.DepositAmount - depositUsed;
            decimal exceedDeposit = allowExceedDeposit || lateFee > 0 || returnShipFee > 0
                ? Math.Max(0m, totalDeductionNeeded - rental.DepositAmount)
                : 0m;

            rental.ExceedDepositPenalty = exceedDeposit;

            decimal shipCovered = Math.Min(depositUsed, returnShipFee);
            decimal ownerPool = depositUsed - shipCovered;
            decimal lateFeeCovered = Math.Min(ownerPool, lateFee);
            decimal damageCovered = Math.Max(0m, ownerPool - lateFeeCovered);

            // 5. Ghi sổ ví cho Chủ đồ: tiền thuê ròng (trừ phần hoàn trả sớm + phí nền tảng), phí trễ hạn, bồi thường, hoàn phí ship đi
            decimal netRentTotal = Math.Max(0m, rental.TotalPrice - earlyReturnRefund);
            decimal ownerIncome = OwnerIncome(netRentTotal, rental.PlatformFeeRate);

            if (ownerIncome > 0)
            {
                await AddWalletEntryAsync(
                    rental.Item.OwnerId,
                    ownerIncome,
                    WalletTransactionType.RentalIncome,
                    rental.Id,
                    earlyReturnRefund > 0
                        ? $"Tiền thuê đơn #{rental.Id} (đã trừ hoàn trả sớm {NotificationService.Money(earlyReturnRefund)} & phí {FeeText(rental.PlatformFeeRate)})"
                        : $"Tiền thuê đơn #{rental.Id} (đã trừ phí {FeeText(rental.PlatformFeeRate)})");
            }

            if (lateFeeCovered > 0)
            {
                decimal ownerLateIncome = OwnerIncome(lateFeeCovered, rental.PlatformFeeRate);
                await AddWalletEntryAsync(
                    rental.Item.OwnerId,
                    ownerLateIncome,
                    WalletTransactionType.RentalIncome,
                    rental.Id,
                    $"Phí trả trễ {lateDays} ngày đơn #{rental.Id} (đã trừ phí {FeeText(rental.PlatformFeeRate)})");
            }

            if (damageCovered > 0)
            {
                await AddWalletEntryAsync(
                    rental.Item.OwnerId,
                    damageCovered,
                    WalletTransactionType.Compensation,
                    rental.Id,
                    $"Bồi thường hư hỏng đơn #{rental.Id}");

                await AddPaymentAsync(rental.Id, damageCovered, PaymentType.Compensation);
            }

            // Phí ship chiều đi do người thuê đóng vào Escrow: hoàn trả lại cho chủ đồ (bên đã xuất kho gửi GHN)
            if (rental.DeliveryMethod == DeliveryMethod.Ghn && rental.ShippingFee.GetValueOrDefault(0m) > 0)
            {
                await AddWalletEntryAsync(
                    rental.Item.OwnerId,
                    rental.ShippingFee!.Value,
                    WalletTransactionType.Refund,
                    rental.Id,
                    $"Hoàn phí ship chiều đi đơn #{rental.Id} (chủ đồ gửi GHN)");
            }

            // 6. Ghi sổ ví cho Người thuê: hoàn cọc còn lại + hoàn trả sớm (nếu có)
            if (depositRefund > 0)
            {
                var deductionParts = new List<string>();
                if (damageAmount > 0) deductionParts.Add($"bồi thường {NotificationService.Money(damageAmount)}");
                if (lateFee > 0) deductionParts.Add($"trễ {lateDays} ngày {NotificationService.Money(lateFee)}");
                if (returnShipFee > 0) deductionParts.Add($"ship trả GHN {NotificationService.Money(returnShipFee)}");

                await AddWalletEntryAsync(
                    rental.RenterId,
                    depositRefund,
                    WalletTransactionType.DepositRefund,
                    rental.Id,
                    deductionParts.Count > 0
                        ? $"Hoàn cọc đơn #{rental.Id} (đã trừ {string.Join(", ", deductionParts)})"
                        : $"Hoàn cọc đơn #{rental.Id}");

                await AddPaymentAsync(rental.Id, depositRefund, PaymentType.DepositRefund);
            }

            if (earlyReturnRefund > 0)
            {
                await AddWalletEntryAsync(
                    rental.RenterId,
                    earlyReturnRefund,
                    WalletTransactionType.Refund,
                    rental.Id,
                    $"Hoàn {settings.EarlyReturnRefundPercent}% tiền thuê ngày chưa dùng (trả sớm đơn #{rental.Id})");
            }

            // 7. Nếu thiệt hại / phí phạt vượt quá tiền cọc: ghi phần chênh lệch vào nợ UnpaidPenaltyAmount của người thuê
            if (exceedDeposit > 0)
            {
                var renter = await _userManager.FindByIdAsync(rental.RenterId);
                if (renter != null)
                {
                    renter.UnpaidPenaltyAmount += exceedDeposit;
                    await _userManager.UpdateAsync(renter);
                }
            }

            string suffix = string.IsNullOrEmpty(extraNote) ? "" : " " + extraNote;

            await _notificationService.AddAsync(rental.Item.OwnerId, NotificationType.Payment,
                "Bạn nhận được tiền thuê",
                $"Đơn #{rental.Id} '{rental.Item.ItemName}' đã hoàn tất. {NotificationService.Money(ownerIncome)} tiền thuê" +
                (lateFeeCovered > 0 ? $", {NotificationService.Money(OwnerIncome(lateFeeCovered, rental.PlatformFeeRate))} phí trả trễ" : "") +
                (damageCovered > 0 ? $", {NotificationService.Money(damageCovered)} bồi thường" : "") +
                " đã cộng vào ví." + suffix);

            var renterMsgParts = new List<string>();
            if (depositRefund > 0) renterMsgParts.Add($"hoàn {NotificationService.Money(depositRefund)} cọc");
            if (earlyReturnRefund > 0) renterMsgParts.Add($"hoàn {NotificationService.Money(earlyReturnRefund)} trả sớm");
            if (lateFee > 0) renterMsgParts.Add($"trừ {NotificationService.Money(lateFee)} phí trễ {lateDays} ngày");
            if (returnShipFee > 0) renterMsgParts.Add($"trừ {NotificationService.Money(returnShipFee)} ship trả GHN");
            if (damageAmount > 0) renterMsgParts.Add($"bồi thường {NotificationService.Money(damageAmount)}");
            if (exceedDeposit > 0) renterMsgParts.Add($"ghi nợ vượt cọc {NotificationService.Money(exceedDeposit)} (vui lòng thanh toán trong Ví)");

            await _notificationService.AddAsync(rental.RenterId, NotificationType.Payment,
                "Đơn thuê đã hoàn tất",
                $"Đơn #{rental.Id} '{rental.Item.ItemName}': " +
                (renterMsgParts.Count > 0 ? string.Join(", ", renterMsgParts) + "." : "đã hoàn tất.") + suffix);

            await _unitOfWork.SaveChangesAsync();
        }

        // =========================
        // PAY (người thuê thanh toán bằng ví)
        // =========================
        public Task<bool> PayAsync(int rentalId, string renterId) =>
            RunSeriallyAsync(() => PayCoreAsync(rentalId, renterId));

        private async Task<bool> PayCoreAsync(
            int rentalId,
            string renterId)
        {
            var rental = await GetRentalWithItemAsync(rentalId);

            if (rental == null)
            {
                return false;
            }

            if (rental.RenterId != renterId)
            {
                throw new UnauthorizedAccessException();
            }

            if (rental.Status != RentalStatus.Approved)
            {
                throw new InvalidOperationException(
                    "Chỉ thanh toán được đơn đã được chủ đồ duyệt.");
            }

            if (!IsRentable(rental.Item.Status))
            {
                throw new InvalidOperationException(
                    "Đồ đang bị ẩn, tạm ngưng hoặc chờ quản lý duyệt lại, chưa thanh toán được.");
            }

            // Kiểm tra lại yêu cầu xác thực CCCD ngay lúc thanh toán (kể cả khi chủ đồ mới bật sau lúc khách gửi đơn Pending)
            if (rental.Item.RequireVerifiedRenter)
            {
                var renter = await _userManager.FindByIdAsync(renterId);
                if (renter == null || renter.IdentityStatus != IdentityStatus.Verified)
                {
                    throw new InvalidOperationException(
                        "Chủ đồ yêu cầu tài khoản đã xác thực CCCD cho món đồ này. Vui lòng vào Tài khoản → Xác thực danh tính trước khi thanh toán.");
                }
            }

            // Nếu đơn GHN chưa có ước tính phí ship (đơn cũ), ước tính lại trước khi thu
            if (rental.DeliveryMethod == DeliveryMethod.Ghn &&
                rental.ShippingFee == null &&
                rental.ShipToDistrictId is > 0 &&
                !string.IsNullOrWhiteSpace(rental.ShipToWardCode))
            {
                rental.ShippingFee = await _shippingService.EstimateFeeAsync(rental.ShipToDistrictId.Value, rental.ShipToWardCode, 1000);
            }

            decimal shipFee = rental.ShippingFee.GetValueOrDefault(0m);
            var amount = rental.TotalPrice + rental.DepositAmount + shipFee;

            // Đang trong transaction Serializable (RunSeriallyAsync): lệnh trả tiền thứ hai gửi cùng lúc bị chặn lại
            if (await _walletService.GetAvailableBalanceAsync(renterId) < amount)
            {
                throw new InvalidOperationException(
                    "Số dư ví không đủ. Vui lòng nạp thêm tiền.");
            }

            await AddWalletEntryAsync(
                renterId,
                -amount,
                WalletTransactionType.RentalPayment,
                rental.Id,
                shipFee > 0
                    ? $"Thanh toán đơn #{rental.Id} (thuê + cọc + ship {NotificationService.Money(shipFee)})"
                    : $"Thanh toán đơn #{rental.Id} (thuê + cọc)");

            await AddPaymentAsync(rental.Id, rental.TotalPrice + shipFee, PaymentType.RentalFee);
            await AddPaymentAsync(rental.Id, rental.DepositAmount, PaymentType.Deposit);

            rental.Status = RentalStatus.WaitingForPickup;

            string ownerPayMsg = rental.DeliveryMethod == DeliveryMethod.Ghn
                ? $"Đơn #{rental.Id} '{rental.Item.ItemName}' đã được thanh toán. Hãy chụp ảnh biên bản lúc giao rồi tạo vận đơn GHN."
                : $"Đơn #{rental.Id} '{rental.Item.ItemName}' đã được thanh toán. Hẹn gặp giao đồ trực tiếp; người thuê sẽ chụp ảnh biên bản lúc nhận rồi bấm Đã nhận đồ.";

            await _notificationService.AddAsync(rental.Item.OwnerId, NotificationType.Payment,
                "Người thuê đã thanh toán",
                ownerPayMsg);

            await _unitOfWork.SaveChangesAsync();

            return true;
        }

        // =========================
        // CANCEL (trước khi giao đồ)
        // =========================
        public async Task<bool> CancelAsync(int rentalId, string userId, string? reason = null)
        {
            string? orderCode = null;

            var done = await RunSeriallyAsync(async () =>
            {
                var ok = await CancelCoreAsync(rentalId, userId, reason);

                if (ok)
                {
                    orderCode = (await _unitOfWork.Rentals.GetByIdAsync(rentalId))?.ShippingOrderCode;
                }

                return ok;
            });

            // Đã gửi hàng qua GHN thì hủy vận đơn (lỗi chỉ ghi log)
            if (done && orderCode != null)
            {
                await _shippingService.TryCancelOrderAsync(orderCode);
            }

            return done;
        }

        private async Task<bool> CancelCoreAsync(
            int rentalId,
            string userId,
            string? reason)
        {
            var rental = await GetRentalWithItemAsync(rentalId);

            if (rental == null)
            {
                return false;
            }

            var isRenter = rental.RenterId == userId;
            var isOwner = rental.Item.OwnerId == userId;

            if (!isRenter && !isOwner)
            {
                throw new UnauthorizedAccessException();
            }

            if (isRenter)
            {
                // Người thuê hủy được trước khi nhận đồ, NHƯNG CHẶN nếu chủ đồ đã gửi hàng cho GHN
                if (rental.Status != RentalStatus.Pending &&
                    rental.Status != RentalStatus.Approved &&
                    rental.Status != RentalStatus.WaitingForPickup)
                {
                    throw new InvalidOperationException(
                        "Chỉ hủy được đơn trước khi nhận đồ.");
                }

                if (!string.IsNullOrWhiteSpace(rental.ShippingOrderCode))
                {
                    throw new InvalidOperationException(
                        "Hàng đã được bàn giao cho đơn vị vận chuyển GHN, bạn không thể tự hủy đơn. Nếu khi nhận thấy giao sai món hoặc hư hỏng sẵn, hãy dùng nút \"Từ chối nhận hàng\".");
                }
            }
            else
            {
                // Chủ đồ chỉ hủy được đơn đã duyệt mà người thuê không thanh toán sau thời hạn trong cài đặt
                int timeoutHours = (await _settingService.GetAsync()).PaymentTimeoutHours;

                if (rental.Status != RentalStatus.Approved ||
                    rental.ApprovedAt == null ||
                    DateTime.UtcNow - rental.ApprovedAt.Value < TimeSpan.FromHours(timeoutHours))
                {
                    throw new InvalidOperationException(
                        $"Chủ đồ chỉ hủy được đơn đã duyệt mà người thuê chưa thanh toán sau {timeoutHours} giờ.");
                }
            }

            // Đã thanh toán thì hoàn 100% (thuê + cọc + phí ship đã đóng) vào ví người thuê
            if (rental.Status == RentalStatus.WaitingForPickup)
            {
                await AddWalletEntryAsync(
                    rental.RenterId,
                    rental.TotalPrice + rental.DepositAmount + rental.ShippingFee.GetValueOrDefault(0m),
                    WalletTransactionType.Refund,
                    rental.Id,
                    $"Hoàn tiền đơn #{rental.Id} bị hủy");
            }

            bool wasPaid = rental.Status == RentalStatus.WaitingForPickup;

            rental.Status = RentalStatus.Cancelled;
            rental.CancelReason = string.IsNullOrWhiteSpace(reason) ? null : Cut(reason.Trim(), 500);

            // Báo cho bên còn lại
            if (isRenter)
            {
                await _notificationService.AddAsync(rental.Item.OwnerId, NotificationType.System,
                    "Đơn thuê đã bị hủy",
                    $"Người thuê đã hủy đơn #{rental.Id} '{rental.Item.ItemName}'." +
                    (rental.CancelReason != null ? $" Lý do: {rental.CancelReason}" : ""));
            }
            else
            {
                await _notificationService.AddAsync(rental.RenterId, NotificationType.System,
                    "Đơn thuê đã bị hủy",
                    $"Chủ đồ đã hủy đơn #{rental.Id} '{rental.Item.ItemName}' vì quá 24 giờ chưa thanh toán." +
                    (wasPaid ? $" Đã hoàn {NotificationService.Money(rental.TotalPrice + rental.DepositAmount)} vào ví." : ""));
            }

            await _unitOfWork.SaveChangesAsync();

            return true;
        }

        // =========================
        // GIAO HÀNG GHN
        // =========================
        public async Task<bool> CreateShipmentAsync(int rentalId, string ownerId, int weightGram)
        {
            var rental = await GetRentalWithItemAsync(rentalId);

            if (rental == null)
            {
                return false;
            }

            if (rental.Item.OwnerId != ownerId)
            {
                throw new UnauthorizedAccessException();
            }

            if (rental.DeliveryMethod != DeliveryMethod.Ghn)
            {
                throw new InvalidOperationException("Đơn này nhận đồ trực tiếp, không cần tạo đơn giao hàng.");
            }

            if (rental.Status != RentalStatus.WaitingForPickup)
            {
                throw new InvalidOperationException("Chỉ gửi hàng khi người thuê đã thanh toán và chưa nhận đồ.");
            }

            if (rental.ShippingOrderCode != null)
            {
                throw new InvalidOperationException("Đơn giao hàng đã được tạo rồi.");
            }

            var hasBeforeReport = await _unitOfWork.ConditionReports
                .BuildQuery(c => c.RentalId == rentalId && c.ReportType == ConditionReportType.BeforeRental)
                .AnyAsync();

            if (!hasBeforeReport)
            {
                throw new InvalidOperationException("Hãy chụp ảnh biên bản lúc giao trước khi gửi hàng.");
            }

            if (weightGram < 100 || weightGram > 30000)
            {
                throw new ArgumentException("Khối lượng từ 100 g đến 30 kg.");
            }

            var result = await _shippingService.CreateOrderAsync(new ShipmentRequest
            {
                ClientOrderCode = $"RM{rental.Id}-{DateTime.UtcNow:yyMMddHHmmss}",
                ToName = rental.ShipToName ?? "",
                ToPhone = rental.ShipToPhone ?? "",
                ToAddress = rental.ShipToAddress ?? "",
                ToWardCode = rental.ShipToWardCode ?? "",
                ToDistrictId = rental.ShipToDistrictId ?? 0,
                Content = Cut(rental.Item.ItemName, 100),
                Note = $"Đơn thuê RentMate #{rental.Id}",
                WeightGram = weightGram
            });

            rental.ShippingOrderCode = result.OrderCode;
            // Giữ nguyên mức phí ship người thuê đã thanh toán vào Escrow nếu có; chưa có mới ghi phí GHN trả về
            if (rental.ShippingFee == null || rental.ShippingFee <= 0)
            {
                rental.ShippingFee = result.Fee;
            }
            rental.ShippingCreatedAt = DateTime.UtcNow;
            rental.ExpectedDeliveryAt = result.ExpectedDeliveryAt;

            await _notificationService.AddAsync(rental.RenterId, NotificationType.System,
                "Đồ đã được gửi đi",
                $"Đơn #{rental.Id} '{rental.Item.ItemName}' đã giao cho GHN, mã vận đơn {result.OrderCode}" +
                (result.ExpectedDeliveryAt != null ? $", dự kiến giao {result.ExpectedDeliveryAt.Value.AddHours(7):dd/MM}." : ".") +
                " Ngày thuê tính từ lúc bạn bấm Đã nhận đồ.");

            await _unitOfWork.SaveChangesAsync();

            return true;
        }

        // Cho phép đơn Meetup chuyển chiều trả sang GHN nếu người thuê bận
        public async Task<bool> SwitchReturnToGhnAsync(int rentalId, string renterId)
        {
            var rental = await GetRentalWithItemAsync(rentalId);
            if (rental == null) return false;
            if (rental.RenterId != renterId) throw new UnauthorizedAccessException();

            if (rental.Status != RentalStatus.Rented && rental.Status != RentalStatus.Overdue)
            {
                throw new InvalidOperationException("Chỉ đổi hình thức trả hàng khi đang thuê hoặc đang quá hạn.");
            }

            if (!_shippingService.IsEnabled)
            {
                throw new InvalidOperationException("Giao hàng GHN chưa được bật trên hệ thống.");
            }

            if (!string.IsNullOrWhiteSpace(rental.ReturnShippingOrderCode))
            {
                throw new InvalidOperationException("Đã tạo vận đơn GHN chiều trả về rồi.");
            }

            rental.ReturnDeliveryMethod = DeliveryMethod.Ghn;
            await _unitOfWork.SaveChangesAsync();
            return true;
        }

        // Người thuê tạo vận đơn GHN chiều trả về (bắt buộc đã lập biên bản RenterReturned; phí ship trả khấu trừ vào tiền cọc khi tất toán)
        public async Task<bool> CreateReturnShipmentAsync(int rentalId, string renterId, CreateReturnShipmentDto dto)
        {
            var rental = await GetRentalWithItemAsync(rentalId);
            if (rental == null) return false;
            if (rental.RenterId != renterId) throw new UnauthorizedAccessException();

            if (rental.Status != RentalStatus.Rented && rental.Status != RentalStatus.Overdue)
            {
                throw new InvalidOperationException("Chỉ tạo vận đơn trả hàng khi đơn đang thuê hoặc đang quá hạn.");
            }

            if (!_shippingService.IsEnabled)
            {
                throw new InvalidOperationException("Giao hàng GHN chưa được bật trên hệ thống.");
            }

            if (dto.SwitchToGhn)
            {
                rental.ReturnDeliveryMethod = DeliveryMethod.Ghn;
            }

            if (EffectiveReturnMethod(rental) != DeliveryMethod.Ghn)
            {
                throw new InvalidOperationException("Đơn này đang chọn trả trực tiếp. Bật tùy chọn chuyển sang trả qua GHN trước khi tạo vận đơn.");
            }

            if (!string.IsNullOrWhiteSpace(rental.ReturnShippingOrderCode))
            {
                throw new InvalidOperationException("Vận đơn GHN chiều trả về đã được tạo rồi.");
            }

            var hasReturnReport = await _unitOfWork.ConditionReports
                .BuildQuery(c => c.RentalId == rentalId && c.ReportType == ConditionReportType.RenterReturned)
                .AnyAsync();

            if (!hasReturnReport)
            {
                throw new InvalidOperationException("Hãy chụp ảnh biên bản tình trạng & đóng gói gửi trả (nút Biên bản) trước khi tạo vận đơn GHN chiều về.");
            }

            if (dto.WeightGram < 100 || dto.WeightGram > 30000)
            {
                throw new ArgumentException("Khối lượng từ 100 g đến 30 kg.");
            }

            var owner = await _userManager.FindByIdAsync(rental.Item.OwnerId);
            var renter = await _userManager.FindByIdAsync(rental.RenterId);

            int toDistrictId = rental.ShipToDistrictId ?? 1442;
            string toWardCode = !string.IsNullOrWhiteSpace(rental.ShipToWardCode) ? rental.ShipToWardCode! : "20101";

            var result = await _shippingService.CreateOrderAsync(new ShipmentRequest
            {
                ClientOrderCode = $"RMRET{rental.Id}-{DateTime.UtcNow:yyMMddHHmmss}",
                FromName = renter?.FullName ?? rental.ShipToName,
                FromPhone = renter?.PhoneNumber ?? rental.ShipToPhone,
                FromAddress = !string.IsNullOrWhiteSpace(dto.FromAddress)
                    ? Cut(dto.FromAddress.Trim(), 300)
                    : (!string.IsNullOrWhiteSpace(rental.ShipToAddress) ? rental.ShipToAddress : renter?.Address),
                ToName = owner?.FullName ?? "Chủ đồ RentMate",
                ToPhone = owner?.PhoneNumber ?? "0900000000",
                ToAddress = !string.IsNullOrWhiteSpace(owner?.Address)
                    ? Cut(owner.Address, 300)
                    : (!string.IsNullOrWhiteSpace(rental.Item.Area) ? $"{rental.Item.Area}, {rental.Item.Province}" : (!string.IsNullOrWhiteSpace(rental.Item.Province) ? rental.Item.Province : "Địa chỉ chủ đồ RentMate")),
                ToDistrictId = toDistrictId,
                ToWardCode = toWardCode,
                Content = Cut($"Trả đồ thuê: {rental.Item.ItemName}", 100),
                Note = $"Chiều trả đơn RentMate #{rental.Id}",
                WeightGram = dto.WeightGram
            });

            rental.ReturnShippingOrderCode = result.OrderCode;
            rental.ReturnShippingFee = result.Fee;
            rental.ReturnShippingCreatedAt = DateTime.UtcNow;
            rental.Status = RentalStatus.Returned;
            rental.ReturnedAt = DateTime.UtcNow;

            await _notificationService.AddAsync(rental.Item.OwnerId, NotificationType.ReturnReminder,
                "Người thuê đã tạo vận đơn trả GHN",
                $"Đơn #{rental.Id} '{rental.Item.ItemName}': người thuê đã đóng gói và tạo mã vận đơn trả GHN {result.OrderCode} (phí {NotificationService.Money(result.Fee)} sẽ khấu trừ vào cọc người thuê). Đồng hồ kiểm tra 3 ngày chỉ chạy sau khi GHN giao hàng thành công cho bạn.");

            await _unitOfWork.SaveChangesAsync();
            return true;
        }

        public async Task<ShippingTrackingDto?> GetShippingAsync(int rentalId, string userId)
        {
            var rental = await _unitOfWork.Rentals
                .BuildQuery(r => r.Id == rentalId)
                .Include(r => r.Item)
                .Include(r => r.Payments)
                .Include(r => r.ConditionReports)
                .FirstOrDefaultAsync();

            if (rental == null)
            {
                return null;
            }

            if (rental.RenterId != userId && rental.Item.OwnerId != userId)
            {
                throw new UnauthorizedAccessException();
            }

            bool ship = rental.DeliveryMethod == DeliveryMethod.Ghn;
            var returnMethod = EffectiveReturnMethod(rental);
            bool returnShip = returnMethod == DeliveryMethod.Ghn;

            var dto = new ShippingTrackingDto
            {
                DeliveryMethod = rental.DeliveryMethod.ToString(),
                OrderCode = rental.ShippingOrderCode,
                ShippingFee = rental.ShippingFee,
                ExpectedDeliveryAt = rental.ExpectedDeliveryAt,
                ShipToText = ship
                    ? $"{rental.ShipToName} · {rental.ShipToPhone}\n{rental.ShipToAddress}, {rental.ShipToAreaText}"
                    : null,
                ReturnDeliveryMethod = returnMethod.ToString(),
                ReturnOrderCode = rental.ReturnShippingOrderCode,
                ReturnShippingFee = rental.ReturnShippingFee,
                ReturnPickedAt = rental.ReturnPickedAt,
                ReturnDeliveredAt = rental.ReturnDeliveredAt
            };

            var paidAt = rental.Payments.OrderBy(p => p.CreatedAt).Select(p => (DateTime?)p.CreatedAt).FirstOrDefault();
            var report = (ConditionReportType t) => rental.ConditionReports.FirstOrDefault(c => c.ReportType == t);
            var before = report(ConditionReportType.BeforeRental);
            var received = report(ConditionReportType.RenterReceived);
            var renterReturned = report(ConditionReportType.RenterReturned);

            dto.Steps.Add(new ShippingStepDto { Title = "Người thuê đã thanh toán", Time = paidAt, Done = paidAt != null });

            if (ship)
            {
                dto.Steps.Add(new ShippingStepDto
                {
                    Title = "Chủ đồ chụp biên bản & chuẩn bị hàng",
                    Detail = before != null ? "Đã chụp ảnh biên bản lúc giao GHN" : "Chờ chụp ảnh biên bản lúc giao GHN",
                    Time = before?.CreatedAt,
                    Done = before != null
                });
            }

            if (ship)
            {
                dto.Steps.Add(new ShippingStepDto
                {
                    Title = "Đã giao cho Giao Hàng Nhanh",
                    Detail = rental.ShippingOrderCode != null ? $"Mã vận đơn {rental.ShippingOrderCode}" : null,
                    Time = rental.ShippingCreatedAt,
                    Done = rental.ShippingOrderCode != null
                });

                if (rental.ShippingOrderCode != null)
                {
                    try
                    {
                        var tracking = await _shippingService.GetTrackingAsync(rental.ShippingOrderCode);
                        dto.StatusText = GhnShippingService.StatusText(tracking.Status);

                        foreach (var (status, time) in tracking.Logs.OrderBy(l => l.Time))
                        {
                            dto.Steps.Add(new ShippingStepDto { Title = GhnShippingService.StatusText(status), Time = time, Done = true });
                        }
                    }
                    catch (InvalidOperationException ex)
                    {
                        dto.Warning = ex.Message;
                    }
                }
            }

            string? receivedDetail = rental.ShiftedDays > 0
                ? $"Đến tay trễ {rental.ShiftedDays} ngày, hạn trả lùi sang {rental.EndDate:dd/MM/yyyy}"
                : rental.LateDeliveryRefund > 0
                    ? $"Đến tay trễ, đã hoàn {NotificationService.Money(rental.LateDeliveryRefund)} tiền thuê"
                    : received != null && rental.ReceivedAt == null ? "Đã chụp ảnh lúc nhận, chờ bấm Đã nhận đồ" : null;

            dto.Steps.Add(new ShippingStepDto
            {
                Title = ship ? "Người thuê đã nhận hàng" : "Hai bên đã giao nhận trực tiếp",
                Detail = receivedDetail,
                Time = rental.ReceivedAt,
                Done = rental.ReceivedAt != null
            });

            if (returnShip && (renterReturned != null || rental.ReceivedAt != null))
            {
                dto.Steps.Add(new ShippingStepDto
                {
                    Title = "Người thuê đóng gói gửi trả (GHN)",
                    Detail = rental.ReturnShippingOrderCode != null
                        ? $"Mã vận đơn trả {rental.ReturnShippingOrderCode}"
                        : (renterReturned != null ? "Đã chụp biên bản đóng gói, chờ tạo vận đơn trả GHN" : "Chờ chụp ảnh đóng gói trước khi gửi trả"),
                    Time = rental.ReturnShippingCreatedAt ?? renterReturned?.CreatedAt,
                    Done = rental.ReturnShippingOrderCode != null
                });

                if (!string.IsNullOrWhiteSpace(rental.ReturnShippingOrderCode))
                {
                    try
                    {
                        var returnTracking = await _shippingService.GetTrackingAsync(rental.ReturnShippingOrderCode);
                        dto.ReturnStatusText = GhnShippingService.StatusText(returnTracking.Status);

                        DateTime? pickedAt = returnTracking.Logs
                            .Where(l => string.Equals(l.Status, "picked", StringComparison.OrdinalIgnoreCase))
                            .Select(l => (DateTime?)l.Time)
                            .FirstOrDefault();

                        DateTime? deliveredAt = returnTracking.Logs
                            .Where(l => string.Equals(l.Status, "delivered", StringComparison.OrdinalIgnoreCase))
                            .Select(l => (DateTime?)l.Time)
                            .FirstOrDefault();

                        if (deliveredAt == null && string.Equals(returnTracking.Status, "delivered", StringComparison.OrdinalIgnoreCase))
                            deliveredAt = DateTime.UtcNow;

                        // Đồng bộ ReturnPickedAt & ReturnDeliveredAt về DB để đồng hồ 3 ngày và tính phí trễ chính xác
                        if ((pickedAt != null && rental.ReturnPickedAt == null) ||
                            (deliveredAt != null && rental.ReturnDeliveredAt == null))
                        {
                            var tracked = await _unitOfWork.Rentals.GetByIdAsync(rental.Id);
                            if (tracked != null)
                            {
                                tracked.ReturnPickedAt ??= pickedAt;
                                tracked.ReturnDeliveredAt ??= deliveredAt;
                                await _unitOfWork.SaveChangesAsync();
                                dto.ReturnPickedAt = tracked.ReturnPickedAt;
                                dto.ReturnDeliveredAt = tracked.ReturnDeliveredAt;
                            }
                        }

                        foreach (var (status, time) in returnTracking.Logs.OrderBy(l => l.Time))
                        {
                            dto.Steps.Add(new ShippingStepDto { Title = $"[Chiều trả] {GhnShippingService.StatusText(status)}", Time = time, Done = true });
                        }
                    }
                    catch (InvalidOperationException ex)
                    {
                        dto.Warning = string.IsNullOrWhiteSpace(dto.Warning) ? ex.Message : $"{dto.Warning} · {ex.Message}";
                    }
                }
            }

            if (rental.ReturnedAt != null)
            {
                dto.Steps.Add(new ShippingStepDto
                {
                    Title = "Người thuê đã trả đồ",
                    Detail = rental.OwnerConfirmedReturnAt != null ? "Chủ đồ đã xác nhận nhận lại đồ" : null,
                    Time = rental.ReturnedAt,
                    Done = true
                });
            }

            if (rental.CompletedAt != null)
            {
                dto.Steps.Add(new ShippingStepDto { Title = "Đơn hoàn tất", Time = rental.CompletedAt, Done = true });
            }

            return dto;
        }

        // Đồ đến tay trễ hơn ngày bắt đầu thuê: lùi hạn trả cho đủ số ngày đã trả tiền.
        // Lùi bị vướng lịch của người thuê sau thì hoàn tiền những ngày bị mất. Trả về câu giải thích (rỗng nếu không trễ).
        private async Task<string> ApplyLateDeliveryAsync(Rental rental, DateTime now)
        {
            var today = now.AddHours(7).Date; // ngày theo giờ Việt Nam
            int lateDays = (today - rental.StartDate.Date).Days;

            if (lateDays <= 0)
            {
                return "";
            }

            var oldEnd = rental.EndDate.Date;
            var newEnd = oldEnd.AddDays(lateDays);

            bool blocked = await _unitOfWork.Rentals
                .BuildQuery(r =>
                    r.ItemId == rental.ItemId &&
                    r.Id != rental.Id &&
                    (r.Status == RentalStatus.Approved ||
                     r.Status == RentalStatus.WaitingForPickup ||
                     r.Status == RentalStatus.Rented ||
                     r.Status == RentalStatus.Overdue) &&
                    r.StartDate <= newEnd &&
                    r.EndDate > oldEnd)
                .AnyAsync();

            if (!blocked)
            {
                rental.StartDate = today;
                rental.EndDate = newEnd;
                rental.ShiftedDays = lateDays;

                return $" Đồ đến tay trễ {lateDays} ngày nên hạn trả lùi sang {newEnd:dd/MM/yyyy}.";
            }

            int totalDays = (oldEnd - rental.StartDate.Date).Days + 1;
            int lostDays = Math.Min(lateDays, totalDays);
            // Hoàn theo giá ngày sau ưu đãi (đơn có giảm giá thì mỗi ngày rẻ hơn giá niêm yết)
            decimal dayPrice = rental.PricePerDay * (100 - rental.DiscountPercent) / 100m;
            decimal refund = Math.Min(rental.TotalPrice, Math.Round(lostDays * dayPrice, 0));

            rental.TotalPrice -= refund;
            rental.LateDeliveryRefund = refund;

            if (refund > 0)
            {
                await AddWalletEntryAsync(rental.RenterId, refund, WalletTransactionType.Refund, rental.Id,
                    $"Hoàn {lostDays} ngày thuê đơn #{rental.Id} do nhận đồ trễ");
            }

            return $" Đồ đến tay trễ {lateDays} ngày, không lùi được hạn trả vì đã có lịch thuê sau, " +
                $"nên hoàn {NotificationService.Money(refund)} tiền thuê vào ví người thuê.";
        }

        private static string Cut(string text, int max) => text.Length > max ? text[..max] : text;

        // =========================
        // ĐỒ NGỪNG CHO THUÊ: đóng các đơn chưa giao
        // =========================
        public async Task<int> CloseOpenRentalsAsync(int itemId, string itemName, string reason)
        {
            var ids = await _unitOfWork.Rentals
                .BuildQuery(r =>
                    r.ItemId == itemId &&
                    (r.Status == RentalStatus.Pending ||
                     r.Status == RentalStatus.Approved ||
                     r.Status == RentalStatus.WaitingForPickup))
                .Select(r => r.Id)
                .ToListAsync();

            if (ids.Count == 0)
            {
                return 0;
            }

            var rentals = await _unitOfWork.Rentals.GetByIdsAsync(ids);

            foreach (var rental in rentals)
            {
                bool wasPaid = rental.Status == RentalStatus.WaitingForPickup;
                decimal paidAmount = rental.TotalPrice + rental.DepositAmount + rental.ShippingFee.GetValueOrDefault(0m);

                if (wasPaid)
                {
                    await AddWalletEntryAsync(
                        rental.RenterId,
                        paidAmount,
                        WalletTransactionType.Refund,
                        rental.Id,
                        $"Hoàn tiền đơn #{rental.Id}: đồ ngừng cho thuê");
                }

                rental.Status = rental.Status == RentalStatus.Pending
                    ? RentalStatus.Rejected
                    : RentalStatus.Cancelled;

                await _notificationService.AddAsync(rental.RenterId, NotificationType.System,
                    "Đơn thuê đã bị hủy",
                    $"Đơn #{rental.Id} '{itemName}' đã bị hủy vì {reason}." +
                    (wasPaid ? $" Đã hoàn {NotificationService.Money(paidAmount)} vào ví." : ""));
            }

            return rentals.Count;
        }

        // Thao tác đụng tới tiền hoặc lịch thuê (duyệt, trả tiền, hủy, hoàn tất) chạy trong transaction Serializable.
        // Hai lệnh gửi cùng lúc (bấm 2 lần, 2 máy) thì SQL Server chặn một lệnh lại, không trừ/cộng tiền 2 lần.
        private async Task<bool> RunSeriallyAsync(Func<Task<bool>> action)
        {
            await _unitOfWork.BeginTransactionAsync(IsolationLevel.Serializable);

            try
            {
                var result = await action();
                await _unitOfWork.CommitTransactionAsync();
                return result;
            }
            catch (DbUpdateException)
            {
                await _unitOfWork.RollbackTransactionAsync();
                throw new InvalidOperationException(
                    "Đơn thuê hoặc ví đang có thao tác khác cùng lúc. Vui lòng tải lại và thử lại.");
            }
            catch
            {
                await _unitOfWork.RollbackTransactionAsync();
                throw;
            }
        }

        // Chống nghẽn DB: chỉ cho phép quét tối đa 1 lần mỗi 60 giây trên toàn tiến trình, không dùng Serializable lock toàn bảng
        private static long _lastSyncTicks = 0;
        private static readonly long SyncIntervalTicks = TimeSpan.FromSeconds(60).Ticks;

        // Đồng bộ trạng thái định kỳ (HostedService & khi tải danh sách):
        // 1. Tự chuyển Rented quá EndDate (giờ VN) sang Overdue, hoàn lại phí gia hạn chưa được duyệt (nếu có)
        // 2. Tự đóng đơn Pending quá PendingTimeoutHours (24h) hoặc đã qua StartDate chưa duyệt
        public async Task SyncRentalStatesAsync()
        {
            var now = DateTime.UtcNow;
            long nowTicks = now.Ticks;
            long lastTicks = Interlocked.Read(ref _lastSyncTicks);
            if (lastTicks != 0 && nowTicks - lastTicks < SyncIntervalTicks)
            {
                return;
            }
            if (Interlocked.CompareExchange(ref _lastSyncTicks, nowTicks, lastTicks) != lastTicks)
            {
                return;
            }

            var todayVn = VietnamToday(now);
            var settings = await _settingService.GetAsync();
            var pendingCutoff = now.AddHours(-settings.PendingTimeoutHours);

            var overdueIds = await _unitOfWork.Rentals
                .BuildQuery(r => r.Status == RentalStatus.Rented && r.EndDate < todayVn)
                .Select(r => r.Id)
                .ToListAsync();

            var expiredPendingIds = await _unitOfWork.Rentals
                .BuildQuery(r => r.Status == RentalStatus.Pending &&
                    (r.RequestedAt <= pendingCutoff || r.StartDate < todayVn))
                .Select(r => r.Id)
                .ToListAsync();

            if (overdueIds.Count == 0 && expiredPendingIds.Count == 0)
            {
                return;
            }

            if (overdueIds.Count > 0)
            {
                var overdueRentals = await _unitOfWork.Rentals.GetByIdsAsync(overdueIds);
                foreach (var r in overdueRentals)
                {
                    if (r.Status != RentalStatus.Rented || r.EndDate >= todayVn) continue;

                    await _unitOfWork.Items.GetByIdAsync(r.ItemId);
                    r.Status = RentalStatus.Overdue;

                    // Quá ngày trả cũ mà yêu cầu gia hạn chưa được duyệt → hoàn 100% tiền tạm giữ gia hạn
                    if (r.PendingExtensionAmount > 0)
                    {
                        decimal extRefund = r.PendingExtensionAmount;
                        r.PendingExtensionAmount = 0;
                        r.PendingExtensionEndDate = null;
                        r.PendingExtensionRequestedAt = null;

                        await AddWalletEntryAsync(
                            r.RenterId,
                            extRefund,
                            WalletTransactionType.Refund,
                            r.Id,
                            $"Hoàn phí gia hạn đơn #{r.Id} do hết hạn chưa được chủ đồ duyệt");
                    }

                    await _notificationService.AddAsync(r.RenterId, NotificationType.ReturnReminder,
                        "Đơn thuê đã quá hạn trả đồ",
                        $"Đơn #{r.Id} '{r.Item.ItemName}' đã quá hạn trả ({r.EndDate:dd/MM/yyyy}). Phí phạt trễ hạn là {settings.LateFeePercent}% giá thuê/ngày, vui lòng trả đồ sớm nhất.");

                    await _notificationService.AddAsync(r.Item.OwnerId, NotificationType.ReturnReminder,
                        "Đơn cho thuê bị quá hạn trả",
                        $"Đơn #{r.Id} '{r.Item.ItemName}' đã quá ngày trả {r.EndDate:dd/MM/yyyy}. Hệ thống sẽ tự tính phí phạt trả trễ {settings.LateFeePercent}%/ngày khi tất toán.");
                }
            }

            if (expiredPendingIds.Count > 0)
            {
                var expiredRentals = await _unitOfWork.Rentals.GetByIdsAsync(expiredPendingIds);
                foreach (var r in expiredRentals)
                {
                    if (r.Status != RentalStatus.Pending) continue;

                    await _unitOfWork.Items.GetByIdAsync(r.ItemId);
                    r.Status = RentalStatus.Rejected;
                    r.CancelReason = $"Quá thời hạn {settings.PendingTimeoutHours} giờ (hoặc đã qua ngày bắt đầu thuê) mà chủ đồ chưa phản hồi.";

                    await _notificationService.AddAsync(r.RenterId, NotificationType.RentalRejected,
                        "Yêu cầu thuê đã hết hạn",
                        $"Đơn #{r.Id} '{r.Item.ItemName}' đã tự động đóng vì chủ đồ không phản hồi trong {settings.PendingTimeoutHours} giờ.");
                }
            }

            await _unitOfWork.SaveChangesAsync();
        }

        private async Task SyncReturnTrackingInternalAsync(Rental rental)
        {
            if (string.IsNullOrWhiteSpace(rental.ReturnShippingOrderCode) ||
                (rental.ReturnPickedAt != null && rental.ReturnDeliveredAt != null))
            {
                return;
            }

            try
            {
                var tracking = await _shippingService.GetTrackingAsync(rental.ReturnShippingOrderCode);

                rental.ReturnPickedAt ??= tracking.Logs
                    .Where(l => string.Equals(l.Status, "picked", StringComparison.OrdinalIgnoreCase))
                    .Select(l => (DateTime?)l.Time)
                    .FirstOrDefault();

                rental.ReturnDeliveredAt ??= tracking.Logs
                    .Where(l => string.Equals(l.Status, "delivered", StringComparison.OrdinalIgnoreCase))
                    .Select(l => (DateTime?)l.Time)
                    .FirstOrDefault();

                if (rental.ReturnDeliveredAt == null &&
                    string.Equals(tracking.Status, "delivered", StringComparison.OrdinalIgnoreCase))
                {
                    rental.ReturnDeliveredAt = DateTime.UtcNow;
                }
            }
            catch (InvalidOperationException)
            {
                // Lỗi tạm thời từ GHN thì bỏ qua, giữ nguyên trạng thái hiện tại
            }
        }

        // Hỗ trợ môi trường thử GHN dev: Admin ghi nhận mốc GHN đã lấy hàng trả (picked) hoặc đã giao trả (delivered)
        public Task SimulateGhnReturnMilestoneAsync(int rentalId, string milestone, string adminId, string ipAddress) =>
            RunSeriallyAsync(async () =>
            {
                if (!_shippingService.IsDevEnvironment)
                {
                    throw new InvalidOperationException("Chức năng ghi nhận mốc thử chỉ dùng trên môi trường GHN dev (dev-online-gateway.ghn.vn).");
                }

                var rental = await GetRentalWithItemAsync(rentalId)
                    ?? throw new InvalidOperationException("Đơn thuê không tồn tại.");

                if (EffectiveReturnMethod(rental) != DeliveryMethod.Ghn || string.IsNullOrWhiteSpace(rental.ReturnShippingOrderCode))
                {
                    throw new InvalidOperationException("Đơn này chưa có vận đơn GHN chiều trả.");
                }

                var now = DateTime.UtcNow;
                var mode = (milestone ?? string.Empty).Trim().ToLowerInvariant();

                if (mode == "picked")
                {
                    rental.ReturnPickedAt = now;

                    await _auditLogService.RecordAsync(
                        "SimulateGhnReturnPicked",
                        "Rental",
                        rental.Id.ToString(),
                        $"[GHN Dev] Ghi nhận shipper đã lấy hàng trả đơn #{rental.Id} (mã {rental.ReturnShippingOrderCode}).",
                        ipAddress,
                        adminId);

                    await _notificationService.AddAsync(rental.RenterId, NotificationType.System,
                        "GHN đã lấy hàng trả",
                        $"Đơn #{rental.Id} '{rental.Item.ItemName}': GHN đã nhận kiện hàng trả ({rental.ReturnShippingOrderCode}). Ngày trả được chốt từ mốc này.");
                }
                else if (mode == "delivered")
                {
                    rental.ReturnPickedAt ??= rental.ReturnShippingCreatedAt ?? rental.ReturnedAt ?? now;
                    rental.ReturnDeliveredAt = now;

                    await _auditLogService.RecordAsync(
                        "SimulateGhnReturnDelivered",
                        "Rental",
                        rental.Id.ToString(),
                        $"[GHN Dev] Ghi nhận GHN đã giao hàng trả tới chủ đồ đơn #{rental.Id} (mã {rental.ReturnShippingOrderCode}).",
                        ipAddress,
                        adminId);

                    var settings = await _settingService.GetAsync();
                    await _notificationService.AddAsync(rental.Item.OwnerId, NotificationType.ReturnReminder,
                        "GHN đã giao hàng trả về cho bạn",
                        $"Đơn #{rental.Id} '{rental.Item.ItemName}': kiện hàng trả ({rental.ReturnShippingOrderCode}) đã giao thành công. Vui lòng kiểm tra và lập biên bản nhận lại trong {settings.OwnerInspectionDays} ngày.");

                    await _notificationService.AddAsync(rental.RenterId, NotificationType.System,
                        "GHN đã giao hàng trả tới chủ đồ",
                        $"Đơn #{rental.Id} '{rental.Item.ItemName}': chủ đồ đã nhận được kiện hàng trả. Đồng hồ kiểm tra {settings.OwnerInspectionDays} ngày đã bắt đầu.");
                }
                else
                {
                    throw new ArgumentException("Mốc GHN không hợp lệ (chỉ nhận picked hoặc delivered).");
                }

                await _unitOfWork.SaveChangesAsync();
                return true;
            });

        // =========================
        // CÔNG CỤ DEV (Chỉ gọi từ AdminSite khi IsDevelopment() == true)
        // =========================
        public async Task<string> DevTimeTravelAsync(int rentalId, string actionType, string adminId, string ipAddress)
        {
            string message = string.Empty;

            await RunSeriallyAsync(async () =>
            {
                var rental = await GetRentalWithItemAsync(rentalId)
                    ?? throw new InvalidOperationException("Đơn thuê không tồn tại.");

                var settings = await _settingService.GetAsync();
                var now = DateTime.UtcNow;
                var todayVn = VietnamToday(now);
                var action = (actionType ?? string.Empty).Trim().ToLowerInvariant();

                switch (action)
                {
                    case "expire-inspection":
                    {
                        if (rental.Status != RentalStatus.Rented)
                            throw new InvalidOperationException("Chỉ áp dụng khi đơn đang ở trạng thái Đang thuê (Rented).");

                        rental.ReceivedAt = now.AddHours(-(settings.InspectionWindowHours + 1));
                        message = $"[Dev] Đã tua qua khung giờ vàng test lỗi ẩn ({settings.InspectionWindowHours}h) cho đơn #{rental.Id}.";
                        break;
                    }
                    case "owner-delayed":
                    {
                        if (rental.Status != RentalStatus.WaitingForPickup)
                            throw new InvalidOperationException("Chỉ áp dụng khi đơn đang ở trạng thái Chờ nhận đồ (WaitingForPickup).");

                        if (!string.IsNullOrWhiteSpace(rental.ShippingOrderCode))
                            throw new InvalidOperationException("Đơn đã tạo vận đơn GHN, không còn ở trạng thái chủ đồ chậm giao.");

                        int days = Math.Max(1, (rental.EndDate.Date - rental.StartDate.Date).Days + 1);
                        rental.StartDate = todayVn.AddDays(-2);
                        rental.EndDate = rental.StartDate.AddDays(days - 1);
                        message = $"[Dev] Đã tua chủ đồ chậm giao > 24h (lùi ngày bắt đầu về {rental.StartDate:dd/MM/yyyy}) cho đơn #{rental.Id}.";
                        break;
                    }
                    case "make-overdue":
                    {
                        if (rental.Status != RentalStatus.Rented)
                            throw new InvalidOperationException("Chỉ áp dụng khi đơn đang ở trạng thái Đang thuê (Rented).");

                        int days = Math.Max(1, (rental.EndDate.Date - rental.StartDate.Date).Days + 1);
                        rental.EndDate = todayVn.AddDays(-2);
                        rental.StartDate = rental.EndDate.AddDays(-(days - 1));
                        if (!rental.ReceivedAt.HasValue || rental.ReceivedAt.Value > now.AddDays(-2))
                        {
                            rental.ReceivedAt = now.AddDays(-Math.Max(2, days));
                        }
                        rental.Status = RentalStatus.Overdue;
                        message = $"[Dev] Đã tua đơn #{rental.Id} sang Quá hạn trả 2 ngày (Overdue, hạn trả {rental.EndDate:dd/MM/yyyy}).";
                        break;
                    }
                    case "expire-inspection-days":
                    {
                        if (rental.Status == RentalStatus.Returned)
                        {
                            var past = now.AddDays(-(settings.OwnerInspectionDays + 1));
                            rental.ReturnedAt = past;
                            if (EffectiveReturnMethod(rental) == DeliveryMethod.Ghn)
                            {
                                rental.ReturnPickedAt ??= rental.ReturnShippingCreatedAt ?? past;
                                rental.ReturnDeliveredAt = past;
                            }
                            if (rental.OwnerConfirmedReturnAt.HasValue)
                            {
                                rental.OwnerConfirmedReturnAt = past;
                            }
                            message = $"[Dev] Đã tua quá hạn {settings.OwnerInspectionDays} ngày chờ chủ đồ kiểm tra trả đồ cho đơn #{rental.Id}.";
                        }
                        else if (rental.Status == RentalStatus.DamageClaimed)
                        {
                            rental.DamageClaimedAt = now.AddDays(-(settings.RenterResponseDays + 1));
                            message = $"[Dev] Đã tua quá hạn {settings.RenterResponseDays} ngày chờ người thuê phản hồi bồi thường cho đơn #{rental.Id}.";
                        }
                        else
                        {
                            throw new InvalidOperationException("Chỉ áp dụng cho đơn đang Đã trả đồ (Returned) hoặc Chờ xác nhận bồi thường (DamageClaimed).");
                        }
                        break;
                    }
                    default:
                        throw new ArgumentException("Loại thao tác tua thời gian không hợp lệ.");
                }

                await _auditLogService.RecordAsync(
                    "DevTimeTravel",
                    "Rental",
                    rental.Id.ToString(),
                    message,
                    ipAddress,
                    adminId);

                await _unitOfWork.SaveChangesAsync();
                return true;
            });

            return message;
        }

        public async Task<(int DeletedRentals, List<string> ImageUrlsToDelete)> DevCleanupAllRentalsAsync(string adminId, string ipAddress)
        {
            var imageUrls = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
            int deletedRentals = 0;

            await _unitOfWork.BeginTransactionAsync(IsolationLevel.Serializable);
            try
            {
                // 1. Thu thập toàn bộ URL ảnh biên bản & ảnh bằng chứng khiếu nại để dọn trên Cloudinary/local sau khi commit
                var reportImages = await _unitOfWork.ConditionReportImages
                    .BuildQuery(i => true)
                    .Select(i => new { i.Id, i.ImageUrl })
                    .ToListAsync();

                foreach (var img in reportImages)
                {
                    if (!string.IsNullOrWhiteSpace(img.ImageUrl))
                        imageUrls.Add(img.ImageUrl.Trim());
                }

                var rentalRows = await _unitOfWork.Rentals
                    .BuildQuery(r => true)
                    .Select(r => new { r.Id, r.DisputeEvidenceUrls })
                    .ToListAsync();

                foreach (var r in rentalRows)
                {
                    if (string.IsNullOrWhiteSpace(r.DisputeEvidenceUrls)) continue;
                    foreach (var url in r.DisputeEvidenceUrls.Split('\n', StringSplitOptions.RemoveEmptyEntries))
                    {
                        var trimmed = url.Trim();
                        if (!string.IsNullOrWhiteSpace(trimmed))
                            imageUrls.Add(trimmed);
                    }
                }

                deletedRentals = rentalRows.Count;

                // 2. Xóa các bảng con gắn với đơn thuê theo đúng thứ tự khóa ngoại
                if (reportImages.Count > 0)
                {
                    var entities = await _unitOfWork.ConditionReportImages.GetByIdsAsync(reportImages.Select(x => x.Id));
                    foreach (var e in entities) _unitOfWork.ConditionReportImages.Delete(e);
                }

                var reportIds = await _unitOfWork.ConditionReports.BuildQuery(x => true).Select(x => x.Id).ToListAsync();
                if (reportIds.Count > 0)
                {
                    var entities = await _unitOfWork.ConditionReports.GetByIdsAsync(reportIds);
                    foreach (var e in entities) _unitOfWork.ConditionReports.Delete(e);
                }

                var paymentIds = await _unitOfWork.Payments.BuildQuery(x => true).Select(x => x.Id).ToListAsync();
                if (paymentIds.Count > 0)
                {
                    var entities = await _unitOfWork.Payments.GetByIdsAsync(paymentIds);
                    foreach (var e in entities) _unitOfWork.Payments.Delete(e);
                }

                var reviewIds = await _unitOfWork.Reviews.BuildQuery(x => true).Select(x => x.Id).ToListAsync();
                if (reviewIds.Count > 0)
                {
                    var entities = await _unitOfWork.Reviews.GetByIdsAsync(reviewIds);
                    foreach (var e in entities) _unitOfWork.Reviews.Delete(e);
                }

                var chatIds = await _unitOfWork.ChatMessages.BuildQuery(x => true).Select(x => x.Id).ToListAsync();
                if (chatIds.Count > 0)
                {
                    var entities = await _unitOfWork.ChatMessages.GetByIdsAsync(chatIds);
                    foreach (var e in entities) _unitOfWork.ChatMessages.Delete(e);
                }

                // Chỉ xóa dòng ví gắn với đơn thuê (giữ nguyên Nạp/Rút của người dùng)
                var rentalWalletIds = await _unitOfWork.WalletTransactions
                    .BuildQuery(w => w.RentalId != null || w.Type == WalletTransactionType.PenaltyPayment)
                    .Select(w => w.Id)
                    .ToListAsync();
                if (rentalWalletIds.Count > 0)
                {
                    var entities = await _unitOfWork.WalletTransactions.GetByIdsAsync(rentalWalletIds);
                    foreach (var e in entities) _unitOfWork.WalletTransactions.Delete(e);
                }

                // Chỉ xóa thông báo gắn với đơn thuê / đánh giá / chat (giữ nguyên thông báo tài khoản, duyệt đồ, nạp/rút)
                var rentalNotifIds = await _unitOfWork.Notifications
                    .BuildQuery(n =>
                        n.Type == NotificationType.RentalRequest ||
                        n.Type == NotificationType.RentalApproved ||
                        n.Type == NotificationType.RentalRejected ||
                        n.Type == NotificationType.Payment ||
                        n.Type == NotificationType.ReturnReminder ||
                        n.Type == NotificationType.Review ||
                        n.Type == NotificationType.Chat ||
                        (n.Type == NotificationType.System &&
                            (n.Message.Contains("Đơn #") || n.Message.Contains("đơn #"))))
                    .Select(n => n.Id)
                    .ToListAsync();
                if (rentalNotifIds.Count > 0)
                {
                    var entities = await _unitOfWork.Notifications.GetByIdsAsync(rentalNotifIds);
                    foreach (var e in entities) _unitOfWork.Notifications.Delete(e);
                }

                // Xóa toàn bộ đơn thuê
                if (rentalRows.Count > 0)
                {
                    var rentals = await _unitOfWork.Rentals.GetByIdsAsync(rentalRows.Select(r => r.Id));
                    foreach (var r in rentals) _unitOfWork.Rentals.Delete(r);
                }

                // 3. Đưa các món đồ đang Rented về lại Available (giữ nguyên 100% Items & ItemImages)
                var rentedItemIds = await _unitOfWork.Items
                    .BuildQuery(i => i.Status == ItemStatus.Rented)
                    .Select(i => i.Id)
                    .ToListAsync();
                if (rentedItemIds.Count > 0)
                {
                    var items = await _unitOfWork.Items.GetByIdsAsync(rentedItemIds);
                    foreach (var item in items) item.Status = ItemStatus.Available;
                }

                // 4. Reset nợ phạt vượt cọc & đếm lỗi chậm giao trên ApplicationUser
                var usersToReset = await _userManager.Users
                    .Where(u => u.UnpaidPenaltyAmount > 0 || u.OwnerFaultCancelCount > 0)
                    .ToListAsync();
                foreach (var u in usersToReset)
                {
                    u.UnpaidPenaltyAmount = 0;
                    u.OwnerFaultCancelCount = 0;
                    await _userManager.UpdateAsync(u);
                }

                await _auditLogService.RecordAsync(
                    "DevCleanupTestRentals",
                    "Rental",
                    null,
                    $"[Dev] Dọn sạch {deletedRentals} đơn thuê test và {imageUrls.Count} ảnh biên bản/khiếu nại (giữ nguyên danh mục, đồ, tài khoản, cài đặt).",
                    ipAddress,
                    adminId);

                await _unitOfWork.SaveChangesAsync();
                await _unitOfWork.CommitTransactionAsync();
            }
            catch
            {
                await _unitOfWork.RollbackTransactionAsync();
                throw;
            }

            return (deletedRentals, imageUrls.ToList());
        }

        // =========================
        // CHAT TRONG ĐƠN THUÊ (Chống giao dịch ngầm qua SĐT trước khi thanh toán)
        // =========================
        private static readonly Regex PhonePatternInChat = new(
            @"(?<!\d)(?:\+?84[\s.\-]*)?\d(?:[\s.\-]*\d){8,10}(?!\d)",
            RegexOptions.Compiled);

        public async Task<List<ChatMessageDto>> GetMessagesAsync(int rentalId, string userId)
        {
            var rental = await _unitOfWork.Rentals
                .BuildQuery(r => r.Id == rentalId)
                .Include(r => r.Item)
                .FirstOrDefaultAsync()
                ?? throw new ArgumentException("Đơn thuê không tồn tại.");

            if (rental.RenterId != userId && rental.Item.OwnerId != userId)
            {
                throw new UnauthorizedAccessException();
            }

            var messages = await _unitOfWork.ChatMessages
                .BuildQuery(m => m.RentalId == rentalId)
                .Include(m => m.Sender)
                .OrderBy(m => m.CreatedAt)
                .Select(m => new ChatMessageDto
                {
                    ChatMessageId = m.Id,
                    RentalId = m.RentalId,
                    SenderId = m.SenderId,
                    SenderName = m.Sender.FullName,
                    IsMine = m.SenderId == userId,
                    Content = m.Content,
                    CreatedAt = m.CreatedAt
                })
                .ToListAsync();

            return messages;
        }

        public async Task<ChatMessageDto> SendMessageAsync(int rentalId, string userId, string content)
        {
            var rental = await _unitOfWork.Rentals
                .BuildQuery(r => r.Id == rentalId)
                .Include(r => r.Item)
                .FirstOrDefaultAsync()
                ?? throw new ArgumentException("Đơn thuê không tồn tại.");

            bool isOwner = rental.Item.OwnerId == userId;
            bool isRenter = rental.RenterId == userId;

            if (!isOwner && !isRenter)
            {
                throw new UnauthorizedAccessException();
            }

            string text = (content ?? string.Empty).Trim();
            if (text.Length == 0)
            {
                throw new ArgumentException("Vui lòng nhập nội dung tin nhắn.");
            }

            if (text.Length > 1000)
            {
                text = text[..1000];
            }

            // Chống giao dịch ngầm ngoài luồng: khi đơn chưa thanh toán vào Ví tạm giữ (Pending/Approved),
            // tự động che chuỗi số điện thoại trong nội dung tin nhắn
            if (rental.Status == RentalStatus.Pending || rental.Status == RentalStatus.Approved)
            {
                text = PhonePatternInChat.Replace(text, "[SĐT ẩn trước khi thanh toán]");
                if (text.Length > 1000) text = text[..1000];
            }

            var message = new ChatMessage
            {
                RentalId = rentalId,
                SenderId = userId,
                Content = text,
                CreatedAt = DateTime.UtcNow
            };

            await _unitOfWork.ChatMessages.AddAsync(message);

            var sender = await _userManager.FindByIdAsync(userId);
            string senderName = sender?.FullName ?? (isOwner ? "Chủ đồ" : "Người thuê");
            string recipientId = isOwner ? rental.RenterId : rental.Item.OwnerId;
            string preview = text.Length > 80 ? text[..80] + "…" : text;

            await _notificationService.AddAsync(
                recipientId,
                NotificationType.Chat,
                $"Tin nhắn mới · Đơn #{rental.Id}",
                $"{senderName}: {preview}");

            await _unitOfWork.SaveChangesAsync();

            return new ChatMessageDto
            {
                ChatMessageId = message.Id,
                RentalId = message.RentalId,
                SenderId = message.SenderId,
                SenderName = senderName,
                IsMine = true,
                Content = message.Content,
                CreatedAt = message.CreatedAt
            };
        }

        private static DateTime VietnamToday(DateTime utcNow) => utcNow.AddHours(7).Date;

        private static DeliveryMethod EffectiveReturnMethod(Rental r) =>
            r.ReturnDeliveryMethod == DeliveryMethod.Ghn
                ? DeliveryMethod.Ghn
                : (r.ReturnDeliveryMethod == DeliveryMethod.Meetup ? DeliveryMethod.Meetup : r.DeliveryMethod);

        // =========================
        // TRANG QUẢN TRỊ
        // =========================
        public async Task<RentalListViewModel> SearchAsync(string? searchTerm, RentalStatus? status, int page = 1)
        {
            await SyncRentalStatesAsync();

            var query = _unitOfWork.Rentals.BuildQuery(r => true);

            if (!string.IsNullOrWhiteSpace(searchTerm))
            {
                string keyword = searchTerm.Trim();
                int.TryParse(keyword.TrimStart('#'), out int rentalId);

                query = query.Where(r =>
                    r.Id == rentalId ||
                    r.Item.ItemName.Contains(keyword) ||
                    r.Renter.FullName.Contains(keyword) ||
                    r.Item.Owner.FullName.Contains(keyword));
            }

            if (status.HasValue)
                query = query.Where(r => r.Status == status.Value);

            int totalCount = await query.CountAsync();
            const int pageSize = 10;
            page = Math.Clamp(page, 1, Math.Max(1, (totalCount + pageSize - 1) / pageSize));

            var rentals = await query
                .OrderByDescending(r => r.RequestedAt)
                .Skip((page - 1) * pageSize).Take(pageSize)
                .Select(r => new RentalListItemViewModel
                {
                    Id = r.Id,
                    ItemName = r.Item.ItemName,
                    RenterName = r.Renter.FullName,
                    OwnerName = r.Item.Owner.FullName,
                    StartDate = r.StartDate,
                    EndDate = r.EndDate,
                    TotalPrice = r.TotalPrice,
                    Status = r.Status,
                    RequestedAt = r.RequestedAt
                })
                .ToListAsync();

            return new RentalListViewModel
            {
                SearchTerm = searchTerm,
                Status = status,
                Rentals = rentals,
                Page = page, PageSize = pageSize, TotalCount = totalCount
            };
        }

        public async Task<RentalDetailsViewModel?> GetDetailsAsync(int id)
        {
            bool isGhnDevMode = _shippingService.IsDevEnvironment;

            return await _unitOfWork.Rentals
                .BuildQuery(r => r.Id == id)
                .Select(r => new RentalDetailsViewModel
                {
                    Id = r.Id,
                    ItemName = r.Item.ItemName,
                    CategoryName = r.Item.Category.CategoryName,

                    RenterName = r.Renter.FullName,
                    RenterEmail = r.Renter.Email,
                    RenterPhone = r.Renter.PhoneNumber,
                    RenterCitizenIdNumber = r.Renter.CitizenIdNumber,
                    RenterIdentityStatus = r.Renter.IdentityStatus,
                    RenterUnpaidPenaltyAmount = r.Renter.UnpaidPenaltyAmount,

                    OwnerName = r.Item.Owner.FullName,
                    OwnerEmail = r.Item.Owner.Email,
                    OwnerPhone = r.Item.Owner.PhoneNumber,

                    StartDate = r.StartDate,
                    EndDate = r.EndDate,
                    PricePerDay = r.PricePerDay,
                    DepositAmount = r.DepositAmount,
                    TotalPrice = r.TotalPrice,
                    RequestNote = r.RequestNote,
                    Status = r.Status,

                    RequestedAt = r.RequestedAt,
                    ApprovedAt = r.ApprovedAt,
                    ReceivedAt = r.ReceivedAt,
                    ReturnedAt = r.ReturnedAt,
                    CompletedAt = r.CompletedAt,

                    DamageAmount = r.DamageAmount,
                    DamageNote = r.DamageNote,
                    DamageClaimedAt = r.DamageClaimedAt,
                    DisputeReason = r.DisputeReason,
                    DisputedAt = r.DisputedAt,
                    DisputeType = r.DisputeType,
                    HiddenDefectReportedAt = r.HiddenDefectReportedAt,
                    DisputeEvidenceUrls = r.DisputeEvidenceUrls,
                    ResolutionNote = r.ResolutionNote,
                    ItemKnownDefects = r.Item.KnownDefects,
                    CancelReason = r.CancelReason,
                    DeliveryMethod = r.DeliveryMethod,
                    ShipToText = r.DeliveryMethod == DeliveryMethod.Ghn
                        ? r.ShipToName + " · " + r.ShipToPhone + " · " + r.ShipToAddress + ", " + r.ShipToAreaText
                        : null,
                    ShippingOrderCode = r.ShippingOrderCode,
                    ShippingFee = r.ShippingFee,
                    ReturnDeliveryMethod = r.ReturnDeliveryMethod == DeliveryMethod.Ghn
                        ? DeliveryMethod.Ghn
                        : (r.ReturnDeliveryMethod == DeliveryMethod.Meetup ? DeliveryMethod.Meetup : r.DeliveryMethod),
                    ReturnShippingOrderCode = r.ReturnShippingOrderCode,
                    ReturnShippingFee = r.ReturnShippingFee,
                    ReturnPickedAt = r.ReturnPickedAt,
                    ReturnDeliveredAt = r.ReturnDeliveredAt,
                    OwnerConfirmedReturnAt = r.OwnerConfirmedReturnAt,
                    IsGhnDevMode = isGhnDevMode,
                    LateDays = r.LateDays,
                    LateFee = r.LateFee,
                    EarlyReturnRefund = r.EarlyReturnRefund,
                    PendingExtensionEndDate = r.PendingExtensionEndDate,
                    PendingExtensionAmount = r.PendingExtensionAmount,
                    ExceedDepositPenalty = r.ExceedDepositPenalty,
                    ShiftedDays = r.ShiftedDays,
                    LateDeliveryRefund = r.LateDeliveryRefund,
                    DiscountPercent = r.DiscountPercent,
                    DiscountAmount = r.DiscountAmount,

                    Payments = r.Payments
                        .OrderBy(p => p.CreatedAt)
                        .Select(p => new PaymentViewModel
                        {
                            Id = p.Id,
                            RentalId = p.RentalId,
                            Amount = p.Amount,
                            PaymentType = p.PaymentType,
                            PaymentMethod = p.PaymentMethod,
                            Status = p.Status,
                            TransactionCode = p.TransactionCode,
                            PaidAt = p.PaidAt,
                            CreatedAt = p.CreatedAt
                        })
                        .ToList(),

                    ConditionReports = r.ConditionReports
                        .OrderBy(c => c.CreatedAt)
                        .Select(c => new ConditionReportViewModel
                        {
                            Id = c.Id,
                            ReportType = c.ReportType,
                            Condition = c.Condition,
                            Description = c.Description,
                            CreatedByName = c.CreatedByUser.FullName,
                            CreatedAt = c.CreatedAt,
                            ImageUrls = c.Images.Select(i => i.ImageUrl).ToList(),
                            AiSummary = c.AiSummary,
                            AiDamages = c.AiDamages,
                            AiSuggestedCondition = c.AiSuggestedCondition,
                            AiNewDamageFound = c.AiNewDamageFound,
                            AiSameItem = c.AiSameItem,
                            SuspectedSwap = c.SuspectedSwap,
                            AiSuggestedDeduction = c.AiSuggestedDeduction
                        })
                        .ToList()
                })
                .FirstOrDefaultAsync();
        }

        // =========================
        // COMMON QUERY
        // =========================
        private IQueryable<Rental> RentalQuery()
        {
            return _unitOfWork.Rentals
                .BuildQuery(r => true)

                .Include(r => r.Item)
                    .ThenInclude(i => i.Owner)

                .Include(r => r.Item)
                    .ThenInclude(i => i.Images)

                .Include(r => r.Item)
                    .ThenInclude(i => i.Category)

                .Include(r => r.Renter);
        }

        // Lấy rental (có tracking) kèm Item để kiểm tra chủ đồ và cập nhật trạng thái
        private static bool IsRentable(ItemStatus status) =>
            status == ItemStatus.Available || status == ItemStatus.Rented;

        private async Task<Rental?> GetRentalWithItemAsync(int rentalId)
        {
            var rental = await _unitOfWork.Rentals.GetByIdAsync(rentalId);

            if (rental == null)
            {
                return null;
            }

            // EF tự gắn rental.Item khi Item được load vào cùng DbContext
            await _unitOfWork.Items.GetByIdAsync(rental.ItemId);

            return rental;
        }

        // =========================
        // GET DTO INTERNAL
        // =========================
        private async Task<RentalDto?> GetRentalDtoAsync(
            int rentalId)
        {
            var rental = await RentalQuery()
                .FirstOrDefaultAsync(r =>
                    r.Id == rentalId);

            if (rental == null)
            {
                return null;
            }

            return ToDto(rental, await _settingService.GetAsync());
        }

        // Dòng sổ ví, ghi nhận ngay (Completed). Chưa lưu: hàm gọi tự SaveChanges.
        private async Task AddWalletEntryAsync(
            string userId,
            decimal amount,
            WalletTransactionType type,
            int rentalId,
            string note)
        {
            await _unitOfWork.WalletTransactions.AddAsync(new WalletTransaction
            {
                UserId = userId,
                Amount = amount,
                Type = type,
                Status = WalletTransactionStatus.Completed,
                RentalId = rentalId,
                Note = note,
                ProcessedAt = DateTime.UtcNow
            });
        }

        // Ghi vào bảng Payment để trang Admin (chi tiết đơn) thấy lịch sử thanh toán
        private async Task AddPaymentAsync(
            int rentalId,
            decimal amount,
            PaymentType type)
        {
            await _unitOfWork.Payments.AddAsync(new Payment
            {
                RentalId = rentalId,
                Amount = amount,
                PaymentType = type,
                PaymentMethod = PaymentMethod.Wallet,
                Status = PaymentStatus.Paid,
                PaidAt = DateTime.UtcNow
            });
        }

        // =========================
        // ENTITY -> DTO
        // =========================
        private static RentalDto ToDto(
            Rental rental,
            RentMateSettings settings)
        {
            // Chống giao dịch ngầm ngoài luồng: chỉ lộ SĐT thật từ WaitingForPickup trở đi (đã thanh toán qua Ví tạm giữ)
            bool revealPhones = rental.Status != RentalStatus.Pending && rental.Status != RentalStatus.Approved;

            return new RentalDto
            {
                RentalId = rental.Id,

                ItemId = rental.ItemId,
                ItemName = rental.Item.ItemName,
                ItemImageUrl = rental.Item.Images
                    .OrderByDescending(img => img.IsPrimary).ThenBy(img => img.Id)
                    .Select(img => img.ImageUrl)
                    .FirstOrDefault(),
                CategoryName = rental.Item.Category?.CategoryName ?? string.Empty,

                RenterId = rental.RenterId,
                RenterName = rental.Renter.FullName,
                RenterPhone = revealPhones ? rental.Renter.PhoneNumber : null,

                OwnerId = rental.Item.OwnerId,
                OwnerName = rental.Item.Owner.FullName,
                OwnerPhone = revealPhones ? rental.Item.Owner.PhoneNumber : null,

                StartDate = rental.StartDate,
                EndDate = rental.EndDate,

                PricePerDay = rental.PricePerDay,
                DepositAmount = rental.DepositAmount,
                TotalPrice = rental.TotalPrice,

                Status = rental.Status.ToString(),

                RequestNote = rental.RequestNote,
                RequestedAt = rental.RequestedAt,
                ApprovedAt = rental.ApprovedAt,
                ReceivedAt = rental.ReceivedAt,
                ReturnedAt = rental.ReturnedAt,
                CompletedAt = rental.CompletedAt,

                DamageAmount = rental.DamageAmount,
                DamageNote = rental.DamageNote,
                DamageClaimedAt = rental.DamageClaimedAt,
                DisputeReason = rental.DisputeReason,
                DisputeType = rental.DisputeType,
                HiddenDefectReportedAt = rental.HiddenDefectReportedAt,
                DisputeEvidenceUrls = string.IsNullOrWhiteSpace(rental.DisputeEvidenceUrls)
                    ? new List<string>()
                    : rental.DisputeEvidenceUrls.Split('\n', StringSplitOptions.RemoveEmptyEntries).ToList(),
                ResolutionNote = rental.ResolutionNote,
                CancelReason = rental.CancelReason,

                DeliveryMethod = rental.DeliveryMethod.ToString(),
                ShipToName = rental.ShipToName,
                ShipToPhone = revealPhones ? rental.ShipToPhone : MaskPhone(rental.ShipToPhone),
                ShipToAddress = rental.ShipToAddress,
                ShipToAreaText = rental.ShipToAreaText,
                ShippingOrderCode = rental.ShippingOrderCode,
                ShippingFee = rental.ShippingFee,
                ExpectedDeliveryAt = rental.ExpectedDeliveryAt,
                ReturnDeliveryMethod = EffectiveReturnMethod(rental).ToString(),
                ReturnShippingOrderCode = rental.ReturnShippingOrderCode,
                ReturnShippingFee = rental.ReturnShippingFee,
                ReturnShippingCreatedAt = rental.ReturnShippingCreatedAt,
                ReturnPickedAt = rental.ReturnPickedAt,
                ReturnDeliveredAt = rental.ReturnDeliveredAt,
                OwnerConfirmedReturnAt = rental.OwnerConfirmedReturnAt,
                LateDays = rental.LateDays,
                LateFee = rental.LateFee,
                EarlyReturnRefund = rental.EarlyReturnRefund,
                ExceedDepositPenalty = rental.ExceedDepositPenalty,
                PendingExtensionEndDate = rental.PendingExtensionEndDate,
                PendingExtensionAmount = rental.PendingExtensionAmount,
                CanCancelOwnerDelayed = rental.Status == RentalStatus.WaitingForPickup
                    && string.IsNullOrWhiteSpace(rental.ShippingOrderCode)
                    && DateTime.UtcNow >= rental.StartDate.Date.AddDays(1).AddHours(-7),
                ShiftedDays = rental.ShiftedDays,
                LateDeliveryRefund = rental.LateDeliveryRefund,
                DiscountPercent = rental.DiscountPercent,
                DiscountAmount = rental.DiscountAmount,

                PlatformFeePercent = rental.PlatformFeeRate * 100,

                InspectionDeadline = rental.Status == RentalStatus.Rented
                    ? rental.ReceivedAt?.AddHours(settings.InspectionWindowHours)
                    : null,
                OwnerInspectionDeadline = rental.Status == RentalStatus.Returned
                    ? (EffectiveReturnMethod(rental) == DeliveryMethod.Ghn
                        ? (rental.ReturnDeliveredAt ?? rental.OwnerConfirmedReturnAt)?.AddDays(settings.OwnerInspectionDays)
                        : (rental.OwnerConfirmedReturnAt ?? rental.ReturnedAt)?.AddDays(settings.OwnerInspectionDays))
                    : null,
                RenterResponseDeadline = rental.Status == RentalStatus.DamageClaimed
                    ? rental.DamageClaimedAt?.AddDays(settings.RenterResponseDays)
                    : null
            };
        }

        private static string? MaskPhone(string? phone)
        {
            if (string.IsNullOrWhiteSpace(phone))
                return null;
            string p = phone.Trim();
            return p.Length <= 4 ? "****" : p[..3] + "****" + p[^3..];
        }
    }
}
