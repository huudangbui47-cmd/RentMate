using System.Globalization;
using Microsoft.EntityFrameworkCore;
using Microsoft.Extensions.Caching.Memory;
using RentMate.Core.Interfaces.Persistence;
using RentMate.Core.Models;
using RentMate.Core.ViewModels;
using RentMate.Service.DTOs.Settings;
using RentMate.Service.Interfaces;

namespace RentMate.Service.Services
{
    // Cài đặt hệ thống: quản trị viên sửa trên trang "Cài đặt", nghiệp vụ đọc qua GetAsync().
    // Danh sách cài đặt, giới hạn hợp lệ và giá trị mặc định khai báo ở Definitions bên dưới;
    // database chỉ lưu những giá trị đã được sửa.
    public class SystemSettingService : ISystemSettingService
    {
        private const string CacheKey = "RentMateSettings";

        // Api và AdminSite là 2 tiến trình riêng: sửa ở AdminSite thì Api thấy giá trị mới sau tối đa ngần này
        private static readonly TimeSpan CacheDuration = TimeSpan.FromSeconds(30);

        private const string GroupMoney = "Phí và tiền";
        private const string GroupRental = "Đơn thuê";
        private const string GroupItem = "Đồ và biên bản";
        private const string GroupBank = "Tài khoản nhận tiền nạp ví";
        private const string GroupSupport = "Liên hệ hỗ trợ";
        private const string GroupPolicy = "Quy định cho thuê";

        public const string KeyOwnerPolicy = "Policy.Owner";
        public const string KeyRenterPolicy = "Policy.Renter";
        public const string KeyCompensationPolicy = "Policy.Compensation";

        public const string DefaultOwnerPolicy =
            "1. Mô tả trung thực hiện trạng đồ:\n" +
            "- Chủ đồ phải chụp ảnh thực tế, rõ nét và khai báo đầy đủ mọi vết trầy xước, lỗi nhỏ hoặc giới hạn bên trong (chai pin, phím kẹt, thiếu phụ kiện...) ở mục \"Khuyết điểm có sẵn\".\n" +
            "- Nếu để trống mục Khuyết điểm có sẵn, Chủ đồ cam kết món đồ hoạt động hoàn hảo 100%.\n\n" +
            "2. Phản hồi và giao đồ đúng hẹn:\n" +
            "- Chủ đồ cần duyệt hoặc từ chối yêu cầu thuê trong vòng 24 giờ để không làm lỡ lịch của khách.\n" +
            "- Khi giao đồ, bắt buộc chụp ảnh lập Biên bản trước khi thuê làm mốc đối chiếu.\n\n" +
            "3. Miễn trừ hao mòn tự nhiên & Quyết toán minh bạch:\n" +
            "- Không được yêu cầu bồi thường đối với hao mòn tự nhiên (bụi bẩn lau sạch được, vết xước lông mèo cực nhẹ, suy giảm pin theo thời gian).\n" +
            "- Chỉ giao dịch và nhận thanh toán qua Ví tạm giữ RentMate để được bảo vệ quyền lợi.";

        public const string DefaultRenterPolicy =
            "1. Kiểm tra kỹ trong Khung giờ vàng sau khi nhận đồ:\n" +
            "- Khi nhận đồ, người thuê phải chụp ảnh Biên bản lúc nhận và kiểm tra các tính năng bên trong trong khung giờ vàng (mặc định 4 giờ sau khi nhận).\n" +
            "- Nếu phát hiện đồ sai tin đăng hoặc có lỗi ẩn chưa khai báo, cần báo ngay và lập bằng chứng trong app.\n\n" +
            "2. Bảo quản tài sản & Trả đúng hạn:\n" +
            "- Sử dụng đồ đúng mục đích, không tự ý tháo mở, sửa chữa hoặc cho bên thứ ba thuê lại.\n" +
            "- Trả đồ trễ hạn sẽ bị tính phí phạt trả trễ theo tỷ lệ quy định (mặc định 150% giá thuê/ngày cho mỗi ngày trễ).\n\n" +
            "3. Trả đồ sớm & Thanh toán an toàn:\n" +
            "- Trường hợp trả đồ sớm hơn hạn, người thuê được hoàn đủ 100% tiền thuê của những ngày chưa sử dụng (nếu số ngày thực dùng nhỏ hơn mốc ưu đãi thuê dài ngày thì những ngày đã dùng tính theo giá ngày gốc).\n" +
            "- Tuyệt đối không chuyển tiền mặt/chuyển khoản ngoài hệ thống RentMate; mọi giao dịch ngoài luồng không được bảo vệ cọc.";

