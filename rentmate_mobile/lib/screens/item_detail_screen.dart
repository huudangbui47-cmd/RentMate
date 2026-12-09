import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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

/// Màn chi tiết đồ chuẩn ngôn ngữ Selmate:
/// Ảnh lớn tràn khung kèm nút "<" & "♡" nổi + dãy ảnh thu nhỏ vuông ·
/// giá nổi bật + huy hiệu "Đảm bảo tiền cọc" xanh lá mạ · tiêu đề gọn ·
/// các thẻ trắng bo 20 viền mảnh (Ngày thuê, Mô tả, Thông tin, Chủ đồ) · nút pill xanh rừng cố định đáy.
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
      backgroundColor: AppColors.background,
      body: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.dark,
        child: FutureBuilder<(Item, String?)>(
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
      ),
    );
  }

  void _soon(String what) => showSnack(context, tr('{0} sẽ có trong bản cập nhật tới.', [what]));

  Future<void> _pickDates(Item item) async {
    final picked = await SelectDateScreen.open(context, itemId: item.id, initial: _range, rentFor: item.rentFor);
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
    final range = _range ?? await SelectDateScreen.open(context, itemId: item.id, rentFor: item.rentFor);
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
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              _Gallery(
                images: item.images,
                categoryName: item.categoryName,
                itemId: item.id,
                onBack: () => Navigator.maybePop(context),
              ),
              const SizedBox(height: 16),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: pagePadding),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Danh mục + trạng thái sẵn sàng + yêu cầu CCCD (nếu có)
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: AppColors.tint,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            tr(item.categoryName),
                            style: kText(12, FontWeight.w500, color: AppColors.link),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: (rented ? AppColors.warning : AppColors.success).withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                rented ? Icons.schedule_rounded : Icons.check_circle_rounded,
                                size: 13,
                                color: rented ? AppColors.warning : AppColors.success,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                rented ? tr('Đang thuê') : tr('Sẵn sàng'),
                                style: kText(12, FontWeight.w600, color: rented ? AppColors.warning : AppColors.success),
                              ),
                            ],
                          ),
                        ),
                        if (item.requireVerifiedRenter)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: AppColors.info.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.badge_outlined, size: 13, color: AppColors.info),
                                const SizedBox(width: 4),
                                Text(
                                  tr('Yêu cầu xác thực CCCD'),
                                  style: kText(12, FontWeight.w600, color: AppColors.info),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    // Giá nổi bật + huy hiệu "Đảm bảo tiền cọc" xanh lá mạ chuẩn Selmate
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: formatVnd(item.pricePerDay),
                                  style: kHead(23, weight: FontWeight.w700, lh: 28),
                                ),
                                TextSpan(
                                  text: ' ${tr('/ngày')}',
                                  style: kText(14, FontWeight.w400, color: AppColors.muted),
                                ),
                              ],
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: AppColors.accentSoft,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(Icons.verified_user_rounded, size: 14, color: AppColors.accent),
                              const SizedBox(width: 5),
                              Text(
                                tr('Đảm bảo tiền cọc'),
                                style: kText(11.5, FontWeight.w600, color: AppColors.primary),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    // Tên món đồ gọn gàng, tự nhiên
                    Text(item.name, style: kHead(19, weight: FontWeight.w600, lh: 25)),
                    const SizedBox(height: 8),
                    // Vị trí + Tình trạng
                    Wrap(
                      spacing: 12,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (item.locationText != null) LocationText(item.locationText!, fontSize: 13),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.auto_awesome_outlined, size: 15, color: AppColors.muted),
                            const SizedBox(width: 4),
                            Text(
                              conditionLabels[item.condition] ?? item.condition,
                              style: kText(13, FontWeight.w400, color: AppColors.muted),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    // Thẻ Tiền cọc + Ngày thuê gom gọn
                    Container(
                      decoration: BoxDecoration(
                        color: AppColors.card,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Column(
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                            child: Row(
                              children: [
                                Container(
                                  width: 36,
                                  height: 36,
                                  decoration: const BoxDecoration(
                                    color: AppColors.accentSoft,
                                    shape: BoxShape.circle,
                                  ),
                                  child: const Icon(Icons.shield_outlined, size: 18, color: AppColors.primary),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(tr('Tiền cọc hoàn lại'), style: kText(12.5, FontWeight.w400, color: AppColors.muted)),
                                      Text(formatVnd(item.depositAmount), style: kHead(15, weight: FontWeight.w700)),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Divider(height: 1, indent: 16, endIndent: 16),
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
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    _Accordion(title: tr('Mô tả'), initiallyOpen: true, child: _description(item)),
                    const SizedBox(height: 12),
                    // Khai báo khuyết điểm / hiện trạng bên trong có sẵn
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: item.knownDefects != null
                            ? AppColors.warning.withValues(alpha: 0.08)
                            : AppColors.card,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: item.knownDefects != null
                              ? AppColors.warning.withValues(alpha: 0.35)
                              : AppColors.border,
                        ),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            item.knownDefects != null ? Icons.report_problem_outlined : Icons.verified_outlined,
                            size: 20,
                            color: item.knownDefects != null ? AppColors.warning : AppColors.primary,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  tr('Hiện trạng & Khuyết điểm có sẵn'),
                                  style: kText(13.5, FontWeight.w600, color: AppColors.ink),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  item.knownDefects ??
                                      tr('Chủ đồ cam kết đồ hoạt động tốt 100%, không ghi nhận lỗi ẩn.'),
                                  style: kText(13, FontWeight.w400, lh: 19, color: AppColors.muted),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    _Accordion(
                      title: tr('Thông tin chi tiết'),
                      child: Column(
                        children: [
                          for (final s in specs)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 5),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  SizedBox(
                                    width: 112,
                                    child: Text(s.$1, style: kText(13, FontWeight.w400, color: AppColors.muted)),
                                  ),
                                  Expanded(child: Text(s.$2, style: kText(13, FontWeight.w500, lh: 18))),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Material(
                      color: AppColors.card,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                        side: const BorderSide(color: AppColors.border),
                      ),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(20),
                        onTap: mine ? null : () => _openOwner(item),
                        child: Padding(padding: const EdgeInsets.all(14), child: _owner(item, mine)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.accentSoft,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.verified_user_rounded, size: 20, color: AppColors.primary),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              tr(
                                'Tiền cọc được giữ trong ví RentMate và hoàn lại đầy đủ khi bạn trả đồ đúng tình trạng.',
                              ),
                              style: kText(12.5, FontWeight.w400, lh: 18, color: AppColors.primary),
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

  Widget _whiteRow({
    required IconData icon,
    required String title,
    required String value,
    String? action,
    VoidCallback? onTap,
  }) => InkWell(
    borderRadius: const BorderRadius.vertical(bottom: Radius.circular(20)),
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 12, 14),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: const BoxDecoration(
              color: AppColors.tint,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 18, color: AppColors.primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: kText(12.5, FontWeight.w400, color: AppColors.muted)),
                Text(value, style: kText(14, FontWeight.w600)),
              ],
            ),
          ),
          if (action != null) ...[
            Text(action, style: kText(13, FontWeight.w600, color: AppColors.link)),
            const Icon(Icons.chevron_right_rounded, size: 20, color: AppColors.link),
          ],
        ],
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
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      padding: EdgeInsets.fromLTRB(pagePadding, 12, pagePadding, bottom > 12 ? bottom : 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (days > 0)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  Expanded(
                    child: Text(tr('Tổng {0} ngày', [days]), style: kText(13, FontWeight.w400, color: AppColors.muted)),
                  ),
                  Text(formatVnd(item.rentFor(days)), style: kHead(16, weight: FontWeight.w700)),
                ],
              ),
            ),
          Row(
            children: [
              if (!mine) ...[
                Material(
                  color: AppColors.card,
                  shape: const CircleBorder(
                    side: BorderSide(color: AppColors.border, width: 1.2),
                  ),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => _soon(tr('Nhắn tin với chủ đồ')),
                    child: const SizedBox(
                      width: 50,
                      height: 50,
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
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () => setState(() {
              _open = !_open;
            }),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
              child: Row(
                children: [
                  Expanded(child: Text(widget.title, style: kText(14.5, FontWeight.w600))),
                  AnimatedRotation(
                    turns: _open ? 0.5 : 0,
                    duration: const Duration(milliseconds: 180),
                    child: const Icon(Icons.keyboard_arrow_down_rounded, size: 22, color: AppColors.muted),
                  ),
                ],
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            alignment: Alignment.topCenter,
            child: _open
                ? Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), child: widget.child)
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
  final VoidCallback onBack;
  const _Gallery({
    required this.images,
    required this.categoryName,
    required this.itemId,
    required this.onBack,
  });

  @override
  State<_Gallery> createState() => _GalleryState();
}

class _GalleryState extends State<_Gallery> {
  final _controller = PageController();
  int _page = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _jumpTo(int index) {
    setState(() {
      _page = index;
    });
    if (_controller.hasClients) {
      _controller.animateToPage(
        index,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final images = widget.images;
    final topPad = MediaQuery.of(context).padding.top;
    return Column(
      children: [
        // Ảnh chính tràn khung 100% BoxFit.cover kèm nút "<" & "♡" nổi trên ảnh
        ClipRRect(
          borderRadius: const BorderRadius.vertical(bottom: Radius.circular(26)),
          child: ColoredBox(
            color: AppColors.imageBg,
            child: SizedBox(
              width: double.infinity,
              height: 340 + topPad,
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
                          controller: _controller,
                          itemCount: images.length,
                          onPageChanged: (i) => setState(() {
                            _page = i;
                          }),
                          itemBuilder: (_, i) => GestureDetector(
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => _FullScreenGallery(images: images, initialPage: i),
                              ),
                            ),
                            child: CachedNetworkImage(
                              imageUrl: images[i].url,
                              fit: BoxFit.cover,
                              width: double.infinity,
                              height: double.infinity,
                              memCacheWidth: 1000,
                              placeholder: (_, _) => const Center(child: CircularProgressIndicator()),
                              errorWidget: (_, _, _) => const Center(
                                child: Icon(Icons.broken_image_outlined, size: 48, color: AppColors.muted),
                              ),
                            ),
                          ),
                        ),
                  // Lớp chuyển sắc nhẹ đỉnh ảnh giúp nút nổi luôn dễ nhìn
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    height: topPad + 66,
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.black.withValues(alpha: 0.28),
                              Colors.transparent,
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  // Nút quay lại & nút yêu thích nổi góc trên
                  Positioned(
                    top: topPad + 10,
                    left: pagePadding,
                    right: pagePadding,
                    child: Row(
                      children: [
                        KitBackButton(
                          tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                          onTap: widget.onBack,
                        ),
                        const Spacer(),
                        FavoriteHeart(itemId: widget.itemId, circle: true),
                      ],
                    ),
                  ),
                  // Bộ đếm ảnh 1/n góc dưới phải
                  if (images.length > 1)
                    Positioned(
                      right: 14,
                      bottom: 14,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.56),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          '${_page + 1}/${images.length}',
                          style: kText(12, FontWeight.w600, color: Colors.white),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        // Dãy ảnh thu nhỏ vuông bo góc ngay dưới ảnh chính (chuẩn Selmate)
        if (images.length > 1) ...[
          const SizedBox(height: 12),
          SizedBox(
            height: 60,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: pagePadding),
              itemCount: images.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (_, i) {
                final active = i == _page;
                return GestureDetector(
                  onTap: () => _jumpTo(i),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    width: 60,
                    height: 60,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: active ? AppColors.primary : AppColors.border,
                        width: active ? 2 : 1,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: CachedNetworkImage(
                      imageUrl: images[i].url,
                      fit: BoxFit.cover,
                      memCacheWidth: 200,
                      placeholder: (_, _) => const ColoredBox(color: AppColors.imageBg),
                      errorWidget: (_, _, _) => const ColoredBox(color: AppColors.imageBg),
                    ),
                  ),
                );
              },
            ),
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
          child: Center(child: CachedNetworkImage(imageUrl: widget.images[i].url, fit: BoxFit.contain)),
        ),
      ),
    );
  }
}
