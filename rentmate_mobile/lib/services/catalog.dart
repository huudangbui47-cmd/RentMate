import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/l10n.dart';
import 'item_service.dart';
import 'rental_service.dart';
import 'view_history.dart';

/// Dữ liệu dùng chung cho Trang chủ, Khám phá và Tìm kiếm: danh sách đồ, danh mục, tỉnh/thành,
/// khu vực đang chọn (nhớ cho lần mở app sau) và điểm gợi ý "Dành cho bạn".
class Catalog {
  List<Item> items = [];
  List<Category> categories = [];
  List<String> provinces = [];
  String? province; // null = toàn quốc
  Map<int, double> _categoryScore = {};

  static const _provinceKey = 'home_province';

  Future<void> load({String? userId}) async {
    final service = ItemService();
    final results = await Future.wait([service.getItems(), service.getCategories(), service.getProvinces()]);
    items = results[0] as List<Item>;
    categories = results[1] as List<Category>;
    provinces = results[2] as List<String>;
    final saved = (await SharedPreferences.getInstance()).getString(_provinceKey);
    province = provinces.contains(saved) ? saved : null;
    _categoryScore = userId == null ? {} : await _buildCategoryScore(userId);
  }

  Future<void> setProvince(String? value) async {
    province = value;
    final prefs = await SharedPreferences.getInstance();
    if (value == null) {
      await prefs.remove(_provinceKey);
    } else {
      await prefs.setString(_provinceKey, value);
    }
  }

  List<Category> get parents => categories.where((c) => c.parentId == null).toList();

  List<Category> childrenOf(int parentId) => categories.where((c) => c.parentId == parentId).toList();

  /// Số đồ mỗi tỉnh (để khách biết chỗ nào có đồ)
  Map<String, int> get provinceCounts {
    final counts = <String, int>{};
    for (final i in items) {
      if (i.province != null) counts[i.province!] = (counts[i.province!] ?? 0) + 1;
    }
    return counts;
  }

  /// Điểm giảm một nửa sau mỗi 7 ngày.
  static double _decay(DateTime at) => pow(0.5, DateTime.now().difference(at).inHours / (24 * 7)).toDouble();

  /// Điểm sở thích theo danh mục: xem chi tiết = 2, đã thuê = 5, giảm dần theo thời gian.
  /// Danh mục cha cũng được cộng một nửa để gợi ý cả các danh mục con "anh em".
  Future<Map<int, double>> _buildCategoryScore(String userId) async {
    final parentOf = {for (final c in categories) c.id: c.parentId};
    final scores = <int, double>{};
    void add(int categoryId, double points) {
      scores[categoryId] = (scores[categoryId] ?? 0) + points;
      final parent = parentOf[categoryId];
      if (parent != null) scores[parent] = (scores[parent] ?? 0) + points / 2;
    }

    for (final v in await ViewHistory.load(userId)) {
      add(v.categoryId, 2 * _decay(v.viewedAt));
    }
    try {
      final categoryOfItem = {for (final i in items) i.id: i.categoryId};
      for (final r in await RentalService().getMyRentals()) {
        final categoryId = categoryOfItem[r.itemId];
        if (r.renterId == userId && categoryId != null) add(categoryId, 5 * _decay(r.requestedAt));
      }
    } catch (_) {
      // Không tải được đơn thuê thì vẫn gợi ý theo lượt xem
    }
    return scores;
  }

  bool get hasPersonalScore => _categoryScore.isNotEmpty;

  double score(Item item) {
    final parent = categories.where((c) => c.id == item.categoryId).firstOrNull?.parentId;
    return (_categoryScore[item.categoryId] ?? 0) +
        (parent == null ? 0 : (_categoryScore[parent] ?? 0) / 2) +
        0.1 * item.rentCount;
  }