        public const string DefaultCompensationPolicy =
            "1. Miễn trừ hao mòn tự nhiên (0 đ):\n" +
            "- Bụi bẩn thông thường có thể vệ sinh, vết xước lông mèo mờ không ảnh hưởng ngoại hình/tính năng, hao mòn tự nhiên khi sử dụng đúng cách.\n\n" +
            "2. Hư hỏng nhẹ / sửa chữa được:\n" +
            "- Tính theo chi phí sửa chữa hoặc thay linh kiện thực tế có hóa đơn/báo giá minh bạch từ trung tâm uy tín.\n\n" +
            "3. Thiếu phụ kiện đi kèm:\n" +
            "- Tính theo giá mua mới phụ kiện tương đương cùng hãng/loại đã ghi trong biên bản giao nhận.\n\n" +
            "4. Hư hỏng nặng, mất đồ hoặc vượt mức tiền cọc:\n" +
            "- Bồi thường theo giá trị thị trường còn lại của món đồ tại thời điểm thuê. Phần vượt tiền cọc sẽ ghi nhận công nợ bồi thường; người thuê phải thanh toán đủ trong Ví mới có thể rút tiền hoặc tiếp tục thuê đồ.\n" +
            "- Mọi tranh chấp sẽ được Quản trị viên phân xử dựa trên ảnh tin đăng, khai báo khuyết điểm và 3 biên bản giao nhận.";

        private sealed record Definition(
            string Key,
            string Group,
            string Label,
            string? Description,
            string? Unit,
            decimal? Min,
            decimal? Max,
            string Default,
            Action<RentMateSettings, string> Apply,
            int MaxLength = 100)
        {
            public bool IsNumber => Min != null;
        }

