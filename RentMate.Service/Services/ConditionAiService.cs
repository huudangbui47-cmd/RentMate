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
            "Bạn là chuyên viên kiểm tra tình trạng đồ cho thuê của ứng dụng RentMate (cho thuê đồ giữa người với người tại Việt Nam). " +
            "Bạn nhận ảnh chụp một món đồ và đưa ra đánh giá khách quan, dùng làm bằng chứng khi giao đồ và khi nhận lại đồ.\n" +
            "Nguyên tắc:\n" +
            "- Chỉ ghi nhận hư hỏng nhìn thấy rõ trong ảnh: trầy xước, móp, nứt vỡ, ố bẩn không lau được, thiếu bộ phận hoặc phụ kiện. Nêu vị trí và mức độ cụ thể.\n" +
            "- Khác biệt do ánh sáng, góc chụp, độ nét hay bụi lau được thì không phải hư hỏng.\n" +
            "- Ảnh mờ, thiếu góc hoặc không thấy rõ món đồ thì nói rõ trong phần tóm tắt, không đoán.\n" +
            "- Viết tiếng Việt, ngắn gọn, giọng trung lập. Đây chỉ là gợi ý; con người quyết định cuối cùng.";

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
            string info =
                $"Món đồ: {request.ItemName}. Người chụp ghi tình trạng: {request.ReportedCondition}. " +
                $"Ghi chú: {request.Description ?? "không có"}. Tiền cọc: {request.DepositAmount:N0} đ.\n";

            if (request.ListingImages.Count > 0)
            {
                parts.Add(TextPart("ẢNH TIN ĐĂNG – món đồ chủ đồ đăng cho thuê:"));
                parts.AddRange(request.ListingImages.Select(ImagePart));
            }

            if (request.ReferenceImages.Count > 0)
            {
                parts.Add(TextPart(
                    request.Mode == ConditionReportType.AfterRental
                        ? "ẢNH LÚC NGƯỜI THUÊ NHẬN ĐỒ (mốc so sánh):"
                        : "ẢNH CHỦ ĐỒ CHỤP LÚC GIAO (mốc so sánh):"));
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
                _ => "ẢNH CHỦ ĐỒ CHỤP LÚC NHẬN LẠI ĐỒ:"
            }));
            parts.AddRange(request.Images.Select(ImagePart));

            parts.Add(TextPart(info + request.Mode switch
            {
                ConditionReportType.BeforeRental =>
                    "Mô tả tình trạng hiện tại và liệt kê vào damages mọi khuyết điểm có sẵn để làm mốc. " +
                    "sameItem = false nếu đồ trong ảnh rõ ràng là món khác với ảnh tin đăng (khác loại, khác mẫu, khác màu), " +
                    "không có ảnh tin đăng thì true. newDamageFound = false, suggestedDeductionPercent = 0.",
                ConditionReportType.RenterReceived =>
                    "Kiểm tra món người thuê nhận có đúng là món trong ảnh lúc giao và ảnh tin đăng không (sameItem). " +
                    "Liệt kê vào damages khuyết điểm đang có; newDamageFound = true nếu có hư hỏng hoặc thiếu phụ kiện " +
                    "mà ảnh lúc giao không có. suggestedDeductionPercent = 0.",
                _ =>
                    "So sánh với mốc và ảnh tin đăng. Chỉ đưa vào damages những hư hỏng MỚI mà mốc không có. sameItem = false nếu món trả lại " +
                    "rõ ràng không phải món đã giao hoặc khác ảnh tin đăng. suggestedDeductionPercent là phần trăm tiền cọc nên trừ để bù chi phí sửa " +
                    "ước tính: 0 nếu không có hư hỏng mới, 100 nếu hỏng nặng, mất hoặc trả sai món."
            }));

            string primaryModel = string.IsNullOrWhiteSpace(_settings.Model) ? "gemini-3.1-flash-lite" : _settings.Model.Trim();
            string[] modelsToTry = primaryModel == "gemini-3-flash-preview"
                ? [primaryModel]
                : [primaryModel, "gemini-3-flash-preview"];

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
            string serializedPayload = JsonSerializer.Serialize(payload);

            string? body = null;

            foreach (string model in modelsToTry)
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
                        body = responseBody;
                        break;
                    }

                    _logger.LogWarning("Gemini model {Model} trả lỗi ({StatusCode}): {Body}", model, (int)response.StatusCode, responseBody);
                }
                catch (Exception ex) when (ex is HttpRequestException or TaskCanceledException)
                {
                    _logger.LogWarning(ex, "Gemini model {Model} quá hạn hoặc lỗi mạng, thử model dự phòng.", model);
                }
            }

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
    }
}
