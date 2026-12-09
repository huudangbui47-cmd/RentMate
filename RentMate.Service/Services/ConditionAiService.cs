using System.Text;
using System.Text.Json;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using RentMate.Core.Enums;
using RentMate.Service.DTOs;
using RentMate.Service.DTOs.ConditionReports;
using RentMate.Service.Interfaces;

namespace RentMate.Service.Services
{
    // Gọi Gemini Vision xem ảnh biên bản: kiểm tra đúng món đồ ở cả 3 giai đoạn, mô tả tình trạng và tìm hư hỏng mới.
    public class ConditionAiService : IConditionAiService
    {
        private static readonly HttpClient Http = new() { Timeout = TimeSpan.FromSeconds(60) };

        private const string SystemPrompt =
            "Bạn là trợ lý AI kiểm tra tình trạng và đối chiếu danh tính sản phẩm (Decision Support) của ứng dụng RentMate (cho thuê đồ giữa người với người tại Việt Nam). " +
            "Bạn nhận ảnh chụp một món đồ và đưa ra đánh giá khách quan, chính xác.\n" +
            "Nguyên tắc bắt buộc:\n" +
            "- KIỂM TRA ĐÚNG MÓN ĐỒ (sameItem) CỰC KỲ NGHIÊM NGẶT: So sánh kỹ (1) loại sản phẩm, (2) kiểu dáng thiết kế / form dáng, (3) màu sắc chủ đạo, (4) bố cục nút bấm / màn hình / logo / chi tiết đặc trưng giữa ảnh vừa chụp với Ảnh tin đăng và Ảnh mốc trước đó. Nếu khác loại sản phẩm HOẶC cùng tên gọi chung (vd. cùng là lò nướng, cùng là điện thoại, cùng là máy ảnh) nhưng KHÁC RÕ kiểu dáng / mẫu mã / màu sắc / chi tiết đặc trưng, BẮT BUỘC trả sameItem = false.\n" +
            "- Chỉ ghi nhận hư hỏng thực sự nhìn thấy rõ trong ảnh: nứt vỡ, móp méo rõ rệt, gãy hỏng bộ phận, cháy/hỏng màn hình, ố bẩn không thể làm sạch, thiếu linh kiện/phụ kiện quan trọng. Nêu rõ vị trí và mức độ.\n" +
            "- QUY TẮC MIỄN TRỪ HAO MÒN TỰ NHIÊN (Normal Wear & Tear = 0đ): Bụi bẩn thông thường lau được, vết xước lông mèo / xước dăm nhỏ do sử dụng bình thường không ảnh hưởng công năng hoặc thẩm mỹ lớn, hay khác biệt do ánh sáng/góc chụp/độ nét KHÔNG PHẢI hư hỏng mới và PHẢI đề xuất suggestedDeductionPercent = 0.\n" +
            "- Không tính là hư hỏng mới đối với các khuyết điểm có sẵn đã được chủ đồ khai báo khi đăng tin (KnownDefects) hoặc đã xuất hiện trong ảnh mốc trước đó.\n" +
            "- Ảnh mờ, thiếu góc hoặc không thấy rõ món đồ thì nói rõ trong phần tóm tắt, không suy đoán.\n" +
            "- Viết tiếng Việt, ngắn gọn, giọng trung lập.";

        private static readonly string[] ConditionNames = { "Mới", "Như mới", "Tốt", "Khá", "Hư hỏng" };

        private readonly AiSettings _settings;
        private readonly ILogger<ConditionAiService> _logger;

        public ConditionAiService(IOptions<AiSettings> options, ILogger<ConditionAiService> logger)
        {
            _settings = options.Value;
            _logger = logger;
        }

        public bool IsEnabled => !string.IsNullOrWhiteSpace(_settings.ApiKey);

