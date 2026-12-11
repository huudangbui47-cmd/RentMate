import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

import 'item_service.dart' show imageFullUrl;

import 'auth_service.dart';
import 'config_service.dart';
import '../l10n/l10n.dart';

class Rental {
  final int id;
  final int itemId;
  final String itemName;
  final String? itemImageUrl;
  final String categoryName;
  final String renterId;
  final String renterName;
  final String? renterPhone;
  final String ownerId;
  final String ownerName;
  final String? ownerPhone;
  final DateTime startDate;
  final DateTime endDate;
  final num pricePerDay;
  final num totalPrice;
  final num depositAmount;
  final String status;
  final String? requestNote;
  final DateTime requestedAt;
  final DateTime? approvedAt;
  final DateTime? receivedAt;
  final DateTime? returnedAt;

  // Bồi thường / khiếu nại / bảo vệ 2 chiều
  final num damageAmount;
  final String? damageNote;
  final String? disputeReason;
  final String? disputeType; // DamageClaim | SuspectedSwap | DeliveryRejected | HiddenDefect
  final DateTime? hiddenDefectReportedAt;
  final List<String> disputeEvidenceUrls;
  final String? resolutionNote;
  final DateTime? inspectionDeadline;
  final DateTime? ownerInspectionDeadline;
  final DateTime? renterResponseDeadline;

  // Giao nhận 2 chiều
  final String deliveryMethod; // "Meetup" | "Ghn"
  final String? shippingOrderCode;
  final num? shippingFee;
  final DateTime? expectedDeliveryAt;
  final String returnDeliveryMethod; // "Meetup" | "Ghn"
  final String? returnShippingOrderCode;
  final num? returnShippingFee;
  final DateTime? returnPickedAt;
  final DateTime? returnDeliveredAt;
  final DateTime? ownerConfirmedReturnAt;

  // Quá hạn, trả sớm, gia hạn, vượt cọc, chậm giao
  final int lateDays;
  final num lateFee;
  final num earlyReturnRefund;
  final num exceedDepositPenalty;
  final DateTime? pendingExtensionEndDate;
  final num pendingExtensionAmount;
  final bool canCancelOwnerDelayed;

  final int shiftedDays;
  final num lateDeliveryRefund;
  final int discountPercent; // ưu đãi thuê dài ngày đã trừ vào totalPrice
  final num discountAmount;
  final num platformFeePercent;

  /// Phí nền tảng của đơn này, vd. "5" hoặc "2,5"
  String get feeText => platformFeePercent == platformFeePercent.roundToDouble()
      ? platformFeePercent.toStringAsFixed(0)
      : platformFeePercent.toString().replaceAll('.', ',');
  final String? cancelReason;

