import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

import 'auth_service.dart';
import 'item_service.dart' show imageFullUrl;

class Profile {
  final String userId;
  final String fullName;
  final String email;
  final String phoneNumber;
  final String address;
  final String? avatarUrl; // null nếu chưa có ảnh đại diện
  final DateTime createdAt;
  final String? citizenIdNumber;
  final String? citizenIdFrontUrl;
  final String? citizenIdBackUrl;
  final String identityStatus; // None | Pending | Verified | Rejected
  final String? identityRejectionReason;
  final DateTime? identityVerifiedAt;
  final num unpaidPenaltyAmount;
  final int ownerFaultCancelCount;

  bool get isIdentityVerified => identityStatus == 'Verified';

  Profile.fromJson(Map<String, dynamic> j)
    : userId = (j['userId'] ?? '') as String,
      fullName = (j['fullName'] ?? '') as String,
      email = (j['email'] ?? '') as String,
      phoneNumber = (j['phoneNumber'] ?? '') as String,
      address = (j['address'] ?? '') as String,
      avatarUrl = j['avatarUrl'] == null ? null : imageFullUrl(j['avatarUrl'] as String),
      createdAt = DateTime.parse(j['createdAt'] as String),
      citizenIdNumber = j['citizenIdNumber'] as String?,
      citizenIdFrontUrl = j['citizenIdFrontUrl'] == null ? null : imageFullUrl(j['citizenIdFrontUrl'] as String),
      citizenIdBackUrl = j['citizenIdBackUrl'] == null ? null : imageFullUrl(j['citizenIdBackUrl'] as String),
      identityStatus = (j['identityStatus'] ?? 'None') as String,
      identityRejectionReason = j['identityRejectionReason'] as String?,
      identityVerifiedAt = j['identityVerifiedAt'] == null ? null : DateTime.parse(j['identityVerifiedAt'] as String),
      unpaidPenaltyAmount = (j['unpaidPenaltyAmount'] ?? 0) as num,
      ownerFaultCancelCount = (j['ownerFaultCancelCount'] ?? 0) as int;
}

/// Hồ sơ công khai của người khác (không có email, số điện thoại, địa chỉ).
class PublicProfile {
  final String userId;
  final String fullName;
  final String? avatarUrl;
  final DateTime createdAt;
  final bool isIdentityVerified;

  PublicProfile.fromJson(Map<String, dynamic> j)
    : userId = (j['userId'] ?? '') as String,
      fullName = (j['fullName'] ?? '') as String,
      avatarUrl = j['avatarUrl'] == null ? null : imageFullUrl(j['avatarUrl'] as String),
      createdAt = DateTime.parse(j['createdAt'] as String),
      isIdentityVerified = (j['isIdentityVerified'] ?? false) as bool;
}

class AccountService {
  Future<PublicProfile> getPublicProfile(String userId) async {
    final res = await withApiTimeout(
      http.get(Uri.parse('$apiBaseUrl/api/Users/$userId'), headers: await AuthService().authHeaders()),
    );
    checkResponse(res);
    return PublicProfile.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  Future<Profile> getProfile() async {
    final res = await withApiTimeout(
      http.get(Uri.parse('$apiBaseUrl/api/Account/me'), headers: await AuthService().authHeaders()),
    );
    checkResponse(res);
    return Profile.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  Future<Profile> updateProfile({
    required String fullName,
    required String phoneNumber,
    required String address,
  }) async {
    final res = await withApiTimeout(
      http.put(
        Uri.parse('$apiBaseUrl/api/Account/me'),
        headers: await AuthService().authHeaders(),
        body: jsonEncode({'fullName': fullName, 'phoneNumber': phoneNumber, 'address': address.isEmpty ? null : address}),
      ),
    );
    checkResponse(res);
    final profile = Profile.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
    await AuthService().saveFullName(profile.fullName);
    return profile;
  }

  Future<Profile> uploadAvatar(XFile file) async {
    final headers = await AuthService().authHeaders();
    headers.remove('Content-Type'); // MultipartRequest tự đặt Content-Type
    final req = http.MultipartRequest('POST', Uri.parse('$apiBaseUrl/api/Account/avatar'))
      ..headers.addAll(headers)
      ..files.add(await http.MultipartFile.fromPath('file', file.path, filename: file.name));
    final res = await withApiTimeout(http.Response.fromStream(await withApiTimeout(req.send())));
    checkResponse(res);
    return Profile.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  /// Gửi số CCCD 12 số kèm ảnh mặt trước & mặt sau để AI kiểm tra sơ bộ và quản trị duyệt.
  Future<Profile> submitIdentity({
    required String citizenIdNumber,
    required XFile frontFile,
    required XFile backFile,
  }) async {
    final headers = await AuthService().authHeaders();
    headers.remove('Content-Type');
    final req = http.MultipartRequest('POST', Uri.parse('$apiBaseUrl/api/Account/identity'))
      ..headers.addAll(headers)
      ..fields['citizenIdNumber'] = citizenIdNumber.trim()
      ..files.add(await http.MultipartFile.fromPath('frontFile', frontFile.path, filename: frontFile.name))
      ..files.add(await http.MultipartFile.fromPath('backFile', backFile.path, filename: backFile.name));
    final res = await withApiTimeout(
      http.Response.fromStream(await withApiTimeout(req.send(), timeout: aiApiTimeout)),
      timeout: aiApiTimeout,
    );
    checkResponse(res);
    return Profile.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
  }

  /// Đổi mật khẩu xong server cấp token mới (token cũ ở mọi máy hết hiệu lực).
  Future<void> changePassword(String currentPassword, String newPassword) async {
    final res = await withApiTimeout(
      http.put(
        Uri.parse('$apiBaseUrl/api/Account/password'),
        headers: await AuthService().authHeaders(),
        body: jsonEncode({'currentPassword': currentPassword, 'newPassword': newPassword}),
      ),
    );
    checkResponse(res);
    await AuthService().saveSession(jsonDecode(res.body) as Map<String, dynamic>);
  }
}