        private static readonly List<Definition> Definitions = new()
        {
            new("Fee.PlatformPercent", GroupMoney, "Phí nền tảng",
                "Phần trăm RentMate giữ lại trên tiền thuê khi đơn hoàn tất. Chỉ áp dụng cho đơn đặt sau khi đổi, đơn cũ giữ mức phí lúc đặt.",
                "%", 0, 30, "5", (s, v) => s.PlatformFeePercent = Dec(v)),
            new("Wallet.MinAmount", GroupMoney, "Số tiền nạp / rút tối thiểu", null,
                "đ", 1_000, 10_000_000, "10000", (s, v) => s.MinWalletAmount = Int(v)),
            new("Wallet.MaxAmount", GroupMoney, "Số tiền nạp / rút tối đa mỗi lần", null,
                "đ", 100_000, 500_000_000, "50000000", (s, v) => s.MaxWalletAmount = Int(v)),
            new("Wallet.MaxPendingDeposits", GroupMoney, "Số yêu cầu nạp chuyển khoản được chờ cùng lúc",
                "Chống tạo hàng loạt yêu cầu nạp rồi bỏ đó. Nạp qua VNPay không tính.",
                "yêu cầu", 1, 20, "3", (s, v) => s.MaxPendingDeposits = Int(v)),

            new("Rental.MaxDays", GroupRental, "Số ngày thuê tối đa mỗi đơn", null,
                "ngày", 1, 365, "30", (s, v) => s.MaxRentalDays = Int(v)),
            new("Rental.MaxDaysAhead", GroupRental, "Đặt thuê trước tối đa", null,
                "ngày", 1, 365, "90", (s, v) => s.MaxDaysAhead = Int(v)),
            new("Rental.PendingTimeoutHours", GroupRental, "Hạn chủ đồ phản hồi yêu cầu thuê",
                "Thời hạn tối đa chủ đồ cần duyệt hoặc từ chối đơn mới trước khi đơn quá hạn chờ duyệt.",
                "giờ", 1, 168, "24", (s, v) => s.PendingTimeoutHours = Int(v)),
            new("Rental.PaymentTimeoutHours", GroupRental, "Hạn thanh toán sau khi chủ đồ duyệt",
                "Quá hạn mà người thuê chưa thanh toán thì chủ đồ được hủy đơn.",
                "giờ", 1, 168, "24", (s, v) => s.PaymentTimeoutHours = Int(v)),
            new("Rental.InspectionWindowHours", GroupRental, "Khung giờ vàng kiểm tra lỗi ẩn sau khi nhận đồ",
                "Khoảng thời gian ngay sau khi nhận đồ để người thuê test kỹ các lỗi ẩn bên trong.",
                "giờ", 1, 48, "4", (s, v) => s.InspectionWindowHours = Int(v)),
            new("Rental.LateFeePercent", GroupRental, "Tỷ lệ phạt mỗi ngày trả trễ",
                "Phần trăm so với giá thuê/ngày áp dụng cho mỗi ngày người thuê trả đồ trễ hạn.",
                "%", 100, 300, "150", (s, v) => s.LateFeePercent = Int(v)),
            new("Rental.EarlyReturnRefundPercent", GroupRental, "Tỷ lệ hoàn tiền khi trả đồ sớm",
                "Phần trăm tiền thuê của các ngày chưa sử dụng được hoàn lại khi người thuê trả sớm (mặc định 100%).",
                "%", 0, 100, "100", (s, v) => s.EarlyReturnRefundPercent = Int(v)),
            new("Rental.OwnerInspectionDays", GroupRental, "Thời gian chủ đồ kiểm tra đồ trả lại",
                "Quá hạn mà chủ đồ chưa hoàn tất thì người thuê được tự hoàn tất và nhận đủ cọc.",
                "ngày", 1, 14, "3", (s, v) => s.OwnerInspectionDays = Int(v)),
            new("Rental.RenterResponseDays", GroupRental, "Thời gian người thuê phản hồi yêu cầu bồi thường",
                "Quá hạn mà người thuê không đồng ý hay khiếu nại thì chủ đồ được chốt mức đã đề nghị.",
                "ngày", 1, 14, "2", (s, v) => s.RenterResponseDays = Int(v)),

            new("Item.MaxImages", GroupItem, "Số ảnh tối đa mỗi món đồ", null,
                "ảnh", 1, 20, "8", (s, v) => s.MaxItemImages = Int(v)),
            new("Report.MaxImages", GroupItem, "Số ảnh tối đa mỗi biên bản", null,
                "ảnh", 1, 12, "6", (s, v) => s.MaxReportImages = Int(v)),

            new("Bank.BankId", GroupBank, "Mã ngân hàng VietQR",
                "Mã BIN hoặc tên viết tắt theo VietQR (vd. 970436 hoặc VCB), dùng để tạo mã QR chuyển khoản. Để trống thì app chỉ hiện thông tin chuyển khoản, không có mã QR.",
                null, null, null, "", (s, v) => s.BankId = Text(v), 20),
            new("Bank.BankName", GroupBank, "Tên ngân hàng", null,
                null, null, null, "", (s, v) => s.BankName = Text(v)),
            new("Bank.AccountNumber", GroupBank, "Số tài khoản", null,
                null, null, null, "", (s, v) => s.BankAccountNumber = Text(v), 30),
            new("Bank.AccountName", GroupBank, "Chủ tài khoản", null,
                null, null, null, "", (s, v) => s.BankAccountName = Text(v)),

            new("Support.Phone", GroupSupport, "Số điện thoại hỗ trợ", "Hiện trong mục Tài khoản của app.",
                null, null, null, "", (s, v) => s.SupportPhone = Text(v), 20),
            new("Support.Email", GroupSupport, "Email hỗ trợ", "Hiện trong mục Tài khoản của app.",
                null, null, null, "", (s, v) => s.SupportEmail = Text(v)),

            // 3 văn bản Quy định cho thuê (sửa trên trang riêng "Quy định cho thuê")
            new(KeyOwnerPolicy, GroupPolicy, "Quy định dành cho Chủ đồ", null,
                null, null, null, DefaultOwnerPolicy, (s, v) => s.OwnerPolicy = string.IsNullOrWhiteSpace(v) ? DefaultOwnerPolicy : v, 8000),
            new(KeyRenterPolicy, GroupPolicy, "Quy định dành cho Người thuê", null,
                null, null, null, DefaultRenterPolicy, (s, v) => s.RenterPolicy = string.IsNullOrWhiteSpace(v) ? DefaultRenterPolicy : v, 8000),
            new(KeyCompensationPolicy, GroupPolicy, "Khung xử lý bồi thường & Miễn trừ hao mòn tự nhiên", null,
                null, null, null, DefaultCompensationPolicy, (s, v) => s.CompensationPolicy = string.IsNullOrWhiteSpace(v) ? DefaultCompensationPolicy : v, 8000),
        };

