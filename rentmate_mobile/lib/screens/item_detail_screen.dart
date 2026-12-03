import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import '../services/item_service.dart';
import '../services/notification_service.dart';
import '../services/view_history.dart';
import '../theme.dart';
import '../widgets/kit.dart';
import '../widgets/ubi.dart';
import '../widgets/ui.dart';
import '../services/account_service.dart';
import 'select_date_screen.dart';
import 'guest_screen.dart';
import 'main_shell.dart';
import 'rental_screen.dart';
import 'user_profile_screen.dart';
import '../l10n/l10n.dart';

/// Màn chi tiết đồ bám sát màn "Oil Details" của mẫu Carvo:
/// nút "<" tròn xám · tiêu đề "Chi tiết đồ" · đường dẫn "Danh mục > Tên danh mục" + tên đồ màu cam ·
/// khung ảnh lớn #F6F6F6 · tên in hoa + giá xám · dãy 5 ô viền chọn ngày (đang chọn viền cam) ·
/// tiền cọc · ngày thuê · mô tả · thông tin · chủ đồ · đồ tương tự · nút cam "Đặt thuê ngay".
class ItemDetailScreen extends StatefulWidget {
  final int itemId;
  const ItemDetailScreen({super.key, required this.itemId});

  @override
  State<ItemDetailScreen> createState() => _ItemDetailScreenState();
}

class _ItemDetailScreenState extends State<ItemDetailScreen> {
  late Future<(Item, String?)> _future = _load();
  bool _guest = false;
  DateTimeRange? _range;
  int _previewDays = 7;
  bool _moreDescription = false;
  DateTime? _ownerJoined;
  List<Item> _similar = [];