        public async Task<ConditionAiResult?> AnalyzeAsync(ConditionAiRequest request)
        {
            if (!IsEnabled || request.Images.Count == 0)
            {
                return null;
            }

            var parts = new List<object>();
            string knownDefectsText = string.IsNullOrWhiteSpace(request.KnownDefects)
                ? "không khai báo lỗi sẵn có (chủ đồ cam kết hoạt động tốt 100%)"
                : request.KnownDefects.Trim();

            string info =
                $"Món đồ: {request.ItemName}. Khuyết điểm có sẵn chủ đồ đã khai báo khi đăng: {knownDefectsText}. " +
                $"Người chụp ghi tình trạng: {request.ReportedCondition}. " +
                $"Ghi chú: {request.Description ?? "không có"}. Tiền cọc: {request.DepositAmount:N0} đ.\n";

            if (request.ListingImages.Count > 0)
            {
                parts.Add(TextPart("ẢNH TIN ĐĂNG – món đồ chủ đồ đăng cho thuê:"));
                parts.AddRange(request.ListingImages.Select(ImagePart));
            }

            if (request.ReferenceImages.Count > 0)
            {
                parts.Add(TextPart(request.Mode switch
                {
                    ConditionReportType.RenterReceived => "ẢNH CHỦ ĐỒ CHỤP LÚC GIAO (mốc so sánh):",
                    ConditionReportType.RenterReturned => "ẢNH LÚC NGƯỜI THUÊ NHẬN ĐỒ (mốc so sánh):",
                    ConditionReportType.AfterRental => "ẢNH MỐC TRƯỚC KHI CHỦ ĐỒ NHẬN LẠI (lúc người thuê đóng gói gửi trả / lúc nhận đồ):",
                    _ => "ẢNH MỐC SO SÁNH:"
                }));
                parts.AddRange(request.ReferenceImages.Select(ImagePart));
            }

            if (!string.IsNullOrWhiteSpace(request.ReferenceSummary))
            {
                parts.Add(TextPart($"Đánh giá ở mốc so sánh: {request.ReferenceSummary}"));
            }

            parts.Add(TextPart(request.Mode switch
            {
                ConditionReportType.BeforeRental => "ẢNH CHỦ ĐỒ CHỤP LÚC GIAO CHO NGƯỜI THUÊ:",
                ConditionReportType.RenterReceived => "ẢNH NGƯỜI THUÊ CHỤP LÚC NHẬN ĐỒ:",
                ConditionReportType.RenterReturned => "ẢNH NGƯỜI THUÊ CHỤP LÚC ĐÓNG GÓI GỬI TRẢ (GHN):",
                _ => "ẢNH CHỦ ĐỒ CHỤP LÚC NHẬN LẠI ĐỒ:"
            }));
            parts.AddRange(request.Images.Select(ImagePart));

            parts.Add(TextPart(info + request.Mode switch
            {
                ConditionReportType.BeforeRental =>
                    "Mô tả tình trạng hiện tại và liệt kê vào damages mọi khuyết điểm có sẵn để làm mốc. " +
                    "SIẾT CHẶT sameItem: đối chiếu kỹ loại sản phẩm, kiểu dáng thiết kế, màu sắc chủ đạo, bố cục nút bấm/chi tiết đặc trưng với Ảnh tin đăng. " +
                    "BẮT BUỘC sameItem = false nếu khác loại sản phẩm HOẶC cùng tên gọi chung nhưng khác rõ kiểu dáng/mẫu mã/màu sắc; không có ảnh tin đăng thì true. " +
                    "newDamageFound = false, suggestedDeductionPercent = 0.",
                ConditionReportType.RenterReceived =>
                    "SIẾT CHẶT sameItem: đối chiếu kỹ loại sản phẩm, kiểu dáng, màu sắc, bố cục nút bấm/chi tiết đặc trưng của món người thuê nhận với Ảnh lúc giao (nếu có) và Ảnh tin đăng; " +
                    "khác loại hoặc khác rõ kiểu dáng/mẫu mã/màu sắc BẮT BUỘC sameItem = false. " +
                    "Liệt kê vào damages khuyết điểm đang có (trừ bụi nhẹ/hao mòn tự nhiên); newDamageFound = true nếu có hư hỏng hoặc thiếu phụ kiện " +
                    "so với ảnh tin đăng / ảnh lúc giao và chưa được khai báo trong KnownDefects. suggestedDeductionPercent = 0.",
                ConditionReportType.RenterReturned =>
                    "SIẾT CHẶT sameItem (bước đóng gói gửi trả cực kỳ quan trọng chống tráo hàng): đối chiếu kỹ loại sản phẩm, kiểu dáng thiết kế, màu sắc chủ đạo, bố cục nút bấm/chi tiết đặc trưng của món người thuê đóng gói gửi trả với Ảnh lúc nhận và Ảnh tin đăng. " +
                    "Nếu khác loại sản phẩm HOẶC cùng tên gọi chung (vd. cùng là lò nướng, cùng là điện thoại) nhưng KHÁC RÕ kiểu dáng / mẫu mã / màu sắc / chi tiết đặc trưng, BẮT BUỘC trả sameItem = false để chặn ngay! " +
                    "Liệt kê vào damages các hư hỏng mới rõ rệt so với lúc nhận (bỏ qua bụi nhẹ, vết xước lông mèo hao mòn tự nhiên và lỗi đã có trong KnownDefects). " +
                    "suggestedDeductionPercent = 0.",
                _ =>
                    "So sánh với ảnh mốc và ảnh tin đăng. SIẾT CHẶT sameItem: đối chiếu loại sản phẩm, kiểu dáng thiết kế, màu sắc chủ đạo, bố cục nút bấm/chi tiết đặc trưng; " +
                    "nếu món trả lại khác loại hoặc khác rõ kiểu dáng/mẫu mã/màu sắc so với ảnh mốc hoặc ảnh tin đăng thì BẮT BUỘC sameItem = false. " +
                    "Chỉ đưa vào damages những hư hỏng MỚI thực sự ảnh hưởng công năng/giá trị mà ảnh mốc và KnownDefects không có. " +
                    "TUYỆT ĐỐI bỏ qua bụi bẩn thông thường hoặc vết xước lông mèo hao mòn tự nhiên (Normal Wear & Tear = 0%). " +
                    "suggestedDeductionPercent là gợi ý tham khảo phần trăm tiền cọc: 0 nếu chỉ có hao mòn tự nhiên hoặc không có hư hỏng mới, 100 nếu hỏng nặng/mất/bị tráo hàng."
            }));

            var payload = new
            {
                system_instruction = new { parts = new[] { TextPart(SystemPrompt) } },
                contents = new[] { new { role = "user", parts } },
                generationConfig = new
                {
                    responseMimeType = "application/json",
                    responseSchema = ResultSchema(),
                    thinkingConfig = new { thinkingLevel = "minimal" }
                }
            };

            string? body = await CallGeminiWithRetryAsync(JsonSerializer.Serialize(payload), "phân tích biên bản");

            if (string.IsNullOrWhiteSpace(body))
            {
                return null;
            }

            try
            {
                string? json = ExtractCandidateText(body);

                if (string.IsNullOrWhiteSpace(json))
                {
                    return null;
                }

                var result = JsonSerializer.Deserialize<ConditionAiResult>(json, new JsonSerializerOptions { PropertyNameCaseInsensitive = true });

                if (result == null)
                {
                    return null;
                }

                result.SuggestedCondition = Math.Clamp(result.SuggestedCondition, 1, 5);
                result.SuggestedDeductionPercent = request.Mode == ConditionReportType.AfterRental ? Math.Clamp(result.SuggestedDeductionPercent, 0, 100) : 0;
                result.Damages = result.Damages.Where(d => !string.IsNullOrWhiteSpace(d)).Take(20).ToList();

                return result;
            }
            catch (JsonException ex)
            {
                _logger.LogError(ex, "Không đọc được JSON kết quả Gemini AI phân tích biên bản.");
                return null;
            }
        }