  Rental.fromJson(Map<String, dynamic> j)
    : id = j['rentalId'] as int,
      itemId = j['itemId'] as int,
      itemName = (j['itemName'] ?? '') as String,
      itemImageUrl = j['itemImageUrl'] == null ? null : imageFullUrl(j['itemImageUrl'] as String),
      categoryName = (j['categoryName'] ?? '') as String,
      renterId = (j['renterId'] ?? '') as String,
      renterName = (j['renterName'] ?? '') as String,
      renterPhone = j['renterPhone'] as String?,
      ownerId = (j['ownerId'] ?? '') as String,
      ownerName = (j['ownerName'] ?? '') as String,
      ownerPhone = j['ownerPhone'] as String?,
      startDate = DateTime.parse(j['startDate'] as String),
      endDate = DateTime.parse(j['endDate'] as String),
      pricePerDay = (j['pricePerDay'] ?? 0) as num,
      totalPrice = (j['totalPrice'] ?? 0) as num,
      depositAmount = (j['depositAmount'] ?? 0) as num,
      status = (j['status'] ?? '') as String,
      requestNote = j['requestNote'] as String?,
      requestedAt = DateTime.parse(j['requestedAt'] as String),
      approvedAt = j['approvedAt'] == null ? null : DateTime.parse(j['approvedAt'] as String),
      receivedAt = _parse(j['receivedAt']),
      returnedAt = _parse(j['returnedAt']),
      damageAmount = (j['damageAmount'] ?? 0) as num,
      damageNote = j['damageNote'] as String?,
      disputeReason = j['disputeReason'] as String?,
      disputeType = j['disputeType'] as String?,
      hiddenDefectReportedAt = _parse(j['hiddenDefectReportedAt']),
      disputeEvidenceUrls = ((j['disputeEvidenceUrls'] ?? []) as List).cast<String>(),
      resolutionNote = j['resolutionNote'] as String?,
      inspectionDeadline = _parse(j['inspectionDeadline']),
      ownerInspectionDeadline = _parse(j['ownerInspectionDeadline']),
      renterResponseDeadline = _parse(j['renterResponseDeadline']),
      deliveryMethod = (j['deliveryMethod'] ?? 'Meetup') as String,
      shippingOrderCode = j['shippingOrderCode'] as String?,
      shippingFee = j['shippingFee'] as num?,
      expectedDeliveryAt = _parse(j['expectedDeliveryAt']),
      returnDeliveryMethod = (j['returnDeliveryMethod'] ?? j['deliveryMethod'] ?? 'Meetup') as String,
      returnShippingOrderCode = j['returnShippingOrderCode'] as String?,
      returnShippingFee = j['returnShippingFee'] as num?,
      returnPickedAt = _parse(j['returnPickedAt']),
      returnDeliveredAt = _parse(j['returnDeliveredAt']),
      ownerConfirmedReturnAt = _parse(j['ownerConfirmedReturnAt']),
      lateDays = (j['lateDays'] ?? 0) as int,
      lateFee = (j['lateFee'] ?? 0) as num,
      earlyReturnRefund = (j['earlyReturnRefund'] ?? 0) as num,
      exceedDepositPenalty = (j['exceedDepositPenalty'] ?? 0) as num,
      pendingExtensionEndDate = _parse(j['pendingExtensionEndDate']),
      pendingExtensionAmount = (j['pendingExtensionAmount'] ?? 0) as num,
      canCancelOwnerDelayed = (j['canCancelOwnerDelayed'] ?? false) as bool,
      shiftedDays = (j['shiftedDays'] ?? 0) as int,
      lateDeliveryRefund = (j['lateDeliveryRefund'] ?? 0) as num,
      discountPercent = (j['discountPercent'] ?? 0) as int,
      discountAmount = (j['discountAmount'] ?? 0) as num,
      platformFeePercent = (j['platformFeePercent'] ?? 5) as num,
      cancelReason = j['cancelReason'] as String?;

  bool get isShipping => deliveryMethod == 'Ghn';

  bool get isReturnShipping => returnDeliveryMethod == 'Ghn';

  bool get hasPendingExtension => pendingExtensionEndDate != null && pendingExtensionAmount > 0;

  static DateTime? _parse(dynamic v) => v == null ? null : _asUtc(DateTime.parse(v as String));

  static bool _passed(DateTime? deadline) => deadline != null && DateTime.now().toUtc().isAfter(_asUtc(deadline));

  /// Còn trong khung giờ vàng (InspectionWindowHours giờ đầu) kể từ lúc nhận đồ để báo lỗi ẩn từ trước.
  bool get inInspectionWindow =>
      status == 'Rented' && inspectionDeadline != null && DateTime.now().toUtc().isBefore(_asUtc(inspectionDeadline!));

  Duration get inspectionRemaining {
    if (inspectionDeadline == null) return Duration.zero;
    final diff = _asUtc(inspectionDeadline!).difference(DateTime.now().toUtc());
    return diff.isNegative ? Duration.zero : diff;
  }

