import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'auth_service.dart';

/// Cài đặt hệ thống do quản trị viên chỉnh ở trang "Cài đặt hệ thống" (GET api/settings).
/// Tải khi mở app; mất mạng thì dùng bản đã lưu lần trước, chưa có thì dùng giá trị mặc định.
class AppConfig {
  AppConfig._();

  static double platformFeePercent = 5;
  static int minWalletAmount = 10000;
  static int maxWalletAmount = 50000000;
  static int maxRentalDays = 30;
  static int maxDaysAhead = 90;
  static int pendingTimeoutHours = 24;
  static int paymentTimeoutHours = 24;
  static int inspectionWindowHours = 4;
  static int lateFeePercent = 150;
  static int earlyReturnRefundPercent = 100;
  static int ownerInspectionDays = 3;
  static int renterResponseDays = 2;
  static int maxItemImages = 8;
  static int maxReportImages = 6;
  static String? supportPhone;
  static String? supportEmail;

  static String ownerPolicy =
      '1. Mô tả trung thực hiện trạng đồ: Khai báo rõ mọi vết trầy, lỗi nhỏ ở mục Khuyết điểm có sẵn.\n'
      '2. Phản hồi đơn trong 24 giờ và chụp ảnh Biên bản trước khi giao đồ.\n'
      '3. Miễn trừ hao mòn tự nhiên và chỉ giao dịch qua Ví tạm giữ RentMate.';
  static String renterPolicy =
      '1. Chụp ảnh Biên bản lúc nhận và test kỹ lỗi ẩn trong khung giờ vàng sau khi nhận đồ.\n'
      '2. Bảo quản tài sản cẩn thận; trả trễ bị phạt theo tỷ lệ quy định, trả sớm được hoàn 100% tiền những ngày chưa dùng.\n'
      '3. Không chuyển tiền mặt hoặc giao dịch ngoài hệ thống RentMate.';
  static String compensationPolicy =
      '1. Hao mòn tự nhiên (bụi bẩn, xước lông mèo nhẹ): 0 đ.\n'
      '2. Hư hỏng sửa được: tính theo chi phí sửa chữa thực tế có hóa đơn.\n'
      '3. Thiếu phụ kiện: tính theo giá mua phụ kiện tương đương.\n'
      '4. Hư hỏng nặng vượt tiền cọc: ghi nhận công nợ bồi thường trong Ví.';

  static const _prefKey = 'app_config';

  /// 5 → "5", 2.5 → "2,5"
  static String get feeText {
    final v = platformFeePercent;
    return v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString().replaceAll('.', ',');
  }

  static Future<void> load() async {
    SharedPreferences? prefs;
    try {
      prefs = await SharedPreferences.getInstance();
      final cached = prefs.getString(_prefKey);
      if (cached != null) _apply(jsonDecode(cached) as Map<String, dynamic>);
    } catch (_) {
      // Bản lưu hỏng thì bỏ qua
    }
    try {
      final res = await http
          .get(Uri.parse('$apiBaseUrl/api/settings'), headers: const {'Cache-Control': 'no-cache'})
          .timeout(const Duration(seconds: 4));
      if (res.statusCode == 200) {
        final body = utf8.decode(res.bodyBytes);
        _apply(jsonDecode(body) as Map<String, dynamic>);
        await prefs?.setString(_prefKey, body);
      }
    } catch (_) {
      // Không có mạng / Api chưa chạy: dùng bản đã lưu hoặc mặc định
    }
  }

  static void _apply(Map<String, dynamic> j) {
    int i(String k, int d) => (j[k] as num?)?.toInt() ?? d;
    platformFeePercent = (j['platformFeePercent'] as num?)?.toDouble() ?? platformFeePercent;
    minWalletAmount = i('minWalletAmount', minWalletAmount);
    maxWalletAmount = i('maxWalletAmount', maxWalletAmount);
    maxRentalDays = i('maxRentalDays', maxRentalDays);
    maxDaysAhead = i('maxDaysAhead', maxDaysAhead);
    pendingTimeoutHours = i('pendingTimeoutHours', pendingTimeoutHours);
    paymentTimeoutHours = i('paymentTimeoutHours', paymentTimeoutHours);
    inspectionWindowHours = i('inspectionWindowHours', inspectionWindowHours);
    lateFeePercent = i('lateFeePercent', lateFeePercent);
    earlyReturnRefundPercent = i('earlyReturnRefundPercent', earlyReturnRefundPercent);
    ownerInspectionDays = i('ownerInspectionDays', ownerInspectionDays);
    renterResponseDays = i('renterResponseDays', renterResponseDays);
    maxItemImages = i('maxItemImages', maxItemImages);
    maxReportImages = i('maxReportImages', maxReportImages);
    supportPhone = (j['supportPhone'] as String?)?.trim();
    supportEmail = (j['supportEmail'] as String?)?.trim();
    if (supportPhone?.isEmpty ?? false) supportPhone = null;
    if (supportEmail?.isEmpty ?? false) supportEmail = null;
    final op = (j['ownerPolicy'] as String?)?.trim();
    final rp = (j['renterPolicy'] as String?)?.trim();
    final cp = (j['compensationPolicy'] as String?)?.trim();
    if (op != null && op.isNotEmpty) ownerPolicy = op;
    if (rp != null && rp.isNotEmpty) renterPolicy = rp;
    if (cp != null && cp.isNotEmpty) compensationPolicy = cp;
  }
}