        // Kiểm tra ảnh mặt trước & mặt sau CCCD Việt Nam bằng Gemini Vision trước khi lưu Pending chờ Admin duyệt
        public async Task<IdentityAiResult?> VerifyCitizenIdAsync(
            ReportImageFile frontImage,
            ReportImageFile backImage,
            string expectedNumber)
        {
            if (!IsEnabled)
                return null;

            const string kycSystemPrompt =
                "Bạn là hệ thống kiểm duyệt sơ bộ ảnh thẻ Căn cước công dân / Căn cước Việt Nam (CCCD) của RentMate.\n" +
                "Nhiệm vụ:\n" +
                "1. Kiểm tra ẢNH MẶT TRƯỚC có thực sự là mặt trước thẻ CCCD/Căn cước Việt Nam hợp lệ (có quốc huy, dòng Căn cước công dân / Căn cước, ảnh chân dung, số định danh 12 chữ số, họ tên) và đủ rõ nét để đọc chữ hay không. Nếu là đồ vật khác, phong cảnh, màn hình đen, ảnh chụp màn hình mờ nhòe hoặc không đọc được chữ → isValidFrontCard = false hoặc isReadable = false.\n" +
                "2. Kiểm tra ẢNH MẶT SAU có thực sự là mặt sau thẻ CCCD/Căn cước Việt Nam (có đặc điểm nhận dạng/vân tay hoặc chip điện tử/mã MRZ/nơi cư trú) và đủ rõ nét hay không. Nếu là ảnh không liên quan hoặc quá mờ → isValidBackCard = false.\n" +
                "3. Đọc chính xác dãy 12 chữ số định danh (Số / No.) trên ảnh mặt trước và trả vào extractedNumber (CHỈ gồm 12 chữ số, không khoảng trắng; nếu không đọc rõ thì trả chuỗi rỗng).\n" +
                "Trả lời khách quan, ngắn gọn bằng tiếng Việt.";

            var parts = new List<object>
            {
                TextPart("ẢNH MẶT TRƯỚC CCCD:"),
                ImagePart(frontImage),
                TextPart("ẢNH MẶT SAU CCCD:"),
                ImagePart(backImage),
                TextPart($"Số CCCD người dùng tự nhập (chỉ dùng tham khảo định dạng, HÃY ĐỌC ĐỘC LẬP từ ảnh mặt trước): {expectedNumber}")
            };

            var payload = new
            {
                system_instruction = new { parts = new[] { TextPart(kycSystemPrompt) } },
                contents = new[] { new { role = "user", parts } },
                generationConfig = new
                {
                    responseMimeType = "application/json",
                    responseSchema = IdentityResultSchema(),
                    thinkingConfig = new { thinkingLevel = "minimal" }
                }
            };

            string? body = await CallGeminiWithRetryAsync(JsonSerializer.Serialize(payload), "kiểm tra CCCD");
            if (string.IsNullOrWhiteSpace(body))
                return null;

            try
            {
                string? json = ExtractCandidateText(body);
                if (string.IsNullOrWhiteSpace(json))
                    return null;

                return JsonSerializer.Deserialize<IdentityAiResult>(json, new JsonSerializerOptions { PropertyNameCaseInsensitive = true });
            }
            catch (JsonException ex)
            {
                _logger.LogError(ex, "Không đọc được JSON kết quả Gemini AI kiểm tra CCCD.");
                return null;
            }
        }

