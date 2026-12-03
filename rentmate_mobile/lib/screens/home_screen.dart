import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../services/auth_service.dart';
import '../services/banner_service.dart';
import '../services/catalog.dart';
import '../services/item_service.dart';
import '../theme.dart';
import '../widgets/kit.dart';
import '../widgets/ubi.dart';
import '../widgets/ui.dart';
import 'explore_screen.dart';
import 'guest_screen.dart';
import 'item_detail_screen.dart';
import 'main_shell.dart';
import 'notifications_screen.dart';

/// Trang chủ đúng 3 lớp chuẩn ảnh mẫu Behance:
/// 1. Lớp dưới cùng (đứng cứng full cả màn hình): ảnh nền động từ AdminSite → Banner trang chủ (`BannerCenter`)
///    + tiêu đề "Tìm đồ bạn cần thuê". Không di chuyển khi người dùng cuộn danh sách.
/// 2. Lớp giữa (cuộn mượt lên xuống): hộp trắng bo góc chừa khoảng hở 2 bên (`12px`) nên luôn lộ ảnh nền phía sau,
///    lúc mới mở hiện nửa trên là background và nửa dưới là hộp Danh mục + sản phẩm.
/// 3. Lớp trên cùng: thanh vị trí + nút chuông tròn ở đỉnh và thanh menu điều hướng dưới của `MainShell`.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _catalog = Catalog();
  String? _userId;
  bool _loading = true;
  String? _error;
  int _newIndex = 0;

  static const _homeLimit = 12;
  static const _categoryLimit = 4;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      _userId = await AuthService().getUserId();
      await Future.wait([_catalog.load(userId: _userId), BannerCenter.load()]);
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _openItem(Item item) => Navigator.of(
    context,
  ).push(MaterialPageRoute(builder: (_) => ItemDetailScreen(itemId: item.id))).then((_) => _load());

  void _openExplore(ItemFilter filter) => Navigator.of(
    context,
  ).push(MaterialPageRoute(builder: (_) => ExploreScreen(initial: filter, standalone: true))).then((_) => _load());

  Future<void> _pickProvince() async {
    final changed = await pickProvince(context, _catalog);
    if (changed && mounted) setState(() {});
  }

  void _openNotifications() {
    if (_userId == null) {
      requireLogin(context, tr('xem thông báo'));
      return;
    }
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const NotificationsScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final screenH = media.size.height;
    final topPad = media.padding.top;
    final headerBottom = topPad + 58;

    final sort = _catalog.hasPersonalScore ? 'forYou' : 'popular';
    final items = _catalog.apply(ItemFilter(sort: sort));
    final newest = _catalog.apply(ItemFilter(sort: 'newest'));
    final heroFallbackUrl = items.where((i) => i.imageUrl != null).firstOrNull?.imageUrl;

    // Lúc mới mở: ~44% trên lộ nền đứng cứng + tiêu đề, ~56% dưới là hộp trắng Danh mục & sản phẩm
    final heroGap = (screenH * 0.44 - headerBottom).clamp(155.0, 285.0);

    return Scaffold(
      backgroundColor: AppColors.heroTop,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // LỚP 1: Background động full cả màn hình + tiêu đề đứng cứng (không cuộn theo danh sách)
          Positioned.fill(
            child: ValueListenableBuilder<List<String>>(
              valueListenable: BannerCenter.banners,
              builder: (_, banners, _) => _fixedBackground(banners, heroFallbackUrl, topPad, screenH),
            ),
          ),
          // LỚP 2: Hộp trắng Danh mục & sản phẩm chừa khoảng hở 2 bên (12px), trượt mượt lên xuống trên nền cứng
          Positioned(
            top: headerBottom,
            left: 0,
            right: 0,
            bottom: 0,
            child: RefreshIndicator(
              color: AppColors.primary,
              onRefresh: _load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.only(top: heroGap, bottom: navPillSpace(context) + 12),
                children: [
                  Container(
                    margin: const EdgeInsets.symmetric(horizontal: 12),
                    constraints: BoxConstraints(minHeight: screenH * 0.56),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: const [BoxShadow(color: Color(0x0D000000), blurRadius: 18, offset: Offset(0, 2))],
                    ),
                    padding: const EdgeInsets.fromLTRB(0, 16, 0, 20),
                    child: _sheetBody(items, newest, sort),
                  ),
                ],
              ),
            ),
          ),
          // LỚP 3 (đỉnh trang): Thanh vị trí + nút chuông tròn luôn nổi và bấm được
          Positioned(
            top: topPad + 8,
            left: pagePadding,
            right: pagePadding,
            child: UbiLocationHeader(
              place: _catalog.province ?? tr('Toàn quốc'),
              onPlaceTap: _catalog.provinces.isEmpty ? null : _pickProvince,
              actions: [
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
        ],
      ),
    );
  }

  /// Nền đứng cứng full cả màn hình:
  /// - Quản trị có tải ảnh trong "Banner trang chủ" → hiện full cả màn hình (`BoxFit.cover`), luôn lộ ở nửa trên và 2 mép bên.
  /// - Chưa có ảnh quản trị → nền chuyển sáng #EBEAE6 kèm ảnh tách nền món đồ nổi bật ở phần trên phải.
  Widget _fixedBackground(List<String> banners, String? fallbackItemUrl, double topPad, double screenH) {
    final hasAdminBg = banners.isNotEmpty;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (hasAdminBg)
          UbiHeroImages(urls: banners, background: AppColors.heroTop, fullBleed: true)
        else
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [AppColors.heroTop, AppColors.heroBottom, Color(0xFFECEBE7)],
              ),
            ),
          ),
        if (hasAdminBg)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: topPad + 160,
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.white.withValues(alpha: 0.52),
                    Colors.white.withValues(alpha: 0.14),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
        if (!hasAdminBg && fallbackItemUrl != null)
          Positioned(
            right: -10,
            top: topPad + 118,
            height: (screenH * 0.27).clamp(165.0, 240.0),
            width: MediaQuery.sizeOf(context).width * 0.66,
            child: CutoutImage(
              fallbackItemUrl,
              background: AppColors.heroTop,
              alignment: Alignment.centerRight,
            ),
          ),
        // Tiêu đề lớn nâng tầm chuẩn Title Case nằm trên lớp nền đứng cứng
        Positioned(
          left: pagePadding,
          top: topPad + 66,
          right: pagePadding,
          child: Text(
            tr('Thuê Thông Minh,\nSống Thảnh Thơi'),
            style: kHead(28, weight: FontWeight.w500, lh: 35),
          ),
        ),
      ],
    );
  }

  Widget _sheetBody(List<Item> items, List<Item> newest, String sort) {
    if (_loading && _catalog.items.isEmpty) {
      return const Padding(padding: EdgeInsets.symmetric(vertical: 64), child: LoadingView());
    }
    if (_error != null) {
      return ErrorView(message: _error!, onRetry: _load);
    }
    const innerPad = EdgeInsets.symmetric(horizontal: 12);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        UbiSectionTitle(
          tr('Danh mục sản phẩm'),
          size: 19,
          padding: innerPad,
          action: tr('Xem tất cả'),
          onAction: () => openShellTab?.call(MainShell.catalogTab),
        ),
        const SizedBox(height: 14),
        CategoryGrid(
          catalog: _catalog,
          limit: _categoryLimit,
          stacked: true,
          padding: innerPad,
          onTap: (c) => openCategoryScreen(context, _catalog, c).then((_) => _load()),
        ),
        if (newest.isNotEmpty) ...[
          const SizedBox(height: 24),
          _newArrivalsSection(newest, innerPad),
        ],
        const SizedBox(height: 24),
        _ourBlogSection(innerPad),
        const SizedBox(height: 24),
        UbiSectionTitle(
          _catalog.hasPersonalScore ? tr('Gợi ý dành cho bạn') : tr('Phổ biến'),
          size: 19,
          padding: innerPad,
          action: tr('Xem tất cả'),
          onAction: () => _openExplore(ItemFilter(sort: sort)),
        ),
        const SizedBox(height: 14),
        if (items.isEmpty)
          EmptyView(
            icon: Icons.search_off_rounded,
            title: tr('Chưa có đồ ở khu vực này'),
            subtitle: tr('Thử chọn khu vực khác hoặc xem toàn quốc.'),
          )
        else
          UbiProductGrid(items: items.take(_homeLimit).toList(), padding: innerPad, onTap: _openItem),
      ],
    );
  }

  /// Mục "Our Blog" chuẩn ảnh mẫu Behance: banner động do quản trị viên thay ảnh trong AdminSite → Banner trang chủ.
  Widget _ourBlogSection(EdgeInsets innerPad) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        UbiSectionTitle(
          tr('Blog của chúng tôi'),
          size: 19,
          padding: innerPad,
          action: tr('Xem tất cả'),
          onAction: () => showAboutSheet(context),
        ),
        const SizedBox(height: 12),
        Padding(
          padding: innerPad,
          child: ValueListenableBuilder<List<String>>(
            valueListenable: BannerCenter.blogBanners,
            builder: (_, blogUrls, _) {
              return GestureDetector(
                onTap: () => showAboutSheet(context),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: SizedBox(
                    height: 176,
                    width: double.infinity,
                    child: blogUrls.isNotEmpty
                        ? UbiHeroImages(urls: blogUrls, background: AppColors.card, fullBleed: true)
                        : Stack(
                            fit: StackFit.expand,
                            children: [
                              const DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [Color(0xFF1F2329), Color(0xFF121316), Color(0xFF2B1C14)],
                                  ),
                                ),
                              ),
                              Positioned(
                                left: 16,
                                right: 16,
                                bottom: 14,
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                            decoration: BoxDecoration(
                                              color: AppColors.primary,
                                              borderRadius: BorderRadius.circular(6),
                                            ),
                                            child: Text(appName, style: kText(11.5, FontWeight.w600, color: Colors.white)),
                                          ),
                                          const SizedBox(height: 6),
                                          Text(
                                            tr('Khám phá câu chuyện & cách thuê đồ an toàn'),
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                            style: kHead(15.5, weight: FontWeight.w600, color: Colors.white, lh: 21),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Container(
                                      width: 34,
                                      height: 34,
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(alpha: 0.2),
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(Icons.arrow_forward_rounded, size: 18, color: Colors.white),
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

  Widget _newArrivalsSection(List<Item> newest, EdgeInsets innerPad) {
    final safeIdx = _newIndex.clamp(0, newest.length - 1);
    final item = newest[safeIdx];
    final canPrev = safeIdx > 0;
    final canNext = safeIdx < newest.length - 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        UbiSectionTitle(
          tr('Đồ mới đăng'),
          size: 19,
          padding: innerPad,
          action: tr('Xem tất cả'),
          onAction: () => _openExplore(ItemFilter(sort: 'newest')),
        ),
        const SizedBox(height: 14),
        Padding(
          padding: innerPad,
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            child: UbiFeaturedProductCard(
              key: ValueKey(item.id),
              item: item,
              height: 192,
              onTap: () => _openItem(item),
            ),
          ),
        ),
        if (newest.length > 1) ...[
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _pagerButton(
                icon: Icons.chevron_left_rounded,
                active: false,
                enabled: canPrev,
                onTap: () => setState(() => _newIndex = safeIdx - 1),
              ),
              const SizedBox(width: 10),
              _pagerButton(
                icon: Icons.chevron_right_rounded,
                active: true,
                enabled: canNext,
                onTap: () => setState(() => _newIndex = safeIdx + 1),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _pagerButton({
    required IconData icon,
    required bool active,
    required bool enabled,
    required VoidCallback onTap,
  }) {
    final bg = active ? (enabled ? AppColors.primary : const Color(0xFFFFC3A1)) : AppColors.card;
    final fg = active ? Colors.white : (enabled ? AppColors.ink : AppColors.hint);
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: enabled ? onTap : null,
        child: SizedBox(width: 36, height: 36, child: Icon(icon, size: 22, color: fg)),
      ),
    );
  }
}
