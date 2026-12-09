import 'dart:convert';

import 'package:http/http.dart' as http;

import 'auth_service.dart';

/// Một dòng tỉnh / quận / phường lấy từ GHN.
class AddressOption {
  final String id;
  final String name;
  AddressOption.fromJson(Map<String, dynamic> j) : id = '${j['id']}', name = (j['name'] ?? '') as String;
}

/// Một mốc trên dòng thời gian giao nhận.
class ShippingStep {
  final String title;
  final String? detail;
  final DateTime? time;
  final bool done;
  ShippingStep.fromJson(Map<String, dynamic> j)
    : title = (j['title'] ?? '') as String,
      detail = j['detail'] as String?,
      time = j['time'] == null ? null : DateTime.parse(j['time'] as String),
      done = (j['done'] ?? false) as bool;
}

class ShippingTracking {
  final String deliveryMethod; // "Meetup" | "Ghn"
  final String? orderCode;
  final String? statusText;
  final num? shippingFee;
  final DateTime? expectedDeliveryAt;
  final String? shipToText;
  final String returnDeliveryMethod; // "Meetup" | "Ghn"
  final String? returnOrderCode;
  final String? returnStatusText;
  final num? returnShippingFee;
  final DateTime? returnPickedAt;
  final DateTime? returnDeliveredAt;
  final String? warning;
  final List<ShippingStep> steps;

  ShippingTracking.fromJson(Map<String, dynamic> j)
    : deliveryMethod = (j['deliveryMethod'] ?? 'Meetup') as String,
      orderCode = j['orderCode'] as String?,
      statusText = j['statusText'] as String?,
      shippingFee = j['shippingFee'] as num?,
      expectedDeliveryAt = j['expectedDeliveryAt'] == null ? null : DateTime.parse(j['expectedDeliveryAt'] as String),
      shipToText = j['shipToText'] as String?,
      returnDeliveryMethod = (j['returnDeliveryMethod'] ?? j['deliveryMethod'] ?? 'Meetup') as String,
      returnOrderCode = j['returnOrderCode'] as String?,
      returnStatusText = j['returnStatusText'] as String?,
      returnShippingFee = j['returnShippingFee'] as num?,
      returnPickedAt = j['returnPickedAt'] == null ? null : DateTime.parse(j['returnPickedAt'] as String),
      returnDeliveredAt = j['returnDeliveredAt'] == null ? null : DateTime.parse(j['returnDeliveredAt'] as String),
      warning = j['warning'] as String?,
      steps = ((j['steps'] ?? []) as List).map((e) => ShippingStep.fromJson(e as Map<String, dynamic>)).toList();
}

/// Giao hàng qua GHN (Api gọi GHN hộ app).
class ShippingService {
  Future<bool> isEnabled() async {
    try {
      final res = await http.get(
        Uri.parse('$apiBaseUrl/api/shipping/enabled'),
        headers: await AuthService().authHeaders(),
      );
      checkResponse(res);
      return (jsonDecode(res.body) as Map<String, dynamic>)['enabled'] == true;
    } catch (_) {
      return false;
    }
  }

  Future<List<AddressOption>> provinces() => _list('provinces');
  Future<List<AddressOption>> districts(String provinceId) => _list('districts?provinceId=$provinceId');
  Future<List<AddressOption>> wards(String districtId) => _list('wards?districtId=$districtId');

  Future<List<AddressOption>> _list(String path) async {
    final res = await http.get(Uri.parse('$apiBaseUrl/api/shipping/$path'), headers: await AuthService().authHeaders());
    checkResponse(res);
    return (jsonDecode(res.body) as List).map((e) => AddressOption.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<ShippingTracking> tracking(int rentalId) async {
    final res = await http.get(
      Uri.parse('$apiBaseUrl/api/Rentals/$rentalId/shipping'),
      headers: await AuthService().authHeaders(),
    );
    checkResponse(res);
    return ShippingTracking.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  /// Ước tính phí vận chuyển GHN chiều đi trước khi đặt đơn.
  Future<num> estimateFee(String districtId, String wardCode, {int weightGram = 1000}) async {
    final res = await http.get(
      Uri.parse('$apiBaseUrl/api/shipping/estimate-fee?districtId=$districtId&wardCode=$wardCode&weightGram=$weightGram'),
      headers: await AuthService().authHeaders(),
    );
    checkResponse(res);
    return ((jsonDecode(res.body) as Map<String, dynamic>)['fee'] ?? 0) as num;
  }

  /// Chủ đồ gửi hàng: Api tạo vận đơn GHN.
  Future<void> createShipment(int rentalId, int weightGram) async {
    final res = await http.post(
      Uri.parse('$apiBaseUrl/api/Rentals/$rentalId/shipment'),
      headers: await AuthService().authHeaders(),
      body: jsonEncode({'weightGram': weightGram}),
    );
    checkResponse(res);
  }

  /// Chuyển chiều trả của đơn Meetup sang GHN nếu người thuê bận.
  Future<void> switchReturnToGhn(int rentalId) async {
    final res = await http.put(
      Uri.parse('$apiBaseUrl/api/Rentals/$rentalId/switch-return-ghn'),
      headers: await AuthService().authHeaders(),
    );
    checkResponse(res);
  }

  /// Người thuê tạo vận đơn GHN chiều trả về (sau khi lập biên bản RenterReturned).
  Future<void> createReturnShipment(int rentalId, int weightGram, {bool switchToGhn = false, String? fromAddress}) async {
    final res = await http.post(
      Uri.parse('$apiBaseUrl/api/Rentals/$rentalId/return-shipment'),
      headers: await AuthService().authHeaders(),
      body: jsonEncode({
        'weightGram': weightGram,
        'switchToGhn': switchToGhn,
        if (fromAddress != null && fromAddress.trim().isNotEmpty) 'fromAddress': fromAddress.trim(),
      }),
    );
    checkResponse(res);
  }
}