  String? get disputeTypeLabel => switch (disputeType) {
    'SuspectedSwap' => tr('Cảnh báo nghi tráo / giao sai đồ'),
    'DeliveryRejected' => tr('Từ chối nhận hàng (Giao sai / Hư hỏng sẵn)'),
    'HiddenDefect' => tr('Báo lỗi ẩn trong khung giờ vàng'),
    'DamageClaim' => tr('Khiếu nại bồi thường hư hỏng'),
    'ReturnNotReceived' => tr('Chủ đồ báo chưa nhận lại được đồ'),
    'SilentOwnerReturn' => tr('Chủ đồ quá hạn chưa xác nhận nhận lại đồ'),
    _ => null,
  };

  /// Chủ đồ quá hạn kiểm tra (cài đặt hệ thống) chưa kiểm tra đồ: người thuê được tự hoàn tất / yêu cầu Admin xác minh.
  bool get renterCanForceComplete => status == 'Returned' && _passed(ownerInspectionDeadline);

  /// Người thuê quá hạn phản hồi bồi thường: chủ đồ được chốt mức đã đề nghị.
  bool get ownerCanFinalizeDamage => status == 'DamageClaimed' && _passed(renterResponseDeadline);

  /// Tiền người thuê phải trả khi thanh toán (thuê + cọc + phí ship chiều đi nếu có).
  num get amountToPay => totalPrice + depositAmount + (shippingFee ?? 0);

  int get days => endDate.difference(startDate).inDays + 1;

  /// Chủ đồ được hủy đơn đã duyệt nếu người thuê chưa thanh toán sau hạn trong cài đặt hệ thống.
  bool get ownerCanCancel =>
      status == 'Approved' &&
      approvedAt != null &&
      DateTime.now().toUtc().difference(_asUtc(approvedAt!)) >= Duration(hours: AppConfig.paymentTimeoutHours);

  // Server trả giờ UTC nhưng có thể thiếu chữ "Z".
  static DateTime _asUtc(DateTime d) => d.isUtc ? d : DateTime.utc(d.year, d.month, d.day, d.hour, d.minute, d.second);
}

// Theo RentalStatus trong RentMate.Core.
Map<String, String> get rentalStatusLabels => {
  'Pending': tr('Chờ duyệt'),
  'Approved': tr('Chờ thanh toán'),
  'WaitingForPickup': tr('Chờ nhận đồ'),
  'Rejected': tr('Bị từ chối'),
  'Cancelled': tr('Đã hủy'),
  'Rented': tr('Đang thuê'),
  'Returned': tr('Đã trả đồ'),
  'Completed': tr('Hoàn tất'),
  'Overdue': tr('Quá hạn'),
  'DamageClaimed': tr('Chờ xác nhận bồi thường'),
  'Disputed': tr('Đang khiếu nại'),
};

