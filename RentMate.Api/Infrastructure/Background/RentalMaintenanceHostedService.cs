using RentMate.Service.Interfaces;

namespace RentMate.Api.Infrastructure.Background
{
    /// <summary>
    /// Tác vụ nền nhẹ chạy định kỳ 10 phút/lần:
    /// - Chuyển các đơn Rented quá ngày trả (giờ VN) sang Overdue và hoàn phí gia hạn treo chưa duyệt.
    /// - Tự động đóng đơn Pending quá hạn phản hồi (PendingTimeoutHours) hoặc đã qua ngày bắt đầu thuê.
    /// </summary>
    public class RentalMaintenanceHostedService : BackgroundService
    {
        private readonly IServiceScopeFactory _scopeFactory;
        private readonly ILogger<RentalMaintenanceHostedService> _logger;

        public RentalMaintenanceHostedService(
            IServiceScopeFactory scopeFactory,
            ILogger<RentalMaintenanceHostedService> logger)
        {
            _scopeFactory = scopeFactory;
            _logger = logger;
        }

        protected override async Task ExecuteAsync(CancellationToken stoppingToken)
        {
            // Chờ 30 giây sau khi Api khởi động rồi mới quét lần đầu để không làm chậm startup
            try
            {
                await Task.Delay(TimeSpan.FromSeconds(30), stoppingToken);
            }
            catch (OperationCanceledException)
            {
                return;
            }

            using var timer = new PeriodicTimer(TimeSpan.FromMinutes(10));

            do
            {
                try
                {
                    using var scope = _scopeFactory.CreateScope();
                    var rentalService = scope.ServiceProvider.GetRequiredService<IRentalService>();
                    await rentalService.SyncRentalStatesAsync();
                }
                catch (Exception ex) when (ex is not OperationCanceledException)
                {
                    _logger.LogWarning(ex, "Lỗi khi chạy quét đồng bộ trạng thái đơn thuê (Overdue / Pending timeout).");
                }
            }
            while (!stoppingToken.IsCancellationRequested && await timer.WaitForNextTickAsync(stoppingToken));
        }
    }
}
