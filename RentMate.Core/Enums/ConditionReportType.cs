namespace RentMate.Core.Enums
{
    public enum ConditionReportType
    {
        BeforeRental = 1,   // Chủ đồ chụp trước khi giao (bắt buộc cho đơn GHN)
        AfterRental = 2,    // Chủ đồ chụp lúc nhận lại đồ
        RenterReceived = 3, // Người thuê chụp lúc nhận đồ (chống giao sai món, làm mốc khi trả)
        RenterReturned = 4  // Người thuê chụp trước khi đóng gói gửi trả (bắt buộc cho đơn GHN)
    }
}