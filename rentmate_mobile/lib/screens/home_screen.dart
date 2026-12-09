import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../services/auth_service.dart';
import '../services/banner_service.dart';
import '../services/catalog.dart';
import '../services/item_service.dart';
import '../services/rental_service.dart';
import '../theme.dart';
import '../widgets/kit.dart';
import '../widgets/ubi.dart';
import '../widgets/ui.dart';
import 'explore_screen.dart';
import 'guest_screen.dart';
import 'item_detail_screen.dart';
import 'main_shell.dart';
import 'my_rentals_screen.dart';
import 'notifications_screen.dart';

/// Trang chủ chuẩn Selmate:
/// Header khu vực + Yêu thích & Chuông → Tiêu đề 2 dòng + Search viên thuốc & Lọc →
/// Thẻ Đơn đang thuê (nếu có) → Khám phá danh mục (tab gạch chân + chip lọc nhanh) →
/// Nổi bật hôm nay (lưới 2 cột ảnh tràn khung) → Xu hướng trên RentMate (thẻ pill danh mục tròn 60x60) → Blog.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _catalog = Catalog();
  String? _userId;
  Rental? _activeRental;
  bool _loading = true;
  String? _error;

  int? _selectedParentId; // null = Tất cả
  String _selectedSort = 'popular'; // popular | newest | priceAsc | forYou

  static const _homeLimit = 12;
  static const _activeStatuses = {'Pending', 'Approved', 'WaitingForPickup', 'Rented'};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_catalog.items.isEmpty) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      _userId = await AuthService().getUserId();
      final futures = <Future<dynamic>>[
        _catalog.load(userId: _userId),
        BannerCenter.load(),
        if (_userId != null)
          RentalService().getMyRentals().catchError((_) => const <Rental>[])
        else
          Future.value(const <Rental>[]),
      ];
      final results = await Future.wait(futures);
      final rentals = results[2] as List<Rental>;
      final active = rentals.where((r) => _activeStatuses.contains(r.status)).firstOrNull;
      if (mounted) {
        setState(() {
          _activeRental = active;
          if (_selectedParentId != null && !_catalog.parents.any((c) => c.id == _selectedParentId)) {
            _selectedParentId = null;
          }
        });
        _precacheTopImages();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = errorText(e);
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  /// Nạp sẵn ảnh danh mục cha và banner Our Blog vào bộ nhớ đệm (disk + RAM).
  void _precacheTopImages() {
    for (final u in BannerCenter.blogBanners.value.take(1)) {
      precacheImage(CachedNetworkImageProvider(u, maxWidth: 900), context).catchError((_) {});
    }
    for (final c in _catalog.parents.take(6)) {
      if (c.imageUrl != null) {
        precacheImage(CachedNetworkImageProvider(c.imageUrl!, maxWidth: 360), context).catchError((_) {});
      }
    }
  }

  void _openItem(Item item) => Navigator.of(
    context,
  ).push(MaterialPageRoute(builder: (_) => ItemDetailScreen(itemId: item.id))).then((_) => _load());

  void _openExplore(ItemFilter filter) => Navigator.of(
    context,
  ).push(MaterialPageRoute(builder: (_) => ExploreScreen(initial: filter, standalone: true))).then((_) => _load());

  void _openActiveRental(Rental r) => Navigator.of(
    context,
  ).push(
    MaterialPageRoute(
      builder: (_) => RentalDetailScreen(rental: r, isOwner: r.ownerId == _userId),
    ),
  ).then((_) => _load());

  Future<void> _pickProvince() async {
    final changed = await pickProvince(context, _catalog);
    if (changed && mounted) {
      setState(() {});
    }
  }

  Future<void> _resetToAllProvinces() async {
    await _catalog.setProvince(null);
    if (mounted) {
      setState(() {});
    }
  }

  void _openNotifications() {
    if (_userId == null) {
      requireLogin(context, tr('xem thông báo'));
      return;
    }
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const NotificationsScreen()));
  }

  int _countForParent(Category parent) => _catalog.apply(ItemFilter(parentId: parent.id)).length;

  String? _thumbForParent(Category parent) {
    if (parent.imageUrl != null) return parent.imageUrl;
    final items = _catalog.apply(ItemFilter(parentId: parent.id));
    return items.where((i) => i.imageUrl != null).firstOrNull?.imageUrl;
  }

  @override
  Widget build(BuildContext context) {
    final effectiveSort = _selectedSort == 'forYou' && !_catalog.hasPersonalScore ? 'popular' : _selectedSort;
    final filteredItems = _catalog.apply(ItemFilter(parentId: _selectedParentId, sort: effectiveSort));

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          color: AppColors.primary,
          onRefresh: _load,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.only(top: 10, bottom: navPillSpace(context) + 18),
            children: [
              // 1. Header đỉnh trang: khu vực nhận đồ + 2 nút tròn 40x40 (Yêu thích & Thông báo)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: pagePadding),
                child: UbiLocationHeader(
                  place: _catalog.province ?? tr('Toàn quốc'),
                  onPlaceTap: _catalog.provinces.isEmpty ? null : _pickProvince,
                  actions: [
                    UbiIconButton(
                      icon: Icons.favorite_border_rounded,
                      tooltip: tr('Yêu thích'),
                      onTap: () => openShellTab?.call(MainShell.favoritesTab),
                    ),
                    if (_userId != null)
                      UbiBell(onTap: _openNotifications)
                    else
                      UbiIconButton(
                        icon: Icons.notifications_none_rounded,
                        tooltip: tr('Thông báo'),
                        onTap: _openNotifications,
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 18),

              // 2. Tiêu đề 2 dòng thanh thoát (w500, 24px) + Thanh Search viên thuốc & Nút tròn Bộ lọc 48x48
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: pagePadding),
                child: Text(
                  tr('Thuê đồ gần bạn,\ndùng thật an tâm.'),
                  style: kHead(24, weight: FontWeight.w500, lh: 31),
                ),
              ),
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: pagePadding),
                child: _searchPillBar(),
              ),

              // 3. Thẻ "Đơn đang thuê" (Active Deal - chỉ hiện khi đã đăng nhập & có đơn đang chạy)
              if (_activeRental != null) ...[
                const SizedBox(height: 18),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: pagePadding),
                  child: _activeDealCard(_activeRental!),
                ),
              ],

              const SizedBox(height: 22),

              if (_loading && _catalog.items.isEmpty)
                const Padding(padding: EdgeInsets.symmetric(vertical: 64), child: LoadingView())
              else if (_error != null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: pagePadding),
                  child: ErrorView(message: _error!, onRetry: _load),
                )
              else ...[
                // 4. Khám phá danh mục (không có "Xem tất cả" ở góc phải) + tab gạch chân + chip lọc nhanh
                if (_catalog.parents.isNotEmpty) ...[
                  UbiSectionTitle(tr('Khám phá danh mục'), size: 17),
                  const SizedBox(height: 10),
                  _categoryUnderlineTabs(),
                  const SizedBox(height: 12),
                ],
                _quickSortChips(),
                const SizedBox(height: 22),

                // 5. Nổi bật hôm nay (lưới 2 cột thẻ Selmate ảnh tràn khung 100%)
                UbiSectionTitle(
                  _selectedParentId == null ? tr('Nổi bật hôm nay') : _selectedParentTitle(),
                  size: 18,
                  action: tr('Xem tất cả'),
                  onAction: () => _openExplore(ItemFilter(parentId: _selectedParentId, sort: effectiveSort)),
                ),
                const SizedBox(height: 12),
                if (filteredItems.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: pagePadding),
                    child: Container(
                      padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Column(
                        children: [
                          EmptyView(
                            icon: Icons.search_off_rounded,
                            title: tr('Chưa có đồ ở khu vực này'),
                            subtitle: tr('Thử chọn khu vực khác hoặc xem toàn quốc.'),
                          ),
                          if (_catalog.province != null) ...[
                            const SizedBox(height: 12),
                            FilledButton(
                              onPressed: _resetToAllProvinces,
                              child: Text(tr('Xem toàn quốc')),
                            ),
                          ],
                        ],
                      ),
                    ),
                  )
                else
                  UbiProductGrid(items: filteredItems.take(_homeLimit).toList(), onTap: _openItem),

                // 6. Xu hướng trên RentMate (đặt PHÍA DƯỚI lưới sản phẩm, thẻ pill ngang 60x60 BoxFit.cover)
                if (_catalog.parents.isNotEmpty) ...[
                  const SizedBox(height: 26),
                  UbiSectionTitle(
                    tr('Xu hướng trên RentMate'),
                    size: 18,
                    action: tr('Xem tất cả'),
                    onAction: () => openShellTab?.call(MainShell.catalogTab),
                  ),
                  const SizedBox(height: 12),
                  _trendingCategoriesRow(),
                ],

                // 7. Blog của chúng tôi (gọn ở cuối trang, bo góc 20px, ảnh tràn khung)
                const SizedBox(height: 26),
                _ourBlogSection(),
              ],
            ],
          ),
        ),
      ),
    );
  }

  String _selectedParentTitle() {
    final parent = _catalog.parents.where((c) => c.id == _selectedParentId).firstOrNull;
    return parent == null ? tr('Nổi bật hôm nay') : tr(parent.name);
  }

  /// Thanh Search viên thuốc trắng + Nút tròn Bộ lọc 48x48.
  Widget _searchPillBar() {
    return Row(
      children: [
        Expanded(
          child: Material(
            color: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(28),
              side: const BorderSide(color: AppColors.border),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(28),
              onTap: () => _openExplore(ItemFilter()),
              child: SizedBox(
                height: 48,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      const Icon(Icons.search_rounded, size: 20, color: AppColors.muted),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          tr('Tìm máy ảnh, laptop, lều trại...'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: kText(14, FontWeight.w400, color: AppColors.hint),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Material(
          color: Colors.white,
          shape: const CircleBorder(side: BorderSide(color: AppColors.border)),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: () => _openExplore(ItemFilter()),
            child: const SizedBox(
              width: 48,
              height: 48,
              child: Icon(Icons.tune_rounded, size: 20, color: AppColors.ink),
            ),
          ),
        ),
      ],
    );
  }

  /// Thẻ "Đơn đang thuê" (Active Deal) với thanh tiến trình 4 vạch xanh lá mạ #8AC926.
  Widget _activeDealCard(Rental r) {
    final step = switch (r.status) {
      'Pending' => 1,
      'Approved' => 2,
      'WaitingForPickup' => 3,
      'Rented' => 4,
      _ => 1,
    };
    final labels = [tr('Đặt thuê'), tr('Đã duyệt'), tr('Giao nhận'), tr('Đang thuê')];
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: const BoxDecoration(color: AppColors.accent, shape: BoxShape.circle),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(tr('Đơn đang thuê'), style: kHead(14.5, weight: FontWeight.w600)),
              ),
              StatusBadge(rentalStatusLabels[r.status] ?? r.status, statusColor(r.status)),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              ItemThumb(
                categoryName: r.categoryName,
                imageUrl: r.itemImageUrl,
                size: 48,
                height: 48,
                radius: 12,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      r.itemName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: kHead(14, weight: FontWeight.w600),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${fmtDate(r.startDate)} – ${fmtDate(r.endDate)}',
                      style: kText(12, FontWeight.w400, color: AppColors.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              for (var i = 0; i < 4; i++) ...[
                if (i > 0) const SizedBox(width: 6),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        height: 5,
                        decoration: BoxDecoration(
                          color: i < step ? AppColors.accent : AppColors.border,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        labels[i],
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: kText(
                          10.5,
                          i < step ? FontWeight.w600 : FontWeight.w400,
                          color: i < step ? AppColors.ink : AppColors.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 42,
            child: FilledButton(
              onPressed: () => _openActiveRental(r),
              child: Text(tr('Xem đơn thuê')),
            ),
          ),
        ],
      ),
    );
  }

  /// Hàng tab chữ ngang có gạch chân xanh #2D6A4F ở tab đang chọn.
  Widget _categoryUnderlineTabs() {
    final tabs = <(int?, String)>[
      (null, tr('Tất cả')),
      for (final c in _catalog.parents) (c.id, tr(c.name)),
    ];
    return Container(
      height: 38,
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: pagePadding),
        itemCount: tabs.length,
        separatorBuilder: (_, _) => const SizedBox(width: 20),
        itemBuilder: (_, i) {
          final (id, label) = tabs[i];
          final active = _selectedParentId == id;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () {
              setState(() {
                _selectedParentId = id;
              });
            },
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Text(
                  label,
                  style: kText(
                    14,
                    active ? FontWeight.w600 : FontWeight.w400,
                    color: active ? AppColors.link : AppColors.muted,
                  ),
                ),
                const SizedBox(height: 8),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  height: 2.5,
                  width: active ? 28 : 0,
                  decoration: BoxDecoration(
                    color: AppColors.link,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  /// Hàng pill lọc nhanh: Phổ biến, Mới nhất, Giá thấp → cao, Gợi ý.
  Widget _quickSortChips() {
    final options = <(String, String)>[
      ('popular', tr('Phổ biến')),
      ('newest', tr('Mới nhất')),
      ('priceAsc', tr('Giá thấp → cao')),
      ('forYou', tr('Gợi ý')),
    ];
    return SizedBox(
      height: 38,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: pagePadding),
        itemCount: options.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (_, i) {
          final (key, label) = options[i];
          return UbiChip(
            label: label,
            selected: _selectedSort == key,
            onTap: () {
              setState(() {
                _selectedSort = key;
              });
            },
          );
        },
      ),
    );
  }

  /// Xu hướng trên RentMate: thẻ pill ngang lớn (borderRadius 44), ảnh tròn 60x60 BoxFit.cover tràn kín khung.
  Widget _trendingCategoriesRow() {
    final parents = _catalog.parents;
    return SizedBox(
      height: 76,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: pagePadding),
        itemCount: parents.length,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (_, i) {
          final c = parents[i];
          final thumb = _thumbForParent(c);
          final count = _countForParent(c);
          return Material(
            color: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(44),
              side: const BorderSide(color: AppColors.border),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => openCategoryScreen(context, _catalog, c).then((_) => _load()),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 18, 8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ClipOval(
                      child: SizedBox(
                        width: 60,
                        height: 60,
                        child: ColoredBox(
                          color: AppColors.imageBg,
                          child: thumb == null
                              ? Icon(ItemThumb.iconFor(c.name), size: 26, color: AppColors.primary)
                              : CutoutImage(
                                  thumb,
                                  background: AppColors.imageBg,
                                  cacheWidth: 200,
                                  fit: BoxFit.cover,
                                  fallback: Icon(ItemThumb.iconFor(c.name), size: 26, color: AppColors.primary),
                                ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 150),
                          child: Text(
                            tr(c.name),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: kHead(14, weight: FontWeight.w600, lh: 19),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          tr('{0} món', [count]),
                          style: kText(12, FontWeight.w400, color: AppColors.muted),
                        ),
                      ],
                    ),
                    const SizedBox(width: 8),
                    const Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.muted),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  /// Blog của chúng tôi: bo góc 20px, ảnh tràn khung, giữ nguyên BannerCenter.blogBanners & showAboutSheet.
  Widget _ourBlogSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        UbiSectionTitle(
          tr('Blog của chúng tôi'),
          size: 18,
          action: tr('Xem tất cả'),
          onAction: () => showAboutSheet(context),
        ),
        const SizedBox(height: 12),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: pagePadding),
          child: ValueListenableBuilder<List<String>>(
            valueListenable: BannerCenter.blogBanners,
            builder: (_, blogUrls, _) {
              return GestureDetector(
                onTap: () => showAboutSheet(context),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: SizedBox(
                    height: 180,
                    width: double.infinity,
                    child: blogUrls.isNotEmpty
                        ? UbiHeroImages(urls: blogUrls, background: AppColors.imageBg, fullBleed: true)
                        : Stack(
                            fit: StackFit.expand,
                            children: [
                              const DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [Color(0xFF164234), Color(0xFF0F2E24), Color(0xFF2D6A4F)],
                                  ),
                                ),
                              ),
                              Positioned(
                                left: 18,
                                right: 18,
                                bottom: 18,
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                            decoration: BoxDecoration(
                                              color: AppColors.accent.withValues(alpha: 0.25),
                                              borderRadius: BorderRadius.circular(20),
                                            ),
                                            child: Text(appName, style: kText(11.5, FontWeight.w600, color: AppColors.accentSoft)),
                                          ),
                                          const SizedBox(height: 8),
                                          Text(
                                            tr('Khám phá câu chuyện & cách thuê đồ an toàn'),
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: kHead(16, weight: FontWeight.w600, color: Colors.white, lh: 22),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Container(
                                      width: 38,
                                      height: 38,
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(alpha: 0.2),
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(Icons.arrow_forward_rounded, size: 19, color: Colors.white),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}