  Future<(Item, String?)> _load() async {
    final item = await ItemService().getItem(widget.itemId);
    final userId = await AuthService().getUserId();
    if (userId != null && item.ownerId != userId) {
      await ViewHistory.record(userId, item.id, item.categoryId);
    }
    AccountService()
        .getPublicProfile(item.ownerId)
        .then((p) {
          if (mounted) {
            setState(() {
              _ownerJoined = p.createdAt;
            });
          }
        })
        .catchError((_) {});
    ItemService()
        .getItems()
        .then((all) {
          final list = all.where((i) => i.categoryId == item.categoryId && i.id != item.id).toList()
            ..sort((a, b) => b.rentCount.compareTo(a.rentCount));
          if (mounted) {
            setState(() {
              _similar = list;
            });
          }
        })
        .catchError((_) {});
    return (item, userId);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: ubiStatusBarSpace,
      body: FutureBuilder<(Item, String?)>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const LoadingView();
          if (snap.hasError) {
            return SafeArea(
              child: ErrorView(
                message: errorText(snap.error!),
                onRetry: () => setState(() {
                  _future = _load();
                }),
              ),
            );
          }
          final (item, userId) = snap.data!;
          _guest = userId == null;
          return _content(item, item.ownerId == userId);
        },
      ),
    );
  }

  void _soon(String what) => showSnack(context, tr('{0} sẽ có trong bản cập nhật tới.', [what]));

  Future<void> _pickDates(Item item) async {
    final picked = await SelectDateScreen.open(context, initial: _range, rentFor: item.rentFor);
    if (picked != null) {
      setState(() {
        _range = picked;
      });
    }
  }

  Future<void> _book(Item item) async {
    if (_guest) {
      requireLogin(context, tr('thuê đồ'));
      return;
    }
    final range = _range ?? await SelectDateScreen.open(context, rentFor: item.rentFor);
    if (range == null || !mounted) return;
    setState(() {
      _range = range;
    });
    final ok = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => RentalScreen(item: item, initialRange: range),
      ),
    );
    if (ok == true && mounted) {
      await showSuccessSheet(
        context,
        icon: Icons.receipt_long_rounded,
        title: tr('Đặt thuê thành công'),
        message: tr('Đã gửi yêu cầu thuê, chờ chủ đồ duyệt.'),
        buttonText: tr('Xem chuyến thuê'),
      );
      if (!mounted) return;
      Navigator.of(context).popUntil((route) => route.isFirst);
      NotificationCenter.instance.openTab?.call(MainShell.rentalsTab);
    }
  }

  Widget _content(Item item, bool mine) {
    final rented = item.status == 'Rented';
    final canRent = !mine && (item.status == 'Available' || rented);
    final loc = MaterialLocalizations.of(context);
    final specs = <(String, String)>[
      (tr('Danh mục'), tr(item.categoryName)),
      if ((item.brand ?? '').trim().isNotEmpty) (tr('Hãng'), item.brand!.trim()),
      (tr('Tình trạng'), conditionLabels[item.condition] ?? item.condition),
      (tr('Tiền cọc'), formatVnd(item.depositAmount)),
      (tr('Nơi nhận đồ'), item.locationText ?? tr('Hai bên tự hẹn nơi giao nhận')),
      (tr('Đăng ngày'), fmtDate(item.createdAt)),
    ];
    final similar = _similar.where((i) => i.id != item.id).take(6).toList();
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.only(bottom: 20),
            children: [
              // Thanh trên gọn đúng Board 3 trái: "<" trái · "Chi tiết đồ" đậm giữa · tim gọn phải
              Padding(
                padding: const EdgeInsets.fromLTRB(pagePadding, 6, pagePadding, 0),
                child: SizedBox(
                  height: 46,
                  child: Row(
                    children: [
                      KitBackButton(
                        tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                        onTap: () => Navigator.maybePop(context),
                      ),
                      Expanded(
                        child: Text(
                          tr('Chi tiết đồ'),
                          textAlign: TextAlign.center,
                          style: kHead(19, weight: FontWeight.w500),
                        ),
                      ),
                      FavoriteHeart(itemId: item.id, circle: true),
                    ],
                  ),
                ),
              ),
              // Breadcrumb chuẩn Board 3 trái: "Danh mục > ..." (đen) + tên đồ màu cam #FF5C00
              Padding(
                padding: const EdgeInsets.fromLTRB(pagePadding, 12, pagePadding, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${tr('Danh mục')} > ${tr(item.categoryName)} >', style: kText(13, FontWeight.w500, lh: 18)),
                    const SizedBox(height: 2),
                    Text(
                      item.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: kText(13, FontWeight.w500, lh: 18, color: AppColors.primary),
                    ),
                  ],
                ),
              ),
              _Gallery(images: item.images, categoryName: item.categoryName, itemId: item.id),
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: pagePadding),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item.name.toUpperCase(), style: kHead(18, weight: FontWeight.w600, lh: 24)),
                    const SizedBox(height: 4),
                    Text(
                      '${formatVnd(item.pricePerDay)} ${tr('/ ngày')}',
                      style: kText(14.5, FontWeight.w400, color: AppColors.muted),
                    ),
                    const SizedBox(height: 16),
                    _dayChips(item),
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                      decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(10)),
                      child: Row(
                        children: [
                          Text('${tr('Cọc')}: ', style: kText(13.5, FontWeight.w500, color: AppColors.ink)),
                          Text(formatVnd(item.depositAmount), style: kHead(13.5, weight: FontWeight.w700)),
                          const Spacer(),
                          Icon(
                            rented ? Icons.schedule_rounded : Icons.check_circle_outline_rounded,
                            size: 16,
                            color: rented ? AppColors.warning : AppColors.success,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            rented ? tr('Đang thuê') : tr('Sẵn sàng'),
                            style: kText(12.5, FontWeight.w500, color: rented ? AppColors.warning : AppColors.success),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    _whiteRow(
                      icon: Icons.calendar_today_outlined,
                      title: tr('Ngày thuê'),
                      value: _range == null
                          ? tr('Chưa chọn ngày')
                          : tr('{0} đến {1}', [
                              loc.formatShortMonthDay(_range!.start),
                              loc.formatShortMonthDay(_range!.end),
                            ]),
                      action: canRent ? (_range == null ? tr('Chọn ngày') : tr('Đổi')) : null,
                      onTap: canRent ? () => _pickDates(item) : null,
                    ),
                    const SizedBox(height: 10),
                    _Accordion(title: tr('Mô tả'), initiallyOpen: true, child: _description(item)),
                    const SizedBox(height: 10),
                    _Accordion(
                      title: tr('Thông tin'),
                      child: Column(
                        children: [
                          for (final s in specs)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 5),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  SizedBox(
                                    width: 110,
                                    child: Text(s.$1, style: kText(13, FontWeight.w400, color: AppColors.muted)),
                                  ),
                                  Expanded(child: Text(s.$2, style: kText(13, FontWeight.w500, lh: 18))),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    Material(
                      color: AppColors.card,
                      borderRadius: BorderRadius.circular(12),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: mine ? null : () => _openOwner(item),
                        child: Padding(padding: const EdgeInsets.all(12), child: _owner(item, mine)),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(color: AppColors.tint, borderRadius: BorderRadius.circular(12)),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.verified_user_outlined, size: 22, color: AppColors.primary),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              tr(
                                'Tiền cọc được giữ trong ví RentMate và hoàn lại đầy đủ khi bạn trả đồ đúng tình trạng.',
                              ),
                              style: kText(12.5, FontWeight.w400, lh: 18),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (similar.isNotEmpty) ...[
                const SizedBox(height: 24),
                UbiSectionTitle(tr('Đồ tương tự')),
                const SizedBox(height: 12),
                UbiProductGrid(
                  items: similar,
                  onTap: (i) =>
                      Navigator.of(context).push(MaterialPageRoute(builder: (_) => ItemDetailScreen(itemId: i.id))),
                ),
              ],
            ],
          ),
        ),
        _bottomBar(item, mine, rented, canRent),
      ],
    );
  }

  /// Hàng 5 ô chọn số ngày chuẩn Board 3 trái: bo 12, ô đang chọn nền cam rất nhạt #FFF5EF + viền cam #FF5C00.
  Widget _dayChips(Item item) {
    final options = {1, 3, 7, item.hasDeal ? item.discountMinDays : 14, 30}.toList()..sort();
    final days = options.contains(_previewDays) ? _previewDays : options.first;
    final discount = item.discountFor(days);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            for (var i = 0; i < options.length; i++) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(
                child: GestureDetector(
                  onTap: () => setState(() => _previewDays = options[i]),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    decoration: BoxDecoration(
                      color: options[i] == days ? const Color(0xFFFFF5EF) : Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: options[i] == days ? AppColors.primary : AppColors.border,
                        width: options[i] == days ? 1.6 : 1,
                      ),
                    ),
                    child: Column(
                      children: [
                        Text(
                          '${options[i]}',
                          style: kHead(
                            14.5,
                            weight: FontWeight.w700,
                            color: options[i] == days ? AppColors.primary : AppColors.ink,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          tr('ngày'),
                          style: kText(
                            11,
                            options[i] == days ? FontWeight.w600 : FontWeight.w400,
                            color: options[i] == days ? AppColors.primary : AppColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 10),
        Text.rich(
          TextSpan(
            children: [
              TextSpan(text: tr('Thuê {0} ngày: ', [days])),
              TextSpan(text: formatVnd(item.rentFor(days)), style: kHead(14, weight: FontWeight.w700)),
              if (discount > 0)
                TextSpan(
                  text: '  ${tr('giảm {0}', [formatVnd(discount)])}',
                  style: kText(12.5, FontWeight.w600, color: AppColors.primary),
                ),
              if (discount == 0 && item.hasDeal)
                TextSpan(
                  text: '  ${tr('-{0}% khi thuê từ {1} ngày', [item.discountPercent, item.discountMinDays])}',
                  style: kText(12.5, FontWeight.w500, color: AppColors.primary),
                ),
            ],
          ),
          style: kText(13, FontWeight.w400, color: AppColors.muted),
        ),
      ],
    );
  }

  Widget _whiteRow({
    required IconData icon,
    required String title,
    required String value,
    String? action,
    VoidCallback? onTap,
  }) => Material(
    color: AppColors.card,
    borderRadius: BorderRadius.circular(12),
    child: InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 11, 8, 11),
        child: Row(
          children: [
            Icon(icon, size: 20, color: AppColors.primary),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: kText(14, FontWeight.w500)),
                  Text(value, style: kText(12.5, FontWeight.w400, color: AppColors.muted)),
                ],
              ),
            ),
            if (action != null) ...[
              Text(action, style: kText(13, FontWeight.w500, color: AppColors.primary)),
              const Icon(Icons.chevron_right_rounded, size: 22, color: AppColors.primary),
            ],
          ],
        ),
      ),
    ),
  );

  void _openOwner(Item item) {
    if (_guest) {
      requireLogin(context, tr('xem hồ sơ chủ đồ'));
      return;
    }
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => UserProfileScreen(userId: item.ownerId)));
  }

  Widget _owner(Item item, bool mine) {
    final joined = _ownerJoined;
    return Row(
      children: [
        UserAvatar(name: item.ownerName, url: item.ownerAvatarUrl, radius: 22),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(item.ownerName, style: kText(15, FontWeight.w500, lh: 20)),
              Text(
                [
                  mine ? tr('Đây là đồ của bạn') : tr('Chủ đồ'),
                  if (joined != null) tr('Tham gia {0}', ['${joined.month.toString().padLeft(2, '0')}/${joined.year}']),
                ].join(' · '),
                style: kText(12, FontWeight.w400, color: AppColors.muted),
              ),
            ],
          ),
        ),
        if (!mine) const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
      ],
    );
  }

  Widget _description(Item item) {
    final text = item.description.isEmpty ? tr('(Chủ đồ chưa viết mô tả)') : item.description;
    final long = text.length > 160;
    final style = kText(13.5, FontWeight.w400, lh: 20, color: const Color(0xFF4A4A4A));
    if (!long || _moreDescription) return Text(text, style: style);
    return GestureDetector(
      onTap: () => setState(() => _moreDescription = true),
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(text: '${text.substring(0, 160).trimRight()}... ', style: style),
            TextSpan(
              text: tr('Xem thêm'),
              style: kText(13.5, FontWeight.w500, lh: 20, color: AppColors.primary),
            ),
          ],
        ),
      ),
    );
  }

  Widget _bottomBar(Item item, bool mine, bool rented, bool canRent) {
    final bottom = MediaQuery.of(context).padding.bottom;
    final days = _range == null ? 0 : _range!.end.difference(_range!.start).inDays + 1;
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        boxShadow: [BoxShadow(color: Color(0x0F000000), blurRadius: 12, offset: Offset(0, -2))],
      ),
      padding: EdgeInsets.fromLTRB(pagePadding, 10, pagePadding, bottom > 10 ? bottom : 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (days > 0)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(tr('Tổng {0} ngày', [days]), style: kText(13, FontWeight.w400, color: AppColors.muted)),
                  ),
                  Text(formatVnd(item.rentFor(days)), style: kText(16, FontWeight.w600)),
                ],
              ),
            ),
          Row(
            children: [
              if (!mine) ...[
                Material(
                  color: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                    side: const BorderSide(color: AppColors.border, width: 1.2),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => _soon(tr('Nhắn tin với chủ đồ')),
                    child: const SizedBox(
                      width: 48,
                      height: 48,
                      child: Icon(Icons.chat_bubble_outline_rounded, size: 20, color: AppColors.ink),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: FilledButton(
                  onPressed: canRent ? () => _book(item) : null,
                  child: Text(
                    mine
                        ? tr('Đồ của bạn')
                        : rented
                        ? tr('Đặt ngày khác')
                        : tr('Đặt thuê ngay'),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Accordion extends StatefulWidget {
  final String title;
  final Widget child;
  final bool initiallyOpen;
  const _Accordion({required this.title, required this.child, this.initiallyOpen = false});

  @override
  State<_Accordion> createState() => _AccordionState();
}

class _AccordionState extends State<_Accordion> {
  late bool _open = widget.initiallyOpen;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => setState(() => _open = !_open),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 8, 12),
              child: Row(
                children: [
                  Expanded(child: Text(widget.title, style: kText(14, FontWeight.w500))),
                  AnimatedRotation(
                    turns: _open ? 0.5 : 0,
                    duration: const Duration(milliseconds: 180),
                    child: const Icon(Icons.keyboard_arrow_down_rounded, size: 22),
                  ),
                ],
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            alignment: Alignment.topCenter,
            child: _open
                ? Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 12), child: widget.child)
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }
}

class _Gallery extends StatefulWidget {
  final List<ItemImage> images;
  final String categoryName;
  final int itemId;
  const _Gallery({required this.images, required this.categoryName, required this.itemId});

  @override
  State<_Gallery> createState() => _GalleryState();
}

class _GalleryState extends State<_Gallery> {
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final images = widget.images;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: pagePadding),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: ColoredBox(
              color: AppColors.card,
              child: AspectRatio(
                aspectRatio: 1.15,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    images.isEmpty
                        ? LayoutBuilder(
                            builder: (_, c) => ItemThumb(
                              categoryName: widget.categoryName,
                              size: c.maxWidth,
                              height: c.maxHeight,
                              radius: 0,
                            ),
                          )
                        : PageView.builder(
                            itemCount: images.length,
                            onPageChanged: (i) => setState(() => _page = i),
                            itemBuilder: (_, i) => GestureDetector(
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute(
                                  builder: (_) => _FullScreenGallery(images: images, initialPage: i),
                                ),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Image.network(
                                  images[i].url,
                                  fit: BoxFit.contain,
                                  color: AppColors.card,
                                  colorBlendMode: BlendMode.multiply,
                                  loadingBuilder: (_, child, p) =>
                                      p == null ? child : const Center(child: CircularProgressIndicator()),
                                  errorBuilder: (_, _, _) => const Center(
                                    child: Icon(Icons.broken_image_outlined, size: 48, color: AppColors.muted),
                                  ),
                                ),
                              ),
                            ),
                          ),
                    if (images.length > 1)
                      Positioned(
                        left: 10,
                        bottom: 10,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(6)),
                          child: Text('${_page + 1}/${images.length}', style: kText(11, FontWeight.w500)),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (images.length > 1) ...[
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < images.length; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  margin: const EdgeInsets.symmetric(horizontal: 2.5),
                  width: i == _page ? 16 : 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: i == _page ? AppColors.primary : AppColors.lilac,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _FullScreenGallery extends StatefulWidget {
  final List<ItemImage> images;
  final int initialPage;
  const _FullScreenGallery({required this.images, required this.initialPage});

  @override
  State<_FullScreenGallery> createState() => _FullScreenGalleryState();
}

class _FullScreenGalleryState extends State<_FullScreenGallery> {
  late final _controller = PageController(initialPage: widget.initialPage);
  late int _page = widget.initialPage;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text('${_page + 1}/${widget.images.length}'),
      ),
      body: PageView.builder(
        controller: _controller,
        itemCount: widget.images.length,
        onPageChanged: (i) => setState(() => _page = i),
        itemBuilder: (_, i) => InteractiveViewer(
          maxScale: 4,
          child: Center(child: Image.network(widget.images[i].url, fit: BoxFit.contain)),
        ),
      ),
    );
  }
}