class RentalService {
  Future<List<Rental>> getMyRentals() async {
    final res = await withApiTimeout(
      http.get(Uri.parse('$apiBaseUrl/api/Rentals/my'), headers: await AuthService().authHeaders()),
    );
    checkResponse(res);
    return (jsonDecode(res.body) as List).map((e) => Rental.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<void> createRental({
    required int itemId,
    required DateTime startDate,
    required DateTime endDate,
    String? note,
    ShipTo? shipTo,
  }) async {
    final res = await withApiTimeout(
      http.post(
        Uri.parse('$apiBaseUrl/api/Rentals'),
        headers: await AuthService().authHeaders(),
        body: jsonEncode({
          'itemId': itemId,
          'startDate': _dateOnly(startDate),
          'endDate': _dateOnly(endDate),
          'requestNote': (note == null || note.isEmpty) ? null : note,
          // 1 = gặp trực tiếp, 2 = giao qua GHN
          'deliveryMethod': shipTo == null ? 1 : 2,
          if (shipTo != null) ...shipTo.toJson(),
        }),
      ),
    );
    checkResponse(res);
  }

  /// action: approve | reject | pay | cancel | pickup | return | complete | accept-damage
  Future<void> updateStatus(int rentalId, String action) async {
    final res = await withApiTimeout(
      http.put(
        Uri.parse('$apiBaseUrl/api/Rentals/$rentalId/$action'),
        headers: await AuthService().authHeaders(),
      ),
    );
    checkResponse(res);
  }

  /// Hủy đơn, có thể kèm lý do (vd. từ chối nhận vì đồ khác tin đăng).
  Future<void> cancel(int rentalId, {String? reason}) async {
    final res = await withApiTimeout(
      http.put(
        Uri.parse('$apiBaseUrl/api/Rentals/$rentalId/cancel'),
        headers: await AuthService().authHeaders(),
        body: jsonEncode({'reason': reason}),
      ),
    );
    checkResponse(res);
  }

  /// Hoàn tất đơn. Chủ đồ gửi số tiền trừ cọc (0 = hoàn đủ); người thuê gọi không kèm gì khi chủ đồ quá hạn kiểm tra.
  Future<void> complete(int rentalId, {num damageAmount = 0, String? damageNote}) async {
    final res = await withApiTimeout(
      http.put(
        Uri.parse('$apiBaseUrl/api/Rentals/$rentalId/complete'),
        headers: await AuthService().authHeaders(),
        body: jsonEncode({'damageAmount': damageAmount, 'damageNote': damageNote}),
      ),
    );
    checkResponse(res);
  }

  Future<void> dispute(int rentalId, String reason) async {
    final res = await withApiTimeout(
      http.put(
        Uri.parse('$apiBaseUrl/api/Rentals/$rentalId/dispute'),
        headers: await AuthService().authHeaders(),
        body: jsonEncode({'reason': reason}),
      ),
    );
    checkResponse(res);
  }

  /// Người thuê từ chối nhận hàng (giao sai / hư hỏng sẵn) khi đang WaitingForPickup → chuyển Disputed.
  Future<void> rejectDelivery(int rentalId, {required String reason, List<XFile> images = const []}) async {
    final headers = await AuthService().authHeaders();
    headers.remove('Content-Type');
    final req = http.MultipartRequest('POST', Uri.parse('$apiBaseUrl/api/Rentals/$rentalId/reject-delivery'))
      ..headers.addAll(headers)
      ..fields['reason'] = reason;
    for (final f in images) {
      req.files.add(await http.MultipartFile.fromPath('files', f.path, filename: f.name));
    }
    final res = await withApiTimeout(http.Response.fromStream(await withApiTimeout(req.send())));
    checkResponse(res);
  }

  /// Người thuê báo lỗi ẩn trong khung giờ vàng (InspectionWindowHours giờ đầu) khi đang Rented → chuyển Disputed.
  Future<void> reportHiddenDefect(int rentalId, {required String reason, required List<XFile> images}) async {
    final headers = await AuthService().authHeaders();
    headers.remove('Content-Type');
    final req = http.MultipartRequest('POST', Uri.parse('$apiBaseUrl/api/Rentals/$rentalId/report-hidden-defect'))
      ..headers.addAll(headers)
      ..fields['reason'] = reason;
    for (final f in images) {
      req.files.add(await http.MultipartFile.fromPath('files', f.path, filename: f.name));
    }
    final res = await withApiTimeout(http.Response.fromStream(await withApiTimeout(req.send())));
    checkResponse(res);
  }

  /// Chủ đồ xác nhận đã nhận lại đồ (Meetup hoặc GHN).
  Future<void> confirmReturnReceived(int rentalId) => updateStatus(rentalId, 'confirm-return-received');

  /// Chủ đồ báo chưa nhận lại được đồ → chuyển Disputed khóa cọc.
  Future<void> reportReturnNotReceived(int rentalId, {String? reason}) async {
    final res = await withApiTimeout(
      http.put(
        Uri.parse('$apiBaseUrl/api/Rentals/$rentalId/report-not-returned'),
        headers: await AuthService().authHeaders(),
        body: jsonEncode({'reason': reason}),
      ),
    );
    checkResponse(res);
  }

  /// Người thuê gửi yêu cầu gia hạn ngày trả (tạm trừ phí gia hạn vào Escrow).
  Future<void> requestExtension(int rentalId, DateTime newEndDate) async {
    final res = await withApiTimeout(
      http.post(
        Uri.parse('$apiBaseUrl/api/Rentals/$rentalId/extend'),
        headers: await AuthService().authHeaders(),
        body: jsonEncode({'newEndDate': _dateOnly(newEndDate)}),
      ),
    );
    checkResponse(res);
  }

  /// Chủ đồ đồng ý gia hạn.
  Future<void> approveExtension(int rentalId) => updateStatus(rentalId, 'extend/approve');

  /// Chủ đồ từ chối hoặc người thuê hủy yêu cầu gia hạn → hoàn 100%.
  Future<void> rejectExtension(int rentalId) => updateStatus(rentalId, 'extend/reject');

  /// Người thuê hủy đơn khi chủ đồ chậm giao quá 24h sau ngày bắt đầu thuê.
  Future<void> cancelOwnerDelayed(int rentalId) => updateStatus(rentalId, 'cancel-owner-delayed');

  /// Lấy danh sách tin nhắn trao đổi trong đơn thuê.
  Future<List<ChatMessage>> getMessages(int rentalId) async {
    final res = await withApiTimeout(
      http.get(
        Uri.parse('$apiBaseUrl/api/Rentals/$rentalId/messages'),
        headers: await AuthService().authHeaders(),
      ),
    );
    checkResponse(res);
    return (jsonDecode(res.body) as List).map((e) => ChatMessage.fromJson(e as Map<String, dynamic>)).toList();
  }

  /// Gửi tin nhắn mới trong đơn thuê (tự che SĐT trước khi thanh toán vào Ví tạm giữ).
  Future<ChatMessage> sendMessage(int rentalId, String content) async {
    final res = await withApiTimeout(
      http.post(
        Uri.parse('$apiBaseUrl/api/Rentals/$rentalId/messages'),
        headers: await AuthService().authHeaders(),
        body: jsonEncode({'content': content}),
      ),
    );
    checkResponse(res);
    return ChatMessage.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  // Gửi đúng ngày đã chọn, không kèm giờ/múi giờ để server không lệch sang ngày khác.
  String _dateOnly(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

/// Một tin nhắn trong phòng chat của đơn thuê.
class ChatMessage {
  final int id;
  final int rentalId;
  final String senderId;
  final String senderName;
  final bool isMine;
  final String content;
  final DateTime createdAt;

  ChatMessage.fromJson(Map<String, dynamic> j)
    : id = (j['chatMessageId'] ?? 0) as int,
      rentalId = (j['rentalId'] ?? 0) as int,
      senderId = (j['senderId'] ?? '') as String,
      senderName = (j['senderName'] ?? '') as String,
      isMine = (j['isMine'] ?? false) as bool,
      content = (j['content'] ?? '') as String,
      createdAt = DateTime.parse(j['createdAt'] as String);
}

/// Địa chỉ nhận hàng khi chọn giao qua GHN.
class ShipTo {
  final String name;
  final String phone;
  final String address;
  final int districtId;
  final String wardCode;
  final String areaText;
  const ShipTo({
    required this.name,
    required this.phone,
    required this.address,
    required this.districtId,
    required this.wardCode,
    required this.areaText,
  });

  Map<String, dynamic> toJson() => {
    'shipToName': name,
    'shipToPhone': phone,
    'shipToAddress': address,
    'shipToDistrictId': districtId,
    'shipToWardCode': wardCode,
    'shipToAreaText': areaText,
  };
}
