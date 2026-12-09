import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'auth_service.dart';
import 'item_service.dart';

/// Ảnh banner động trên Trang chủ do quản trị viên tải lên trên AdminSite:
/// - HomeBackground: ảnh nền cố định toàn màn hình Trang chủ
/// - OurBlog: ảnh bìa mục "Our Blog" trên Trang chủ
class BannerService {
  Future<({List<String> home, List<String> blog})> getActiveBanners() async {
    try {
      final res = await http.get(Uri.parse('$apiBaseUrl/api/Banners'));
      if (res.statusCode != 200) return (home: const <String>[], blog: const <String>[]);
      final home = <String>[];
      final blog = <String>[];
      for (final raw in (jsonDecode(res.body) as List)) {
        final map = raw as Map<String, dynamic>;
        final url = imageFullUrl(map['imageUrl'] as String, maxWidth: 900);
        final placement = (map['placement'] ?? 'HomeBackground').toString();
        if (placement == 'OurBlog') {
          blog.add(url);
        } else {
          home.add(url);
        }
      }
      return (home: home, blog: blog);
    } catch (_) {
      return (home: const <String>[], blog: const <String>[]);
    }
  }
}

/// Banner dùng chung cho Trang chủ (tải khi mở app và khi kéo làm mới).
class BannerCenter {
  static final banners = ValueNotifier<List<String>>(const []);
  static final blogBanners = ValueNotifier<List<String>>(const []);

  static Future<void> load() async {
    final res = await BannerService().getActiveBanners();
    if (res.home.isNotEmpty || banners.value.isNotEmpty) banners.value = res.home;
    if (res.blog.isNotEmpty || blogBanners.value.isNotEmpty) blogBanners.value = res.blog;
  }
}
