import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/l10n.dart';
import '../services/auth_service.dart';
import '../services/catalog.dart';
import '../services/item_service.dart';
import '../theme.dart';
import '../widgets/kit.dart';
import '../widgets/ubi.dart';
import '../widgets/ui.dart';
import 'guest_screen.dart';
import 'item_detail_screen.dart';
import 'item_form_screen.dart';
import 'main_shell.dart';
import 'my_items_screen.dart';

/// Danh sách đồ cho thuê theo màn "New Arrivals" / "Product Page" của mẫu Carvo.
class ExploreScreen extends StatefulWidget {
  final ItemFilter? initial;
  final bool standalone;
  const ExploreScreen({super.key, this.initial, this.standalone = false});

  @override
  State<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends State<ExploreScreen> {
  final _catalog = Catalog();
  late ItemFilter _filter = widget.initial?.copy() ?? ItemFilter();
  late final _search = TextEditingController(text: _filter.query);
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await _catalog.load(userId: await AuthService().getUserId());
      if (!_catalog.categories.any((c) => c.id == _filter.parentId)) _filter.parentId = null;
      if (!_catalog.categories.any((c) => c.id == _filter.childId)) _filter.childId = null;
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _openItem(Item item) => Navigator.of(
    context,
  ).push(MaterialPageRoute(builder: (_) => ItemDetailScreen(itemId: item.id))).then((_) => _load());

  Future<void> _openFilter() async {
    final result = await showFilterSheet(context, _catalog, _filter);
    if (result != null && mounted) {
      setState(() {
        _filter = result;
      });
    }
  }

  Future<void> _openSort() async {
    final options = {
      for (final e in ItemFilter.sortTitles.entries)
        if (e.key != 'forYou' || _catalog.hasPersonalScore) e.key: e.value,
    };
    final picked = await showAppSheet<String>(
      context,
      title: tr('Sắp xếp'),
      builder: (ctx) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(pagePadding + 8, 0, pagePadding + 8, 20),
        children: [
          for (final e in options.entries)
            InkWell(
              onTap: () => Navigator.pop(ctx, e.key),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 13),
                child: Row(
                  children: [
                    Expanded(child: Text(e.value, style: kText(15, FontWeight.w400))),
                    TickBox(selected: _filter.sort == e.key),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
    if (picked != null && mounted) {
      setState(() {
        _filter.sort = picked;
      });
    }
  }

  Future<void> _pickProvince() async {
    final changed = await pickProvince(context, _catalog);
    if (changed && mounted) setState(() {});
  }

  void _setQuery(String value) {
    setState(() {
      _filter.query = value;
    });
  }

  @override
  Widget build(BuildContext context) {
    final items = _catalog.apply(_filter);
    final searching = _filter.query.trim().isNotEmpty;
    final activeChild = _filter.childId == null
        ? null
        : _catalog.categories.where((c) => c.id == _filter.childId).firstOrNull;
    final activeParent = _filter.parentId == null
        ? null
        : _catalog.parents.where((c) => c.id == _filter.parentId).firstOrNull;
    final canPop = Navigator.canPop(context);
    final searchHint = activeChild != null
        ? tr(activeChild.name)
        : activeParent != null
        ? tr(activeParent.name)
        : _filter.dealsOnly
        ? tr('Ưu đãi thuê dài ngày')
        : _filter.sort == 'newest'
        ? tr('Đồ mới đăng')
        : tr('Tìm đồ cần thuê');
    return Scaffold(
      appBar: ubiStatusBarSpace,
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.dark,
        child: RefreshIndicator(
          color: AppColors.primary,
          onRefresh: _load,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverPersistentHeader(
                pinned: true,
                delegate: _StickyBarDelegate(
                  child: Row(
                    children: [
                      if (canPop) ...[
                        KitBackButton(
                          tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                          onTap: () => Navigator.maybePop(context),
                        ),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        child: UbiSearchBar(
                          controller: _search,
                          hint: searchHint,
                          onChanged: _setQuery,
                          onSubmitted: (v) => SearchHistory.add(v),
                          onClear: searching
                              ? () {
                                  _search.clear();
                                  _setQuery('');
                                }
                              : null,
                        ),
                      ),
                      const SizedBox(width: 10),
                      _StickyFilterButton(badge: _filter.activeCount, onTap: _openFilter),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: EdgeInsets.only(top: 10, bottom: widget.standalone ? 24 : navPillSpace(context)),
                sliver: SliverList(
                  delegate: SliverChildListDelegate([
                    // Hàng gọn 1 dòng: Khu vực · Số món · Sắp xếp
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: pagePadding),
                      child: Row(
                        children: [
                          InkWell(
                            onTap: _catalog.provinces.isEmpty ? null : _pickProvince,
                            borderRadius: BorderRadius.circular(8),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.location_on_outlined, size: 17, color: AppColors.primary),
                                  const SizedBox(width: 3),
                                  ConstrainedBox(
                                    constraints: const BoxConstraints(maxWidth: 120),
                                    child: Text(
                                      _catalog.province ?? tr('Toàn quốc'),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: kText(13, FontWeight.w500),
                                    ),
                                  ),
                                  const Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: AppColors.ink),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '· ${tr('{0} món', [items.length])}',
                            style: kText(13, FontWeight.w400, color: AppColors.muted),
                          ),
                          const Spacer(),
                          InkWell(
                            onTap: _openSort,
                            borderRadius: BorderRadius.circular(8),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.swap_vert_rounded, size: 17, color: AppColors.ink),
                                  const SizedBox(width: 3),
                                  Text(
                                    ItemFilter.sortTitles[_filter.sort] ?? '',
                                    style: kText(13, FontWeight.w500, color: AppColors.ink),
                                  ),
                                  const Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: AppColors.muted),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (_loading && _catalog.items.isEmpty)
                      const Padding(padding: EdgeInsets.only(top: 40), child: LoadingView())
                    else if (_error != null)
                      ErrorView(message: _error!, onRetry: _load)
                    else if (items.isEmpty)
                      EmptyView(
                        icon: Icons.search_off_rounded,
                        title: tr('Không tìm thấy đồ phù hợp'),
                        subtitle: tr('Thử từ khóa khác hoặc chọn khu vực, danh mục khác.'),
                      )
                    else
                      UbiProductGrid(items: items, onTap: _openItem),
                  ]),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Màn "Tìm đồ phù hợp" + "Đồ của tôi" bám sát màn "Select Your Vehicle" & "My Garage" của mẫu Carvo:
/// 4 ô chọn động từ API (Danh mục, Khu vực, Giá thuê/ngày, Tình trạng), nút cam "Tìm đồ ngay",
/// bên dưới là khối "Đồ của tôi" (dữ liệu động của người dùng) + nút viền nét đứt cam "+ Đăng thêm đồ cho thuê".
class QuickFinderScreen extends StatefulWidget {
  const QuickFinderScreen({super.key});

  @override
  State<QuickFinderScreen> createState() => _QuickFinderScreenState();
}

class _QuickFinderScreenState extends State<QuickFinderScreen> {
  final _catalog = Catalog();
  bool _loading = true;
  bool _loggedIn = false;
  List<Item> _myItems = [];

  int? _parentId;
  int? _childId;
  String? _province;
  int _priceIdx = -1;
  String? _condition;

  static final _prices = <(String, num?, num?)>[
    (tr('Dưới 50.000 đ'), null, 50000),
    (tr('50.000 - 100.000 đ'), 50000, 100000),
    (tr('100.000 - 300.000 đ'), 100000, 300000),
    (tr('Trên 300.000 đ'), 300000, null),
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final userId = await AuthService().getUserId();
      _loggedIn = userId != null;
      await _catalog.load(userId: userId);
      _province = _catalog.province;
      if (_loggedIn) {
        try {
          _myItems = await ItemService().getMyItems();
        } catch (_) {}
      }
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _find() async {
    if (_province != _catalog.province) {
      await _catalog.setProvince(_province);
    }
    if (!mounted) return;
    final filter = ItemFilter(
      parentId: _parentId,
      childId: _childId,
      minPrice: _priceIdx >= 0 ? _prices[_priceIdx].$2 : null,
      maxPrice: _priceIdx >= 0 ? _prices[_priceIdx].$3 : null,
      conditions: _condition == null ? {} : {_condition!},
    );
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => ExploreScreen(initial: filter, standalone: true)));
  }

  void _openPostItem() {
    if (!_loggedIn) {
      requireLogin(context, tr('đăng đồ cho thuê'));
      return;
    }
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ItemFormScreen())).then((_) => _load());
  }

  void _openMyItems() {
    if (!_loggedIn) {
      requireLogin(context, tr('quản lý đồ của bạn'));
      return;
    }
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MyItemsScreen())).then((_) => _load());
  }

  @override
  Widget build(BuildContext context) {
    final conditions = conditionLabels.entries.where((e) => e.key != 'Damaged').toList();
    return Scaffold(
      appBar: ubiStatusBarSpace,
      body: _loading
          ? const LoadingView()
          : ListView(
              padding: EdgeInsets.fromLTRB(pagePadding, 8, pagePadding, 28 + MediaQuery.of(context).padding.bottom),
              children: [
                SizedBox(
                  height: 46,
                  child: Row(
                    children: [
                      KitBackButton(onTap: () => Navigator.maybePop(context)),
                      Expanded(
                        child: Text(
                          tr('Tìm đồ phù hợp'),
                          textAlign: TextAlign.center,
                          style: kHead(19, weight: FontWeight.w500),
                        ),
                      ),
                      const SizedBox(width: 40),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  tr('Chọn tiêu chí để tìm đúng món đồ bạn cần thuê'),
                  textAlign: TextAlign.center,
                  style: kText(13, FontWeight.w400, color: AppColors.muted),
                ),
                const SizedBox(height: 22),
                LabeledField(
                  label: tr('Danh mục'),
                  child: DropdownButtonFormField<int?>(
                    key: ValueKey('cat-${_catalog.parents.length}-$_parentId'),
                    initialValue: _parentId,
                    isExpanded: true,
                    decoration: InputDecoration(hintText: tr('Chọn danh mục')),
                    items: [
                      DropdownMenuItem<int?>(value: null, child: Text(tr('Tất cả danh mục'))),
                      for (final c in _catalog.parents)
                        DropdownMenuItem<int?>(value: c.id, child: Text(tr(c.name), overflow: TextOverflow.ellipsis)),
                    ],
                    onChanged: (v) => setState(() {
                      _parentId = v;
                      _childId = null;
                    }),
                  ),
                ),
                if (_parentId != null && _catalog.childrenOf(_parentId!).isNotEmpty) ...[
                  const SizedBox(height: 14),
                  LabeledField(
                    label: tr('Danh mục con'),
                    child: DropdownButtonFormField<int?>(
                      key: ValueKey('sub-$_parentId-$_childId'),
                      initialValue: _childId,
                      isExpanded: true,
                      decoration: InputDecoration(hintText: tr('Tất cả danh mục con')),
                      items: [
                        DropdownMenuItem<int?>(value: null, child: Text(tr('Tất cả danh mục con'))),
                        for (final c in _catalog.childrenOf(_parentId!))
                          DropdownMenuItem<int?>(value: c.id, child: Text(tr(c.name), overflow: TextOverflow.ellipsis)),
                      ],
                      onChanged: (v) => setState(() => _childId = v),
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                LabeledField(
                  label: tr('Khu vực nhận đồ'),
                  child: DropdownButtonFormField<String?>(
                    key: ValueKey('prov-${_catalog.provinces.length}-$_province'),
                    initialValue: _province,
                    isExpanded: true,
                    decoration: InputDecoration(hintText: tr('Chọn khu vực')),
                    items: [
                      DropdownMenuItem<String?>(value: null, child: Text(tr('Toàn quốc'))),
                      for (final p in _catalog.provinces)
                        DropdownMenuItem<String?>(value: p, child: Text(p, overflow: TextOverflow.ellipsis)),
                    ],
                    onChanged: (v) => setState(() => _province = v),
                  ),
                ),
                const SizedBox(height: 14),
                LabeledField(
                  label: tr('Giá thuê mỗi ngày'),
                  child: DropdownButtonFormField<int>(
                    key: ValueKey('price-$_priceIdx'),
                    initialValue: _priceIdx,
                    isExpanded: true,
                    items: [
                      DropdownMenuItem<int>(value: -1, child: Text(tr('Mọi mức giá'))),
                      for (var i = 0; i < _prices.length; i++)
                        DropdownMenuItem<int>(value: i, child: Text(_prices[i].$1)),
                    ],
                    onChanged: (v) => setState(() => _priceIdx = v ?? -1),
                  ),
                ),
                const SizedBox(height: 14),
                LabeledField(
                  label: tr('Tình trạng'),
                  child: DropdownButtonFormField<String?>(
                    key: ValueKey('cond-$_condition'),
                    initialValue: _condition,
                    isExpanded: true,
                    items: [
                      DropdownMenuItem<String?>(value: null, child: Text(tr('Tất cả tình trạng'))),
                      for (final e in conditions) DropdownMenuItem<String?>(value: e.key, child: Text(e.value)),
                    ],
                    onChanged: (v) => setState(() => _condition = v),
                  ),
                ),
                const SizedBox(height: 22),
                FilledButton.icon(
                  onPressed: _find,
                  icon: const Icon(Icons.search_rounded, size: 20),
                  label: Text(tr('Tìm đồ ngay')),
                ),
                const SizedBox(height: 28),
                // Khối "Đồ của tôi" chuẩn "My Garage" của mẫu
                Row(
                  children: [
                    Expanded(child: Text(tr('Đồ của tôi'), style: kHead(18, weight: FontWeight.w500))),
                    GestureDetector(
                      onTap: _openMyItems,
                      child: Text(tr('Quản lý'), style: kText(13.5, FontWeight.w500, color: AppColors.primary)),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (_myItems.isNotEmpty) ...[
                  RcCard(
                    padding: const EdgeInsets.all(10),
                    onTap: () => Navigator.of(
                      context,
                    ).push(MaterialPageRoute(builder: (_) => ItemDetailScreen(itemId: _myItems.first.id))),
                    child: Row(
                      children: [
                        ItemThumb(
                          categoryName: _myItems.first.categoryName,
                          imageUrl: _myItems.first.imageUrl,
                          size: 54,
                          radius: 10,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _myItems.first.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: kText(14.5, FontWeight.w500),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${formatVnd(_myItems.first.pricePerDay)}${tr('/ngày')} · ${itemStatusLabels[_myItems.first.status] ?? _myItems.first.status}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: kSub12,
                              ),
                            ],
                          ),
                        ),
                        const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                // Nút viền nét đứt xanh rừng bo mềm chuẩn Selmate
                DashedBox(
                  height: 50,
                  color: AppColors.primary,
                  radius: 26,
                  onTap: _openPostItem,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.add_rounded, size: 20, color: AppColors.primary),
                      const SizedBox(width: 6),
                      Text(tr('Đăng thêm đồ cho thuê'), style: kText(14, FontWeight.w500, color: AppColors.primary)),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}

/// Tab "Danh mục" khớp từng chi tiết Board 1 phải:
/// Tiêu đề "Danh mục" đậm lớn sạch sẽ · lưới 2 cột #F5F5F7 · nút cam "Xem tất cả đồ cho thuê" · mục "Phổ biến".
class CategoriesScreen extends StatefulWidget {
  const CategoriesScreen({super.key});

  @override
  State<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends State<CategoriesScreen> {
  final _catalog = Catalog();
  bool _loading = true;
  String? _error;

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
      await _catalog.load(userId: await AuthService().getUserId());
    } catch (e) {
      if (mounted) setState(() => _error = errorText(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _openExplore(ItemFilter filter) => Navigator.of(
    context,
  ).push(MaterialPageRoute(builder: (_) => ExploreScreen(initial: filter, standalone: true))).then((_) => _load());

  void _openItem(Item item) => Navigator.of(
    context,
  ).push(MaterialPageRoute(builder: (_) => ItemDetailScreen(itemId: item.id))).then((_) => _load());

  @override
  Widget build(BuildContext context) {
    final popular = _catalog.apply(ItemFilter(sort: 'popular')).take(8).toList();
    return Scaffold(
      appBar: ubiStatusBarSpace,
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.dark,
        child: RefreshIndicator(
          color: AppColors.primary,
          onRefresh: _load,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverPersistentHeader(
                pinned: true,
                delegate: _StickyBarDelegate(
                  child: Row(
                    children: [
                      Expanded(
                        child: UbiSearchBar(
                          readOnly: true,
                          onTap: () => Navigator.of(
                            context,
                          ).push(MaterialPageRoute(builder: (_) => const SearchScreen())).then((_) => _load()),
                        ),
                      ),
                      const SizedBox(width: 10),
                      _StickyFilterButton(
                        tooltip: tr('Tìm đồ phù hợp'),
                        onTap: () => Navigator.of(
                          context,
                        ).push(MaterialPageRoute(builder: (_) => const QuickFinderScreen())).then((_) => _load()),
                      ),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: EdgeInsets.only(top: 14, bottom: navPillSpace(context)),
                sliver: SliverList(
                  delegate: SliverChildListDelegate([
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: pagePadding),
                      child: Text(tr('Khám phá danh mục'), style: kHead(20, weight: FontWeight.w500)),
                    ),
                    const SizedBox(height: 12),
                    if (_loading && _catalog.items.isEmpty)
                      const Padding(padding: EdgeInsets.only(top: 40), child: LoadingView())
                    else if (_error != null)
                      ErrorView(message: _error!, onRetry: _load)
                    else ...[
                      CategoryGrid(
                        catalog: _catalog,
                        onTap: (c) => openCategoryScreen(context, _catalog, c).then((_) => _load()),
                      ),
                      const SizedBox(height: 16),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: pagePadding),
                        child: FilledButton(
                          onPressed: () => _openExplore(ItemFilter()),
                          child: Text(tr('Xem tất cả sản phẩm')),
                        ),
                      ),
                      if (popular.isNotEmpty) ...[
                        const SizedBox(height: 24),
                        UbiSectionTitle(
                          tr('Phổ biến'),
                          size: 20,
                          action: tr('Xem tất cả'),
                          onAction: () => _openExplore(ItemFilter(sort: 'popular')),
                        ),
                        const SizedBox(height: 14),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: pagePadding),
                          child: Column(
                            children: [
                              for (var i = 0; i < popular.length; i++) ...[
                                if (i > 0) const SizedBox(height: 20),
                                UbiFeaturedProductCard(
                                  item: popular[i],
                                  height: 196,
                                  onTap: () => _openItem(popular[i]),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ],
                  ]),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Điều hướng dùng chung khi bấm một ô danh mục cha (từ Trang chủ hoặc tab Products):
/// - Có danh mục con → mở [SubcategoriesScreen]
/// - Không có danh mục con → mở thẳng [ExploreScreen] lọc theo danh mục cha đó.
Future<void> openCategoryScreen(BuildContext context, Catalog catalog, Category parent) {
  final hasChildren = catalog.childrenOf(parent.id).isNotEmpty;
  final screen = hasChildren
      ? SubcategoriesScreen(parent: parent)
      : ExploreScreen(initial: ItemFilter(parentId: parent.id), standalone: true);
  return Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
}

/// Trang Danh mục con (2 cột dùng đúng [UbiCategoryTile]):
/// Sticky Search + Filter trong phạm vi danh mục cha, lưới danh mục con 2 cột, nút xem tất cả trong danh mục cha.
class SubcategoriesScreen extends StatefulWidget {
  final Category parent;
  const SubcategoriesScreen({super.key, required this.parent});

  @override
  State<SubcategoriesScreen> createState() => _SubcategoriesScreenState();
}

class _SubcategoriesScreenState extends State<SubcategoriesScreen> {
  final _catalog = Catalog();
  final _search = TextEditingController();
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await _catalog.load(userId: await AuthService().getUserId());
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

  void _openExplore(ItemFilter filter) => Navigator.of(
    context,
  ).push(MaterialPageRoute(builder: (_) => ExploreScreen(initial: filter, standalone: true))).then((_) => _load());

  Future<void> _submitSearch(String raw) async {
    final q = raw.trim();
    if (q.isNotEmpty) await SearchHistory.add(q);
    if (!mounted) return;
    _openExplore(ItemFilter(parentId: widget.parent.id, query: q));
  }

  Future<void> _openFilter() async {
    final result = await showFilterSheet(context, _catalog, ItemFilter(parentId: widget.parent.id));
    if (result != null && mounted) {
      _openExplore(result);
    }
  }

  @override
  Widget build(BuildContext context) {
    final children = _catalog.childrenOf(widget.parent.id);
    final counts = <int, int>{};
    final images = <int, String>{
      for (final c in children)
        if (c.imageUrl != null) c.id: c.imageUrl!,
    };
    for (final item in _catalog.items) {
      counts[item.categoryId] = (counts[item.categoryId] ?? 0) + 1;
      if (item.imageUrl != null) images.putIfAbsent(item.categoryId, () => item.imageUrl!);
    }
    final sorted = [...children]..sort((a, b) => (counts[b.id] ?? 0).compareTo(counts[a.id] ?? 0));
    final parentName = tr(widget.parent.name);

    return Scaffold(
      appBar: ubiStatusBarSpace,
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.dark,
        child: RefreshIndicator(
          color: AppColors.primary,
          onRefresh: _load,
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            slivers: [
              SliverPersistentHeader(
                pinned: true,
                delegate: _StickyBarDelegate(
                  child: Row(
                    children: [
                      KitBackButton(
                        tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                        onTap: () => Navigator.maybePop(context),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: UbiSearchBar(
                          controller: _search,
                          hint: tr('Tìm trong {0}', [parentName]),
                          onChanged: (_) => setState(() {}),
                          onSubmitted: _submitSearch,
                          onClear: _search.text.trim().isNotEmpty
                              ? () {
                                  _search.clear();
                                  setState(() {});
                                }
                              : null,
                        ),
                      ),
                      const SizedBox(width: 10),
                      _StickyFilterButton(onTap: _openFilter),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: EdgeInsets.only(top: 14, bottom: MediaQuery.of(context).padding.bottom + 24),
                sliver: SliverList(
                  delegate: SliverChildListDelegate([
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: pagePadding),
                      child: Text(parentName, style: kHead(20, weight: FontWeight.w500)),
                    ),
                    const SizedBox(height: 12),
                    if (_loading && _catalog.items.isEmpty)
                      const Padding(padding: EdgeInsets.only(top: 40), child: LoadingView())
                    else if (_error != null)
                      ErrorView(message: _error!, onRetry: _load)
                    else ...[
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: pagePadding),
                        child: Column(
                          children: [
                            for (var i = 0; i < sorted.length; i += 2) ...[
                              if (i > 0) const SizedBox(height: 12),
                              IntrinsicHeight(
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    for (var j = i; j < i + 2; j++) ...[
                                      if (j > i) const SizedBox(width: 12),
                                      Expanded(
                                        child: j < sorted.length
                                            ? UbiCategoryTile(
                                                name: tr(sorted[j].name),
                                                count: counts[sorted[j].id] ?? 0,
                                                imageUrl: images[sorted[j].id],
                                                onTap: () => _openExplore(
                                                  ItemFilter(parentId: widget.parent.id, childId: sorted[j].id),
                                                ),
                                              )
                                            : const SizedBox(),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: pagePadding),
                        child: FilledButton(
                          onPressed: () => _openExplore(ItemFilter(parentId: widget.parent.id)),
                          child: Text(tr('Xem tất cả trong {0}', [parentName])),
                        ),
                      ),
                    ],
                  ]),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Thanh cố định (~64px, nền #F7F8F7 đồng bộ trang) dùng cho Sticky Search + Filter khi cuộn danh sách.
class _StickyBarDelegate extends SliverPersistentHeaderDelegate {
  final Widget child;
  const _StickyBarDelegate({required this.child});

  @override
  double get minExtent => 64;

  @override
  double get maxExtent => 64;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    return Container(
      height: 64,
      decoration: BoxDecoration(
        color: AppColors.background,
        border: Border(
          bottom: BorderSide(color: shrinkOffset > 2 ? AppColors.border : Colors.transparent),
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: pagePadding, vertical: 8),
      alignment: Alignment.center,
      child: child,
    );
  }

  @override
  bool shouldRebuild(covariant _StickyBarDelegate oldDelegate) => true;
}

class _StickyFilterButton extends StatelessWidget {
  final int badge;
  final VoidCallback onTap;
  final String? tooltip;
  const _StickyFilterButton({this.badge = 0, required this.onTap, this.tooltip});

  @override
  Widget build(BuildContext context) {
    final active = badge > 0;
    final btn = Material(
      color: active ? AppColors.primary : AppColors.card,
      shape: CircleBorder(
        side: BorderSide(color: active ? AppColors.primary : AppColors.border),
      ),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 48,
          height: 48,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              Icon(Icons.tune_rounded, size: 20, color: active ? Colors.white : AppColors.ink),
              if (active)
                Positioned(
                  top: -2,
                  right: -2,
                  child: Container(
                    constraints: const BoxConstraints(minWidth: 18),
                    height: 18,
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(
                      color: AppColors.accent,
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(color: Colors.white, width: 1.5),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '$badge',
                      style: const TextStyle(color: AppColors.ink, fontSize: 10, fontWeight: FontWeight.w700, height: 1),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    return tooltip == null ? btn : Tooltip(message: tooltip!, child: btn);
  }
}

/// Lưới ô danh mục cha 2 cột.
class CategoryGrid extends StatelessWidget {
  final Catalog catalog;
  final int? limit;
  final bool stacked;
  final EdgeInsets padding;
  final ValueChanged<Category> onTap;
  const CategoryGrid({
    super.key,
    required this.catalog,
    required this.onTap,
    this.limit,
    this.stacked = false,
    this.padding = const EdgeInsets.symmetric(horizontal: pagePadding),
  });

  @override
  Widget build(BuildContext context) {
    final counts = <int, int>{};
    final images = <int, String>{
      for (final c in catalog.categories)
        if (c.imageUrl != null) c.id: c.imageUrl!,
    };
    final parentOf = {for (final c in catalog.categories) c.id: c.parentId};
    for (final i in catalog.items) {
      final top = parentOf[i.categoryId] ?? i.categoryId;
      counts[top] = (counts[top] ?? 0) + 1;
      if (i.imageUrl != null) images.putIfAbsent(top, () => i.imageUrl!);
    }
    final parents = [...catalog.parents]..sort((a, b) => (counts[b.id] ?? 0).compareTo(counts[a.id] ?? 0));
    final shown = limit == null ? parents : parents.take(limit!).toList();
    return Padding(
      padding: padding,
      child: Column(
        children: [
          for (var i = 0; i < shown.length; i += 2) ...[
            if (i > 0) const SizedBox(height: 12),
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var j = i; j < i + 2; j++) ...[
                    if (j > i) const SizedBox(width: 12),
                    Expanded(
                      child: j < shown.length
                          ? UbiCategoryTile(
                              name: tr(shown[j].name),
                              count: counts[shown[j].id] ?? 0,
                              imageUrl: images[shown[j].id],
                              stacked: stacked,
                              onTap: () => onTap(shown[j]),
                            )
                          : const SizedBox(),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _catalog = Catalog();
  final _controller = TextEditingController();
  List<String> _history = [];
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _init() async {
    _history = await SearchHistory.load();
    if (mounted) setState(() {});
    try {
      await _catalog.load(userId: await AuthService().getUserId());
    } catch (_) {}
    if (mounted) {
      setState(() {
        _loaded = true;
      });
    }
  }

  Future<void> _submit(String keyword, {int? parentId}) async {
    final k = keyword.trim();
    if (k.isEmpty && parentId == null) return;
    if (k.isNotEmpty) await SearchHistory.add(k);
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ExploreScreen(
          initial: ItemFilter(query: k, parentId: parentId),
          standalone: true,
        ),
      ),
    );
    _history = await SearchHistory.load();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final sort = _catalog.hasPersonalScore ? 'forYou' : 'popular';
    final suggestions = _catalog.apply(ItemFilter(sort: sort)).take(10).toList();
    return Scaffold(
      appBar: ubiStatusBarSpace,
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.dark,
        child: ListView(
          padding: const EdgeInsets.only(top: 8, bottom: 24),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(pagePadding, 0, 4, 0),
              child: Row(
                children: [
                  Expanded(
                    child: UbiSearchBar(
                      controller: _controller,
                      autofocus: true,
                      onSubmitted: _submit,
                      onClear: () => _controller.clear(),
                    ),
                  ),
                  TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Hủy'))),
                ],
              ),
            ),
            if (_catalog.parents.isNotEmpty) ...[
              const SizedBox(height: 10),
              SizedBox(
                height: 36,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: pagePadding),
                  children: [
                    for (final c in _catalog.parents) ...[
                      UbiChip(
                        label: tr(c.name),
                        onTap: () => _submit('', parentId: c.id),
                      ),
                      const SizedBox(width: 8),
                    ],
                  ],
                ),
              ),
            ],
            if (_history.isNotEmpty) ...[
              const SizedBox(height: 18),
              UbiSectionTitle(
                tr('Lịch sử tìm kiếm'),
                action: tr('Xóa'),
                onAction: () async {
                  await SearchHistory.clear();
                  setState(() {
                    _history = [];
                  });
                },
              ),
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: pagePadding),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final h in _history)
                      UbiChip(
                        label: h,
                        onTap: () {
                          _controller.text = h;
                          _submit(h);
                        },
                        onRemove: () async {
                          await SearchHistory.remove(h);
                          setState(() {
                            _history.remove(h);
                          });
                        },
                      ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 22),
            UbiSectionTitle(tr('Gợi ý cho bạn')),
            const SizedBox(height: 12),
            if (!_loaded)
              const Padding(padding: EdgeInsets.only(top: 30), child: LoadingView())
            else
              UbiProductGrid(
                items: suggestions,
                onTap: (item) =>
                    Navigator.of(context).push(MaterialPageRoute(builder: (_) => ItemDetailScreen(itemId: item.id))),
              ),
          ],
        ),
      ),
    );
  }
}

Future<bool> pickProvince(BuildContext context, Catalog catalog) async {
  final counts = catalog.provinceCounts;
  Widget row(BuildContext ctx, String label, int count, bool selected, String value) => InkWell(
    onTap: () => Navigator.pop(ctx, value),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: pagePadding + 8, vertical: 13),
      child: Row(
        children: [
          Expanded(child: Text(label, style: kText(15, FontWeight.w400))),
          Text('$count', style: kText(13, FontWeight.w400, color: AppColors.muted)),
          const SizedBox(width: 14),
          TickBox(selected: selected),
        ],
      ),
    ),
  );
  final picked = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      builder: (ctx, controller) => ListView(
        controller: controller,
        children: [
          Center(child: Text(tr('Khu vực nhận đồ'), style: Theme.of(ctx).textTheme.titleLarge)),
          const SizedBox(height: 12),
          row(ctx, tr('Toàn quốc'), catalog.items.length, catalog.province == null, ''),
          for (final p in catalog.provinces) row(ctx, p, counts[p] ?? 0, catalog.province == p, p),
        ],
      ),
    ),
  );
  if (picked == null) return false;
  await catalog.setProvince(picked.isEmpty ? null : picked);
  return true;
}

Future<ItemFilter?> showFilterSheet(BuildContext context, Catalog catalog, ItemFilter current) {
  final draft = current.copy();
  final prices = <(String, num?, num?)>[
    (tr('Dưới 50.000 đ'), null, 50000),
    (tr('50 - 100 nghìn'), 50000, 100000),
    (tr('100 - 300 nghìn'), 100000, 300000),
    (tr('Trên 300.000 đ'), 300000, null),
  ];
  return showModalBottomSheet<ItemFilter>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheet) {
        final children = draft.parentId == null ? <Category>[] : catalog.childrenOf(draft.parentId!);
        final count = catalog.apply(draft).length;
        // Gom danh sách Hãng từ kết quả hiện tại (không lọc theo hãng đang chọn để đổi hãng thoải mái)
        final brandPool = catalog.apply(draft.copy()..brands.clear());
        final brandMap = <String, String>{};
        for (final item in brandPool) {
          final b = (item.brand ?? '').trim();
          if (b.isNotEmpty) brandMap.putIfAbsent(b.toLowerCase(), () => b);
        }
        for (final b in draft.brands) {
          brandMap.putIfAbsent(b.toLowerCase(), () => b);
        }
        final availableBrands = brandMap.values.toList()
          ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
        Widget label(String text) => Padding(
          padding: const EdgeInsets.only(top: 18, bottom: 8),
          child: Text(text, style: kText(14, FontWeight.w500)),
        );
        Widget switchRow(String text, bool value, ValueChanged<bool> onChanged) => Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Row(
            children: [
              Expanded(child: Text(text, style: kText(14, FontWeight.w400))),
              Switch(value: value, onChanged: (v) => setSheet(() => onChanged(v))),
            ],
          ),
        );
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.75,
          maxChildSize: 0.92,
          builder: (ctx, controller) => Column(
            children: [
              Expanded(
                child: ListView(
                  controller: controller,
                  padding: const EdgeInsets.fromLTRB(pagePadding + 8, 0, pagePadding + 8, 12),
                  children: [
                    Center(child: Text(tr('Bộ lọc'), style: Theme.of(ctx).textTheme.titleLarge)),
                    label(tr('Danh mục')),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        UbiChip(
                          label: tr('Tất cả'),
                          selected: draft.parentId == null,
                          onTap: () => setSheet(() {
                            draft.parentId = null;
                            draft.childId = null;
                          }),
                        ),
                        for (final c in catalog.parents)
                          UbiChip(
                            label: tr(c.name),
                            selected: draft.parentId == c.id,
                            onTap: () => setSheet(() {
                              draft.parentId = c.id;
                              draft.childId = null;
                            }),
                          ),
                      ],
                    ),
                    if (children.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final c in children)
                            UbiChip(
                              label: tr(c.name),
                              selected: draft.childId == c.id,
                              onTap: () => setSheet(() {
                                draft.childId = draft.childId == c.id ? null : c.id;
                              }),
                            ),
                        ],
                      ),
                    ],
                    if (availableBrands.isNotEmpty) ...[
                      label(tr('Hãng')),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final brand in availableBrands)
                            UbiChip(
                              label: brand,
                              selected: draft.brands.any((b) => b.toLowerCase() == brand.toLowerCase()),
                              onTap: () => setSheet(() {
                                final existing = draft.brands
                                    .where((b) => b.toLowerCase() == brand.toLowerCase())
                                    .firstOrNull;
                                if (existing != null) {
                                  draft.brands.remove(existing);
                                } else {
                                  draft.brands.add(brand);
                                }
                              }),
                            ),
                        ],
                      ),
                    ],
                    label(tr('Giá thuê mỗi ngày')),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final p in prices)
                          UbiChip(
                            label: p.$1,
                            selected: draft.minPrice == p.$2 && draft.maxPrice == p.$3,
                            onTap: () => setSheet(() {
                              final same = draft.minPrice == p.$2 && draft.maxPrice == p.$3;
                              draft.minPrice = same ? null : p.$2;
                              draft.maxPrice = same ? null : p.$3;
                            }),
                          ),
                      ],
                    ),
                    label(tr('Tình trạng')),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final e in conditionLabels.entries.where((e) => e.key != 'Damaged'))
                          UbiChip(
                            label: e.value,
                            selected: draft.conditions.contains(e.key),
                            onTap: () => setSheet(() {
                              if (!draft.conditions.remove(e.key)) draft.conditions.add(e.key);
                            }),
                          ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    switchRow(tr('Chỉ đồ có ưu đãi thuê dài ngày'), draft.dealsOnly, (v) => draft.dealsOnly = v),
                    switchRow(tr('Ẩn đồ đang có người thuê'), draft.availableOnly, (v) => draft.availableOnly = v),
                  ],
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  pagePadding + 8,
                  8,
                  pagePadding + 8,
                  MediaQuery.of(ctx).padding.bottom + 12,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => setSheet(() {
                          draft
                            ..parentId = null
                            ..childId = null
                            ..minPrice = null
                            ..maxPrice = null
                            ..conditions.clear()
                            ..brands.clear()
                            ..dealsOnly = false
                            ..availableOnly = false;
                        }),
                        child: Text(tr('Đặt lại')),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: FilledButton(
                        onPressed: () => Navigator.pop(ctx, draft),
                        child: Text(tr('Xem {0} món', [count])),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
}

void openCatalogTab() => openShellTab?.call(MainShell.catalogTab);