  /// Lọc + sắp xếp theo [filter] (khu vực lấy theo khu vực đang chọn).
  List<Item> apply(ItemFilter filter) {
    final keyword = filter.query.trim().toLowerCase();
    final list = items.where((i) {
      if (province != null && i.province != province) return false;
      if (!_matchesCategory(i, filter)) return false;
      if (keyword.isNotEmpty &&
          !i.name.toLowerCase().contains(keyword) &&
          !(i.brand ?? '').toLowerCase().contains(keyword) &&
          !i.description.toLowerCase().contains(keyword) &&
          !tr(i.categoryName).toLowerCase().contains(keyword)) {
        return false;
      }
      if (filter.brands.isNotEmpty) {
        final b = (i.brand ?? '').trim().toLowerCase();
        if (b.isEmpty || !filter.brands.any((selected) => selected.toLowerCase() == b)) return false;
      }
      if (filter.minPrice != null && i.pricePerDay < filter.minPrice!) return false;
      if (filter.maxPrice != null && i.pricePerDay > filter.maxPrice!) return false;
      if (filter.conditions.isNotEmpty && !filter.conditions.contains(i.condition)) return false;
      if (filter.dealsOnly && !i.hasDeal) return false;
      if (filter.availableOnly && i.status == 'Rented') return false;
      return true;
    }).toList();
    int newestFirst(Item a, Item b) => b.createdAt.compareTo(a.createdAt);
    switch (filter.sort) {
      case 'forYou':
        final s = {for (final i in list) i.id: score(i)};
        list.sort((a, b) {
          final c = s[b.id]!.compareTo(s[a.id]!);
          return c != 0 ? c : newestFirst(a, b);
        });
      case 'popular':
        list.sort((a, b) {
          final c = b.rentCount.compareTo(a.rentCount);
          return c != 0 ? c : newestFirst(a, b);
        });
      case 'deals':
        list.sort((a, b) {
          final c = b.discountPercent.compareTo(a.discountPercent);
          return c != 0 ? c : newestFirst(a, b);
        });
      case 'priceAsc':
        list.sort((a, b) => a.pricePerDay.compareTo(b.pricePerDay));
      case 'priceDesc':
        list.sort((a, b) => b.pricePerDay.compareTo(a.pricePerDay));
      default:
        list.sort(newestFirst);
    }
    return list;
  }

  bool _matchesCategory(Item item, ItemFilter f) {
    if (f.childId != null) return item.categoryId == f.childId;
    if (f.parentId == null) return true;
    if (item.categoryId == f.parentId) return true;
    // Chọn danh mục cha thì hiện cả đồ thuộc các danh mục con của nó
    return categories.any((c) => c.id == item.categoryId && c.parentId == f.parentId);
  }
}

/// Điều kiện lọc của màn Khám phá.
class ItemFilter {
  String query;
  int? parentId;
  int? childId;
  num? minPrice;
  num? maxPrice;
  Set<String> conditions;
  Set<String> brands;
  bool dealsOnly;
  bool availableOnly;
  String sort;

  ItemFilter({
    this.query = '',
    this.parentId,
    this.childId,
    this.minPrice,
    this.maxPrice,
    Set<String>? conditions,
    Set<String>? brands,
    this.dealsOnly = false,
    this.availableOnly = false,
    this.sort = 'popular',
  }) : conditions = conditions ?? {},
       brands = brands ?? {};

  ItemFilter copy() => ItemFilter(
    query: query,
    parentId: parentId,
    childId: childId,
    minPrice: minPrice,
    maxPrice: maxPrice,
    conditions: {...conditions},
    brands: {...brands},
    dealsOnly: dealsOnly,
    availableOnly: availableOnly,
    sort: sort,
  );

  /// Số điều kiện đang bật trong bảng Bộ lọc (hiện trên nút "Bộ lọc ①")
  int get activeCount =>
      (minPrice != null || maxPrice != null ? 1 : 0) +
      (conditions.isNotEmpty ? 1 : 0) +
      (brands.isNotEmpty ? 1 : 0) +
      (dealsOnly ? 1 : 0) +
      (availableOnly ? 1 : 0);

  static Map<String, String> get sortTitles => {
    'forYou': tr('Dành cho bạn'),
    'popular': tr('Phổ biến'),
    'newest': tr('Mới đăng'),
    'deals': tr('Ưu đãi'),
    'priceAsc': tr('Giá thấp → cao'),
    'priceDesc': tr('Giá cao → thấp'),
  };
}

/// Lịch sử tìm kiếm (lưu trên máy), mới nhất đứng đầu, tối đa 12 từ khóa.
class SearchHistory {
  static const _key = 'search_history';

  static Future<List<String>> load() async => (await SharedPreferences.getInstance()).getStringList(_key) ?? [];

  static Future<void> add(String keyword) async {
    final k = keyword.trim();
    if (k.isEmpty) return;
    final list = (await load())..removeWhere((e) => e.toLowerCase() == k.toLowerCase());
    list.insert(0, k);
    await (await SharedPreferences.getInstance()).setStringList(_key, list.take(12).toList());
  }

  static Future<void> remove(String keyword) async {
    final list = (await load())..remove(keyword);
    await (await SharedPreferences.getInstance()).setStringList(_key, list);
  }

  static Future<void> clear() async => (await SharedPreferences.getInstance()).remove(_key);
}