        private readonly IUnitOfWork _unitOfWork;
        private readonly IAuditLogService _auditLogService;
        private readonly IMemoryCache _cache;

        public SystemSettingService(IUnitOfWork unitOfWork, IAuditLogService auditLogService, IMemoryCache cache)
        {
            _unitOfWork = unitOfWork;
            _auditLogService = auditLogService;
            _cache = cache;
        }

        // =========================
        // NGHIỆP VỤ / API
        // =========================

        public async Task<RentMateSettings> GetAsync()
        {
            if (_cache.TryGetValue(CacheKey, out RentMateSettings? cached) && cached != null)
                return cached;

            return await LoadFreshAsync();
        }

        // Endpoint công khai GET /api/settings đọc trực tiếp từ DB (không dùng cache cũ 30s giữa 2 tiến trình Api & AdminSite)
        // để thay đổi ở trang Quy định / Cài đặt trên AdminSite hiện tức thì trên App Flutter.
        public async Task<PublicSettingsDto> GetPublicAsync()
        {
            var s = await LoadFreshAsync();

            return new PublicSettingsDto
            {
                PlatformFeePercent = s.PlatformFeePercent,
                MinWalletAmount = s.MinWalletAmount,
                MaxWalletAmount = s.MaxWalletAmount,
                MaxRentalDays = s.MaxRentalDays,
                MaxDaysAhead = s.MaxDaysAhead,
                PendingTimeoutHours = s.PendingTimeoutHours,
                PaymentTimeoutHours = s.PaymentTimeoutHours,
                InspectionWindowHours = s.InspectionWindowHours,
                LateFeePercent = s.LateFeePercent,
                EarlyReturnRefundPercent = s.EarlyReturnRefundPercent,
                OwnerInspectionDays = s.OwnerInspectionDays,
                RenterResponseDays = s.RenterResponseDays,
                MaxItemImages = s.MaxItemImages,
                MaxReportImages = s.MaxReportImages,
                SupportPhone = s.SupportPhone,
                SupportEmail = s.SupportEmail,
                OwnerPolicy = s.OwnerPolicy,
                RenterPolicy = s.RenterPolicy,
                CompensationPolicy = s.CompensationPolicy
            };
        }

        private async Task<RentMateSettings> LoadFreshAsync()
        {
            var stored = await LoadStoredAsync();
            var settings = new RentMateSettings();

            foreach (var definition in Definitions)
            {
                string value = stored.TryGetValue(definition.Key, out var row) && IsValid(definition, row.Value)
                    ? row.Value
                    : definition.Default;

                definition.Apply(settings, value);
            }

            _cache.Set(CacheKey, settings, CacheDuration);

            return settings;
        }

        // =========================
        // TRANG QUẢN TRỊ
        // =========================

        public async Task<List<SystemSettingViewModel>> GetAllForManagementAsync()
        {
            var stored = await LoadStoredAsync();

            // Nhóm Quy định cho thuê có trang quản trị riêng (PolicyController)
            return Definitions.Where(d => d.Group != GroupPolicy).Select(d =>
            {
                stored.TryGetValue(d.Key, out var row);

                return new SystemSettingViewModel
                {
                    Key = d.Key,
                    Group = d.Group,
                    Label = d.Label,
                    Description = d.Description,
                    Unit = d.Unit,
                    IsNumber = d.IsNumber,
                    Min = d.Min,
                    Max = d.Max,
                    Value = row?.Value ?? d.Default,
                    DefaultValue = d.Default,
                    IsDefault = row == null,
                    UpdatedAt = row?.UpdatedAt
                };
            }).ToList();
        }