        // Gọi Gemini kèm cơ chế Retry tối đa 3 lần khi gặp 429 (Too Many Requests), 503 hoặc lỗi mạng/timeout tạm thời
        private async Task<string?> CallGeminiWithRetryAsync(string serializedPayload, string operationName)
        {
            string primaryModel = string.IsNullOrWhiteSpace(_settings.Model) ? "gemini-3.1-flash-lite" : _settings.Model.Trim();
            string[] modelsToTry = primaryModel == "gemini-3-flash-preview"
                ? [primaryModel]
                : [primaryModel, "gemini-3-flash-preview"];

            int[] retryDelaysMs = [2000, 3500];

            foreach (string model in modelsToTry)
            {
                for (int attempt = 1; attempt <= 3; attempt++)
                {
                    try
                    {
                        using var cts = new CancellationTokenSource(TimeSpan.FromSeconds(25));
                        string url = $"https://generativelanguage.googleapis.com/v1beta/models/{Uri.EscapeDataString(model)}:generateContent";
                        using var httpReq = new HttpRequestMessage(HttpMethod.Post, url)
                        {
                            Content = new StringContent(serializedPayload, Encoding.UTF8, "application/json")
                        };
                        httpReq.Headers.Add("x-goog-api-key", _settings.ApiKey!.Trim());

                        using var response = await Http.SendAsync(httpReq, cts.Token);
                        string responseBody = await response.Content.ReadAsStringAsync(cts.Token);

                        if (response.IsSuccessStatusCode)
                        {
                            return responseBody;
                        }

                        int statusCode = (int)response.StatusCode;
                        bool transient = statusCode is 429 or 500 or 502 or 503 or 504;

                        _logger.LogWarning(
                            "Gemini ({Op}) model {Model} lần {Attempt}/3 trả lỗi ({StatusCode}): {Body}",
                            operationName, model, attempt, statusCode, responseBody);

                        if (transient && attempt < 3)
                        {
                            await Task.Delay(retryDelaysMs[attempt - 1]);
                            continue;
                        }

                        break; // Chuyển sang model dự phòng
                    }
                    catch (Exception ex) when (ex is HttpRequestException or TaskCanceledException)
                    {
                        _logger.LogWarning(
                            ex,
                            "Gemini ({Op}) model {Model} lần {Attempt}/3 quá hạn hoặc lỗi mạng.",
                            operationName, model, attempt);

                        if (attempt < 3)
                        {
                            await Task.Delay(retryDelaysMs[attempt - 1]);
                            continue;
                        }

                        break;
                    }
                }
            }

            _logger.LogError("Tất cả các lần gọi Gemini AI ({Op}) đều thất bại sau khi đã retry.", operationName);
            return null;
        }

