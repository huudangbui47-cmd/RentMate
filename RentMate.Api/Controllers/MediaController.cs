using Microsoft.AspNetCore.Mvc;
using Microsoft.Extensions.Caching.Memory;

namespace RentMate.Api.Controllers
{
    /// Proxy + cache ảnh từ Cloudinary & VietQR giúp app (đặc biệt trên máy ảo Android) tải ảnh tức thì
    /// thay vì bị chậm do mạng ảo kết nối thẳng ra CDN bên ngoài.
    [Route("api/[controller]")]
    [ApiController]
    public class MediaController : ControllerBase
    {
        private const int MaxImageBytes = 3 * 1024 * 1024;
        private static readonly HashSet<string> AllowedHosts = new(StringComparer.OrdinalIgnoreCase)
        {
            "res.cloudinary.com",
            "img.vietqr.io"
        };

        private readonly IHttpClientFactory _httpClientFactory;
        private readonly IMemoryCache _cache;

        public MediaController(IHttpClientFactory httpClientFactory, IMemoryCache cache)
        {
            _httpClientFactory = httpClientFactory;
            _cache = cache;
        }

        // GET api/media/proxy?url=https://res.cloudinary.com/... (hoặc https://img.vietqr.io/...)
        [HttpGet("proxy")]
        [ResponseCache(Duration = 86400, Location = ResponseCacheLocation.Any)]
        public async Task<IActionResult> Proxy([FromQuery] string url, CancellationToken cancellationToken)
        {
            if (string.IsNullOrWhiteSpace(url) ||
                !Uri.TryCreate(url, UriKind.Absolute, out var uri) ||
                uri.Scheme != Uri.UriSchemeHttps ||
                !AllowedHosts.Contains(uri.Host) ||
                uri.Port != 443)
            {
                return BadRequest("URL ảnh không hợp lệ.");
            }

            string cacheKey = "media-proxy:" + uri.AbsoluteUri;
            if (_cache.TryGetValue<(byte[] Bytes, string ContentType)>(cacheKey, out var cached))
            {
                Response.Headers.CacheControl = "public,max-age=86400";
                return File(cached.Bytes, cached.ContentType);
            }

            try
            {
                var client = _httpClientFactory.CreateClient();
                client.Timeout = TimeSpan.FromSeconds(10);

                using var response = await client.GetAsync(uri, HttpCompletionOption.ResponseHeadersRead, cancellationToken);
                if (!response.IsSuccessStatusCode)
                {
                    return StatusCode((int)response.StatusCode);
                }

                var contentType = response.Content.Headers.ContentType?.MediaType ?? "image/webp";
                if (!contentType.StartsWith("image/", StringComparison.OrdinalIgnoreCase))
                {
                    return BadRequest("Nội dung không phải hình ảnh.");
                }

                if (response.Content.Headers.ContentLength is > MaxImageBytes)
                {
                    return BadRequest("Ảnh vượt quá dung lượng cho phép.");
                }

                var bytes = await response.Content.ReadAsByteArrayAsync(cancellationToken);
                if (bytes.Length == 0 || bytes.Length > MaxImageBytes)
                {
                    return BadRequest("Dữ liệu ảnh không hợp lệ.");
                }

                _cache.Set(cacheKey, (bytes, contentType), new MemoryCacheEntryOptions
                {
                    SlidingExpiration = TimeSpan.FromHours(12),
                    AbsoluteExpirationRelativeToNow = TimeSpan.FromHours(24)
                });

                Response.Headers.CacheControl = "public,max-age=86400";
                return File(bytes, contentType);
            }
            catch (TaskCanceledException)
            {
                return StatusCode(504);
            }
            catch (HttpRequestException)
            {
                return StatusCode(502);
            }
        }
    }
}