        public async Task<RentalPolicyViewModel> GetPoliciesForManagementAsync()
        {
            var stored = await LoadStoredAsync();
            var settings = await GetAsync();

            DateTime? lastUpdated = new[] { KeyOwnerPolicy, KeyRenterPolicy, KeyCompensationPolicy }
                .Where(k => stored.ContainsKey(k))
                .Select(k => (DateTime?)stored[k].UpdatedAt)
                .Max();

            return new RentalPolicyViewModel
            {
                OwnerPolicy = settings.OwnerPolicy,
                RenterPolicy = settings.RenterPolicy,
                CompensationPolicy = settings.CompensationPolicy,
                InspectionWindowHours = settings.InspectionWindowHours,
                LateFeePercent = settings.LateFeePercent,
                EarlyReturnRefundPercent = settings.EarlyReturnRefundPercent,
                PendingTimeoutHours = settings.PendingTimeoutHours,
                LastUpdatedAt = lastUpdated
            };
        }

        public async Task UpdatePoliciesAsync(RentalPolicyViewModel model, string actorUserId, string ipAddress)
        {
            var policyInputs = new Dictionary<string, string?>
            {
                [KeyOwnerPolicy] = (model.OwnerPolicy ?? string.Empty).Trim(),
                [KeyRenterPolicy] = (model.RenterPolicy ?? string.Empty).Trim(),
                [KeyCompensationPolicy] = (model.CompensationPolicy ?? string.Empty).Trim()
            };

            foreach (var (key, val) in policyInputs)
            {
                if (string.IsNullOrWhiteSpace(val))
                    throw new InvalidOperationException("Nội dung các mục quy định không được để trống.");
                if (val.Length > 8000)
                    throw new InvalidOperationException("Mỗi mục quy định tối đa 8000 ký tự.");
            }

            var policyKeys = policyInputs.Keys.ToList();
            var existingIds = await _unitOfWork.SystemSettings
                .BuildQuery(s => policyKeys.Contains(s.Key))
                .Select(s => s.Id)
                .ToListAsync();

            var tracked = (await _unitOfWork.SystemSettings.GetByIdsAsync(existingIds))
                .ToDictionary(s => s.Key);

            var changedLabels = new List<string>();

            foreach (var def in Definitions.Where(d => d.Group == GroupPolicy))
            {
                tracked.TryGetValue(def.Key, out var row);
                string current = row?.Value ?? def.Default;
                string next = policyInputs[def.Key]!;

                if (next == current)
                    continue;

                changedLabels.Add(def.Label);

                if (row == null)
                {
                    await _unitOfWork.SystemSettings.AddAsync(new SystemSetting
                    {
                        Key = def.Key,
                        Value = next,
                        UpdatedAt = DateTime.UtcNow,
                        UpdatedByUserId = actorUserId
                    });
                }
                else
                {
                    row.Value = next;
                    row.UpdatedAt = DateTime.UtcNow;
                    row.UpdatedByUserId = actorUserId;
                }
            }

            if (changedLabels.Count == 0)
                return;

            await _auditLogService.RecordAsync(
                "UpdateRentalPolicies",
                "SystemSetting",
                null,
                "Cập nhật Quy định cho thuê: " + string.Join(", ", changedLabels),
                ipAddress,
                actorUserId);

            await _unitOfWork.SaveChangesAsync();

            _cache.Remove(CacheKey);
        }