        public static string ConditionName(int value) =>
            value >= 1 && value <= 5 ? ConditionNames[value - 1] : "Không rõ";

        private static object TextPart(string text) => new { text };

        private static object ImagePart(ReportImageFile image) => new
        {
            inline_data = new
            {
                mime_type = image.MediaType == "image/png" ? "image/png" : "image/jpeg",
                data = Convert.ToBase64String(image.Content)
            }
        };

        private static string? ExtractCandidateText(string responseBody)
        {
            using var doc = JsonDocument.Parse(responseBody);

            if (!doc.RootElement.TryGetProperty("candidates", out var candidates) || candidates.GetArrayLength() == 0)
                return null;

            var first = candidates[0];
            if (!first.TryGetProperty("content", out var content) ||
                !content.TryGetProperty("parts", out var parts) ||
                parts.GetArrayLength() == 0)
                return null;

            return parts[0].TryGetProperty("text", out var text) ? text.GetString() : null;
        }

        private static object ResultSchema() => new
        {
            type = "OBJECT",
            required = new[]
            {
                "summary", "suggestedCondition", "damages", "newDamageFound", "sameItem", "suggestedDeductionPercent"
            },
            properties = new
            {
                summary = new { type = "STRING", description = "Tóm tắt tình trạng, 1-3 câu tiếng Việt" },
                suggestedCondition = new { type = "INTEGER", description = "1 Mới, 2 Như mới, 3 Tốt, 4 Khá, 5 Hư hỏng" },
                damages = new { type = "ARRAY", items = new { type = "STRING" }, description = "Mỗi dòng một hư hỏng: vị trí và mức độ" },
                newDamageFound = new { type = "BOOLEAN", description = "Có hư hỏng mới so với mốc hay không" },
                sameItem = new { type = "BOOLEAN", description = "Có đúng là cùng một món với ảnh tin đăng / ảnh mốc không" },
                suggestedDeductionPercent = new { type = "INTEGER", description = "Phần trăm tiền cọc gợi ý trừ, 0-100" }
            }
        };

        private static object IdentityResultSchema() => new
        {
            type = "OBJECT",
            required = new[] { "isValidFrontCard", "isValidBackCard", "isReadable", "extractedNumber", "summary" },
            properties = new
            {
                isValidFrontCard = new { type = "BOOLEAN", description = "Ảnh mặt trước có đúng là thẻ CCCD / Căn cước Việt Nam hợp lệ không" },
                isValidBackCard = new { type = "BOOLEAN", description = "Ảnh mặt sau có đúng là mặt sau thẻ CCCD / Căn cước Việt Nam hợp lệ không" },
                isReadable = new { type = "BOOLEAN", description = "Ảnh có đủ rõ nét để đọc được chữ và số trên thẻ hay không" },
                extractedNumber = new { type = "STRING", description = "Dãy 12 chữ số định danh đọc được trên mặt trước thẻ (chỉ chữ số, rỗng nếu không đọc được)" },
                summary = new { type = "STRING", description = "Nhận xét ngắn gọn tiếng Việt 1-2 câu" }
            }
        };
    }
}
