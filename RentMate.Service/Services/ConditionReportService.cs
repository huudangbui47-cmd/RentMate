using Microsoft.EntityFrameworkCore;
using RentMate.Core.Enums;
using RentMate.Core.Interfaces.Persistence;
using RentMate.Core.Models;
using RentMate.Service.DTOs.ConditionReports;
using RentMate.Service.Interfaces;

namespace RentMate.Service.Services
{
    public class ConditionReportService
        : IConditionReportService
    {
        private readonly IUnitOfWork _unitOfWork;
        private readonly IConditionAiService _aiService;
        private readonly INotificationService _notificationService;
        private readonly ISystemSettingService _settingService;

        public ConditionReportService(
            IUnitOfWork unitOfWork,
            IConditionAiService aiService,
            INotificationService notificationService,
            ISystemSettingService settingService)
        {
            _settingService = settingService;
            _unitOfWork = unitOfWork;
            _aiService = aiService;
            _notificationService = notificationService;
        }

        // =========================
        // CREATE REPORT
        // Chủ đồ: lúc giao (BeforeRental) và lúc nhận lại (AfterRental).
        // Người thuê: lúc nhận đồ (RenterReceived), bắt buộc trước khi bấm "Đã nhận đồ".
        // =========================
        public async Task<ConditionReportDto> CreateAsync(
            int rentalId,
            CreateConditionReportDto dto,
            string userId,
            List<string> imageUrls,
            List<ReportImageFile> images,
            List<ReportImageFile> referenceImages,
            List<ReportImageFile> listingImages)
        {
            var rental = await _unitOfWork.Rentals
                .BuildQuery(r => r.Id == rentalId)
                .Include(r => r.Item)
                .FirstOrDefaultAsync();

            if (rental == null)
            {
                throw new ArgumentException("Đơn thuê không tồn tại.");
            }

            if (!Enum.IsDefined(typeof(ConditionReportType), dto.ReportType))
            {
                throw new ArgumentException("Loại biên bản không hợp lệ.");
            }

            var type = dto.ReportType;
            bool isOwner = rental.Item.OwnerId == userId;
            bool isRenter = rental.RenterId == userId;
            bool isRenterReport = type == ConditionReportType.RenterReceived || type == ConditionReportType.RenterReturned;

            if (isRenterReport ? !isRenter : !isOwner)
            {
                throw new UnauthorizedAccessException(type switch
                {
                    ConditionReportType.RenterReceived => "Chỉ người thuê mới lập được biên bản lúc nhận đồ.",
                    ConditionReportType.RenterReturned => "Chỉ người thuê mới lập được biên bản đóng gói gửi trả.",
                    _ => "Chỉ chủ đồ mới lập được biên bản này."
                });
            }

            if (!Enum.IsDefined(typeof(ItemCondition), dto.Condition))
            {
                throw new ArgumentException("Tình trạng đồ không hợp lệ.");
            }

            if (imageUrls.Count == 0)
            {
                throw new ArgumentException("Cần chụp ít nhất 1 ảnh món đồ.");
            }

            // Số ảnh tối đa theo cài đặt hệ thống
            int maxImages = (await _settingService.GetAsync()).MaxReportImages;

            if (imageUrls.Count > maxImages)
            {
                throw new ArgumentException($"Mỗi biên bản tối đa {maxImages} ảnh.");
            }

            var existingTypes = await _unitOfWork.ConditionReports
                .BuildQuery(c => c.RentalId == rentalId)
                .Select(c => c.ReportType)
                .ToListAsync();

            if (existingTypes.Contains(type))
            {
                throw new InvalidOperationException("Biên bản này đã được lập rồi.");
            }

            bool isGhn = rental.DeliveryMethod == DeliveryMethod.Ghn;
            bool isReturnGhn = rental.ReturnDeliveryMethod == DeliveryMethod.Ghn ||
                               (rental.ReturnDeliveryMethod == 0 && isGhn);

            // Thống nhất 2 biên bản cho Meetup (RenterReceived, AfterRental) và 4 biên bản cho GHN
            switch (type)
            {
                case ConditionReportType.BeforeRental when !isGhn:
                    throw new InvalidOperationException(
                        "Đơn gặp trực tiếp chỉ cần 2 biên bản (lúc người thuê nhận và lúc chủ đồ nhận lại). Không cần chủ đồ lập biên bản trước khi giao.");

                case ConditionReportType.BeforeRental
                    when rental.Status != RentalStatus.Approved && rental.Status != RentalStatus.WaitingForPickup:
                    throw new InvalidOperationException(
                        "Biên bản lúc giao GHN chỉ lập được sau khi duyệt và trước khi người thuê nhận hàng.");

                case ConditionReportType.RenterReceived when rental.Status != RentalStatus.WaitingForPickup:
                    throw new InvalidOperationException(
                        "Biên bản lúc nhận chỉ lập được khi đơn đã thanh toán và bạn chưa bấm Đã nhận đồ.");

                case ConditionReportType.RenterReceived when isGhn && !existingTypes.Contains(ConditionReportType.BeforeRental):
                    throw new InvalidOperationException(
                        "Chủ đồ chưa chụp ảnh biên bản lúc giao hàng GHN. Đừng nhận hàng khi chưa có biên bản này.");

                case ConditionReportType.RenterReturned when !isReturnGhn:
                    throw new InvalidOperationException(
                        "Đơn gặp trực tiếp không cần biên bản đóng gói gửi trả; nếu muốn gửi trả qua GHN hãy chuyển chiều trả sang GHN trước.");

                case ConditionReportType.RenterReturned
                    when rental.Status != RentalStatus.Rented && rental.Status != RentalStatus.Overdue:
                    throw new InvalidOperationException(
                        "Biên bản đóng gói gửi trả GHN chỉ lập được khi bạn đang thuê hoặc quá hạn chuẩn bị gửi trả.");

                case ConditionReportType.AfterRental when rental.Status != RentalStatus.Returned:
                    throw new InvalidOperationException(
                        "Biên bản lúc nhận lại chỉ lập được khi người thuê đã trả đồ.");
            }

            // Mốc so sánh theo loại biên bản
            string? referenceSummary = type switch
            {
                ConditionReportType.RenterReceived => await GetSummaryAsync(rentalId, ConditionReportType.BeforeRental),
                ConditionReportType.RenterReturned =>
                    await GetSummaryAsync(rentalId, ConditionReportType.RenterReceived)
                    ?? await GetSummaryAsync(rentalId, ConditionReportType.BeforeRental),
                ConditionReportType.AfterRental =>
                    await GetSummaryAsync(rentalId, ConditionReportType.RenterReturned)
                    ?? await GetSummaryAsync(rentalId, ConditionReportType.RenterReceived)
                    ?? await GetSummaryAsync(rentalId, ConditionReportType.BeforeRental),
                _ => null
            };

            // AI xem ảnh. Lỗi hoặc chưa bật thì vẫn lưu biên bản, chỉ thiếu phần AI.
            var ai = await _aiService.AnalyzeAsync(new ConditionAiRequest
            {
                Mode = type,
                ItemName = rental.Item.ItemName,
                KnownDefects = rental.Item.KnownDefects,
                ReportedCondition = ConditionAiService.ConditionName((int)dto.Condition),
                Description = dto.Description,
                DepositAmount = rental.DepositAmount,
                Images = images,
                ReferenceImages = referenceImages,
                ReferenceSummary = referenceSummary,
                ListingImages = listingImages
            });

            // Phân tách chống lạm dụng AI:
            // - Bước NGƯỜI GỬI đóng gói đi (BeforeRental, RenterReturned):
            //   + Nếu AI đang bật nhưng gọi AI lỗi hết sau khi retry → báo thử lại sau vài giây, không để lọt đồ sai!
            //   + Nếu AI báo khác món → CHẶN lưu để chụp lại đúng đồ.
            // - Bước NGƯỜI NHẬN mở hộp kiểm hàng (RenterReceived, AfterRental): AI báo khác món → VẪN CHO LƯU làm bằng chứng,
            //   đánh dấu SuspectedSwap = true và tự động chuyển đơn sang Disputed (khóa tiền tạm giữ) để Admin phân xử!
            bool isSenderPackingStep = type == ConditionReportType.BeforeRental || type == ConditionReportType.RenterReturned;
            bool suspectedSwap = false;

            if (isSenderPackingStep && _aiService.IsEnabled && ai == null)
            {
                throw new InvalidOperationException(
                    "Hệ thống AI đối chiếu ảnh đang bận tạm thời (quá tải giới hạn). Vui lòng đợi vài giây rồi bấm Lưu biên bản lại để đảm bảo kiểm tra đúng món đồ.");
            }

            if (ai != null && !ai.SameItem)
            {
                string detail = string.IsNullOrWhiteSpace(ai.Summary) ? "" : $" ({ai.Summary.Trim()})";

                if (isSenderPackingStep)
                {
                    string message = type == ConditionReportType.BeforeRental
                        ? $"AI phát hiện ảnh chụp lúc giao không khớp với món đồ đã đăng{detail}. Vui lòng chụp lại đúng món đồ."
                        : $"AI phát hiện ảnh chụp lúc đóng gói gửi trả không khớp với món đồ đã nhận{detail}. Vui lòng chụp lại đúng món đồ trước khi gửi trả.";

                    throw new InvalidOperationException(message);
                }

                suspectedSwap = true;
            }

            // Chống bấm đúp khi AI đang phân tích (mất vài giây): kiểm tra lại lần nữa trước khi lưu DB
            bool duplicateSubmitted = await _unitOfWork.ConditionReports
                .BuildQuery(c => c.RentalId == rentalId && c.ReportType == type)
                .AnyAsync();

            if (duplicateSubmitted)
            {
                throw new InvalidOperationException("Biên bản này vừa được lưu, vui lòng không bấm nhiều lần.");
            }

            var report = new ConditionReport
            {
                RentalId = rentalId,
                CreatedByUserId = userId,
                ReportType = type,
                Condition = dto.Condition,
                Description = dto.Description?.Trim(),
                SuspectedSwap = suspectedSwap,
                CreatedAt = DateTime.UtcNow
            };

            if (ai != null)
            {
                report.AiSummary = Truncate(ai.Summary, 1000);
                report.AiDamages = ai.Damages.Count == 0 ? null : Truncate(string.Join("\n", ai.Damages), 2000);
                report.AiSuggestedCondition = (ItemCondition)ai.SuggestedCondition;
                report.AiSameItem = ai.SameItem;
                report.AiAnalyzedAt = DateTime.UtcNow;

                if (type != ConditionReportType.BeforeRental)
                {
                    report.AiNewDamageFound = ai.NewDamageFound;
                }

                if (type == ConditionReportType.AfterRental)
                {
                    // Làm tròn tới nghìn đồng, không vượt tiền cọc
                    report.AiSuggestedDeduction = Math.Min(
                        rental.DepositAmount,
                        Math.Round(rental.DepositAmount * ai.SuggestedDeductionPercent / 100m / 1000m, 0) * 1000m);
                }
            }

            foreach (var imageUrl in imageUrls)
            {
                report.Images.Add(new ConditionReportImage
                {
                    ImageUrl = imageUrl,
                    CreatedAt = DateTime.UtcNow
                });
            }

            await _unitOfWork.ConditionReports.AddAsync(report);

            // Khi chủ đồ chụp biên bản nhận lại (AfterRental), đồng thời xác nhận đã cầm lại hàng trên tay
            if (type == ConditionReportType.AfterRental)
            {
                var trackedForReturn = await _unitOfWork.Rentals.GetByIdAsync(rentalId);
                if (trackedForReturn != null)
                {
                    trackedForReturn.OwnerConfirmedReturnAt ??= DateTime.UtcNow;
                    if (isReturnGhn)
                        trackedForReturn.ReturnDeliveredAt ??= DateTime.UtcNow;
                }
            }

            string itemText = $"Đơn #{rental.Id} '{rental.Item.ItemName}'";

            if (suspectedSwap)
            {
                // Lấy entity có tracking để chuyển trạng thái đơn sang Disputed trong cùng một lần SaveChanges
                var trackedRental = await _unitOfWork.Rentals.GetByIdAsync(rentalId);

                if (trackedRental != null)
                {
                    string stageLabel = type == ConditionReportType.RenterReceived ? "lúc người thuê nhận đồ" : "lúc chủ đồ nhận lại đồ";
                    string aiDetail = string.IsNullOrWhiteSpace(ai?.Summary) ? "" : $" AI ghi nhận: {ai!.Summary.Trim()}";
                    string swapReason = $"Cảnh báo nghi giao sai / tráo hàng {stageLabel}.{aiDetail}";

                    trackedRental.Status = RentalStatus.Disputed;
                    trackedRental.DisputeType = "SuspectedSwap";
                    trackedRental.DisputedAt = DateTime.UtcNow;
                    trackedRental.DisputeReason = Truncate(swapReason, 1000);
                }

                string alertTitle = "Cảnh báo nghi giao sai / tráo hàng";
                string alertBody =
                    $"{itemText}: biên bản đã được lưu làm bằng chứng và AI phát hiện đồ trong ảnh có thể KHÁC món gốc. " +
                    "Đơn đã tự động chuyển sang Tranh chấp và khóa tiền trong Ví tạm giữ để Quản trị viên xác minh, phân xử.";

                await _notificationService.AddAsync(rental.Item.OwnerId, NotificationType.System, alertTitle, alertBody);
                await _notificationService.AddAsync(rental.RenterId, NotificationType.System, alertTitle, alertBody);
            }
            else
            {
                switch (type)
                {
                    case ConditionReportType.BeforeRental:
                        await _notificationService.AddAsync(rental.RenterId, NotificationType.System,
                            "Chủ đồ đã chụp biên bản lúc giao GHN",
                            $"{itemText}: chủ đồ đã chụp ảnh biên bản trước khi gửi hàng GHN. Khi nhận hàng, hãy chụp ảnh đối chiếu rồi mới bấm Đã nhận đồ.");
                        break;

                    case ConditionReportType.RenterReceived:
                        await _notificationService.AddAsync(rental.Item.OwnerId, NotificationType.System,
                            "Người thuê đã chụp ảnh lúc nhận đồ",
                            $"{itemText}: người thuê đã chụp ảnh đối chiếu lúc nhận đồ.");
                        break;

                    case ConditionReportType.RenterReturned:
                        await _notificationService.AddAsync(rental.Item.OwnerId, NotificationType.System,
                            "Người thuê đã chụp ảnh đóng gói trả GHN",
                            $"{itemText}: người thuê đã chụp biên bản tình trạng đồ trước khi gửi trả qua GHN. Vào Đơn thuê để xem.");
                        break;

                    default:
                        await _notificationService.AddAsync(rental.RenterId, NotificationType.System,
                            "Chủ đồ đã lập biên bản nhận lại",
                            $"{itemText}: chủ đồ đã chụp ảnh lúc nhận lại đồ. Vào Đơn thuê để xem.");
                        break;
                }
            }

            await _unitOfWork.SaveChangesAsync();

            return await GetDtoAsync(report.Id);
        }

        public async Task<(List<string> ReportImages, List<string> ListingImages)> GetReferenceImageUrlsAsync(
            int rentalId, ConditionReportType reportType)
        {
            // Mốc so sánh theo loại biên bản đang lập
            var reportImages = new List<string>();

            switch (reportType)
            {
                case ConditionReportType.RenterReceived:
                    reportImages = await GetReportImagesAsync(rentalId, ConditionReportType.BeforeRental);
                    break;

                case ConditionReportType.RenterReturned:
                    reportImages = await GetReportImagesAsync(rentalId, ConditionReportType.RenterReceived);
                    if (reportImages.Count == 0)
                        reportImages = await GetReportImagesAsync(rentalId, ConditionReportType.BeforeRental);
                    break;

                case ConditionReportType.AfterRental:
                    reportImages = await GetReportImagesAsync(rentalId, ConditionReportType.RenterReturned);
                    if (reportImages.Count == 0)
                        reportImages = await GetReportImagesAsync(rentalId, ConditionReportType.RenterReceived);
                    if (reportImages.Count == 0)
                        reportImages = await GetReportImagesAsync(rentalId, ConditionReportType.BeforeRental);
                    break;
            }

            // Gửi kèm ảnh tin đăng ở cả 3 giai đoạn (tối đa 3 ảnh) để AI luôn đối chiếu đúng món đồ
            var itemId = await _unitOfWork.Rentals
                .BuildQuery(r => r.Id == rentalId)
                .Select(r => r.ItemId)
                .FirstOrDefaultAsync();

            var listingImages = await _unitOfWork.Items
                .BuildQuery(i => i.Id == itemId)
                .SelectMany(i => i.Images.OrderByDescending(img => img.IsPrimary).Select(img => img.ImageUrl))
                .Take(3)
                .ToListAsync();

            return (reportImages, listingImages);
        }

        private Task<List<string>> GetReportImagesAsync(int rentalId, ConditionReportType type) =>
            _unitOfWork.ConditionReports
                .BuildQuery(c => c.RentalId == rentalId && c.ReportType == type)
                .SelectMany(c => c.Images.Select(i => i.ImageUrl))
                .ToListAsync();

        private Task<string?> GetSummaryAsync(int rentalId, ConditionReportType type) =>
            _unitOfWork.ConditionReports
                .BuildQuery(c => c.RentalId == rentalId && c.ReportType == type)
                .Select(c => c.AiSummary ?? c.Description)
                .FirstOrDefaultAsync();

        // =========================
        // GET REPORTS OF RENTAL
        // =========================
        public async Task<List<ConditionReportDto>> GetByRentalAsync(
            int rentalId,
            string userId)
        {
            var rental = await _unitOfWork.Rentals
                .BuildQuery(r => r.Id == rentalId)
                .Include(r => r.Item)
                .FirstOrDefaultAsync();

            if (rental == null)
            {
                throw new ArgumentException("Đơn thuê không tồn tại.");
            }

            // Chỉ renter và owner được xem
            if (rental.RenterId != userId && rental.Item.OwnerId != userId)
            {
                throw new UnauthorizedAccessException();
            }

            var reports = await _unitOfWork.ConditionReports
                .BuildQuery(c => c.RentalId == rentalId)
                .Include(c => c.Images)
                .OrderBy(c => c.CreatedAt)
                .ToListAsync();

            return reports.Select(ToDto).ToList();
        }

        private async Task<ConditionReportDto> GetDtoAsync(int reportId)
        {
            var report = await _unitOfWork.ConditionReports
                .BuildQuery(c => c.Id == reportId)
                .Include(c => c.Images)
                .FirstAsync();

            return ToDto(report);
        }

        private static string Truncate(string text, int max) =>
            text.Length > max ? text[..max] : text;

        private static ConditionReportDto ToDto(ConditionReport report)
        {
            return new ConditionReportDto
            {
                ConditionReportId = report.Id,
                RentalId = report.RentalId,
                ReportType = report.ReportType.ToString(),
                Condition = report.Condition.ToString(),
                Description = report.Description,
                CreatedByUserId = report.CreatedByUserId,
                CreatedAt = report.CreatedAt,
                ImageUrls = report.Images.Select(i => i.ImageUrl).ToList(),

                AiSummary = report.AiSummary,
                AiDamages = string.IsNullOrWhiteSpace(report.AiDamages)
                    ? new List<string>()
                    : report.AiDamages.Split('\n', StringSplitOptions.RemoveEmptyEntries).ToList(),
                AiSuggestedCondition = report.AiSuggestedCondition?.ToString(),
                AiNewDamageFound = report.AiNewDamageFound,
                AiSameItem = report.AiSameItem,
                SuspectedSwap = report.SuspectedSwap,
                AiSuggestedDeduction = report.AiSuggestedDeduction
            };
        }
    }
}