        // Lưu cả trang một lần; chỉ ghi những cài đặt có thay đổi, gộp vào một dòng nhật ký
        public async Task UpdateAsync(Dictionary<string, string?> values, string actorUserId, string ipAddress)
        {
            var rows = await _unitOfWork.SystemSettings
                .BuildQuery(s => true)
                .ToListAsync();

            // BuildQuery là AsNoTracking: lấy lại bằng id để sửa được
            var tracked = (await _unitOfWork.SystemSettings.GetByIdsAsync(rows.Select(r => r.Id)))
                .ToDictionary(r => r.Key);

            var changes = new List<string>();
            var settings = new RentMateSettings();

            foreach (var definition in Definitions)
            {
                tracked.TryGetValue(definition.Key, out var row);
                string current = row?.Value ?? definition.Default;

                if (!values.TryGetValue(definition.Key, out var input))
                {
                    definition.Apply(settings, current);
                    continue;
                }

                string value = Normalize(definition, input);

                if (!IsValid(definition, value))
                {
                    throw new InvalidOperationException(definition.IsNumber
                        ? $"{definition.Label}: phải là số từ {Show(definition.Min!.Value)} đến {Show(definition.Max!.Value)}."
                        : $"{definition.Label}: tối đa {definition.MaxLength} ký tự.");
                }

                definition.Apply(settings, value);

                if (value == current)
                    continue;

                changes.Add($"{definition.Label}: {Display(current)} → {Display(value)}");

                if (row == null)
                {
                    await _unitOfWork.SystemSettings.AddAsync(new SystemSetting
                    {
                        Key = definition.Key,
                        Value = value,
                        UpdatedAt = DateTime.UtcNow,
                        UpdatedByUserId = actorUserId
                    });
                }
                else
                {
                    row.Value = value;
                    row.UpdatedAt = DateTime.UtcNow;
                    row.UpdatedByUserId = actorUserId;
                }
            }

            if (settings.MinWalletAmount > settings.MaxWalletAmount)
                throw new InvalidOperationException("Số tiền nạp / rút tối thiểu phải nhỏ hơn mức tối đa.");

            if (changes.Count == 0)
                return;

            await _auditLogService.RecordAsync(
                "UpdateSettings",
                "SystemSetting",
                null,
                Cut("Cập nhật cài đặt hệ thống. " + string.Join("; ", changes), 1000),
                ipAddress,
                actorUserId);

            await _unitOfWork.SaveChangesAsync();

            _cache.Remove(CacheKey);
        }

        // =========================
        // HỖ TRỢ
        // =========================

        private async Task<Dictionary<string, SystemSetting>> LoadStoredAsync()
        {
            var rows = await _unitOfWork.SystemSettings
                .BuildQuery(s => true)
                .ToListAsync();

            return rows.ToDictionary(r => r.Key);
        }

        // Số: bỏ dấu chấm/phẩy phân cách hàng nghìn admin có thể gõ ("50.000" → "50000"); chữ: cắt khoảng trắng
        private static string Normalize(Definition definition, string? input)
        {
            string value = (input ?? string.Empty).Trim();

            if (!definition.IsNumber)
                return value;

            // Phí % cho phép số lẻ dạng 2,5 hoặc 2.5; các số khác là số nguyên
            if (definition.Unit == "%")
                return value.Replace(',', '.');

            return value.Replace(".", "").Replace(",", "").Replace(" ", "");
        }

        private static bool IsValid(Definition definition, string value)
        {
            if (!definition.IsNumber)
                return value.Length <= definition.MaxLength;

            if (!decimal.TryParse(value, NumberStyles.Number, CultureInfo.InvariantCulture, out var number))
                return false;

            if (definition.Unit != "%" && number != Math.Floor(number))
                return false;

            return number >= definition.Min && number <= definition.Max;
        }

        private static int Int(string value) => int.Parse(value, CultureInfo.InvariantCulture);

        private static decimal Dec(string value) => decimal.Parse(value, CultureInfo.InvariantCulture);

        private static string? Text(string value) => string.IsNullOrWhiteSpace(value) ? null : value;

        private static string Show(decimal value) => value.ToString("#,0.##", CultureInfo.GetCultureInfo("vi-VN"));

        private static string Display(string value) => string.IsNullOrEmpty(value) ? "(trống)" : value;

        private static string Cut(string text, int max) => text.Length <= max ? text : text[..(max - 1)] + "…";
    }
}
