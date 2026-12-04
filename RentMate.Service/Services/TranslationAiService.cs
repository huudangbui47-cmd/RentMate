using System.Text;
using System.Text.Json;
using System.Text.RegularExpressions;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using RentMate.Service.DTOs;
using RentMate.Service.DTOs.Localization;
using RentMate.Service.Interfaces;

namespace RentMate.Service.Services
{
    // Dùng Gemini dịch nháp câu chữ của app (mục "Ai" trong appsettings, cùng khóa với AI biên bản).
    // Bản dịch được đánh dấu "AI dịch" để quản trị viên xem lại.
    public class TranslationAiService : ITranslationAiService
    {
        private static readonly HttpClient Http = new() { Timeout = TimeSpan.FromSeconds(60) };

        private const string SystemPrompt =
            "Bạn dịch giao diện ứng dụng di động RentMate (cho thuê đồ giữa người với người tại Việt Nam) từ tiếng Việt sang ngôn ngữ được yêu cầu.\n" +
            "Quy tắc:\n" +
            "- Giữ nguyên các chỗ trống {0}, {1}, {2}... đúng số lượng; có thể đổi vị trí cho hợp ngữ pháp.\n" +
            "- Giữ nguyên ký tự xuống dòng, emoji, dấu ngoặc kép, mũi tên và tên riêng: RentMate, VNPay, GHN, Giao Hàng Nhanh, ATM, QR.\n" +
            "- Chữ trong ngoặc kép là tên nút trong app: dịch nhất quán giữa các câu.\n" +
            "- \"đ\" là đơn vị tiền Việt Nam đồng, giữ nguyên.\n" +
            "- Văn phong ngắn gọn, thân thiện như các ứng dụng phổ biến; nhãn nút ngắn.\n" +
            "- Chỉ trả về bản dịch, không giải thích.";

        private static readonly Regex Placeholder = new(@"\{\d+\}");

        private readonly AiSettings _settings;
        private readonly ILogger<TranslationAiService> _logger;

        public TranslationAiService(IOptions<AiSettings> options, ILogger<TranslationAiService> logger)
        {
            _settings = options.Value;
            _logger = logger;
        }

        public bool IsEnabled => !string.IsNullOrWhiteSpace(_settings.ApiKey);

        public async Task<Dictionary<int, string>> TranslateAsync(string languageCode, string languageName, List<TranslationAiItem> items)
        {
            var result = new Dictionary<int, string>();

            if (!IsEnabled || items.Count == 0)
                return result;

            string input = JsonSerializer.Serialize(
                items.Select(i => new { id = i.Id, text = i.Text, note = i.Note }),
                new JsonSerializerOptions { Encoder = System.Text.Encodings.Web.JavaScriptEncoder.UnsafeRelaxedJsonEscaping });

            string model = string.IsNullOrWhiteSpace(_settings.Model) ? "gemini-3.1-flash-lite" : _settings.Model.Trim();
            string url = $"https://generativelanguage.googleapis.com/v1beta/models/{Uri.EscapeDataString(model)}:generateContent";

            var payload = new
            {
                system_instruction = new { parts = new[] { new { text = SystemPrompt } } },
                contents = new[]
                {
                    new
                    {
                        role = "user",
                        parts = new[]
                        {
                            new { text = $"Dịch sang {languageName} (mã {languageCode}) từng câu dưới đây, giữ nguyên id:\n{input}" }
                        }
                    }
                },
                generationConfig = new
                {
                    responseMimeType = "application/json",
                    responseSchema = ResultSchema(),
                    thinkingConfig = new { thinkingLevel = "minimal" }
                }
            };

            try
            {
                using var httpReq = new HttpRequestMessage(HttpMethod.Post, url)
                {
                    Content = new StringContent(JsonSerializer.Serialize(payload), Encoding.UTF8, "application/json")
                };
                httpReq.Headers.Add("x-goog-api-key", _settings.ApiKey!.Trim());

                using var response = await Http.SendAsync(httpReq);
                string body = await response.Content.ReadAsStringAsync();

                if (!response.IsSuccessStatusCode)
                {
                    _logger.LogError("Gọi Gemini API dịch câu chữ bị lỗi ({StatusCode}): {Body}", (int)response.StatusCode, body);
                    return result;
                }

                string? json = ExtractCandidateText(body);

                if (string.IsNullOrWhiteSpace(json))
                    return result;

                var parsed = JsonSerializer.Deserialize<AiResult>(json, new JsonSerializerOptions { PropertyNameCaseInsensitive = true });
                var sources = items.ToDictionary(i => i.Id, i => i.Text);

                foreach (var t in parsed?.Translations ?? new())
                {
                    if (!sources.TryGetValue(t.Id, out var source) || string.IsNullOrWhiteSpace(t.Text))
                        continue;

                    // Bản dịch phải có đúng các chỗ trống {0}, {1}... như câu gốc, không thì app hiện sai số liệu
                    if (!SamePlaceholders(source, t.Text))
                        continue;

                    result[t.Id] = t.Text.Length > 2000 ? t.Text[..2000] : t.Text;
                }
            }
            catch (Exception ex) when (ex is HttpRequestException or TaskCanceledException or JsonException)
            {
                _logger.LogError(ex, "Không đọc được kết quả Gemini AI dịch câu chữ.");
            }

            return result;
        }

        public static bool SamePlaceholders(string source, string translated) =>
            PlaceholdersOf(source).SequenceEqual(PlaceholdersOf(translated));

        private static IEnumerable<string> PlaceholdersOf(string text) =>
            Placeholder.Matches(text).Select(m => m.Value).OrderBy(v => v);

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
            required = new[] { "translations" },
            properties = new
            {
                translations = new
                {
                    type = "ARRAY",
                    items = new
                    {
                        type = "OBJECT",
                        required = new[] { "id", "text" },
                        properties = new
                        {
                            id = new { type = "INTEGER" },
                            text = new { type = "STRING" }
                        }
                    }
                }
            }
        };

        private sealed class AiResult
        {
            public List<AiItem> Translations { get; set; } = new();
        }

        private sealed class AiItem
        {
            public int Id { get; set; }
            public string Text { get; set; } = string.Empty;
        }
    }
}
