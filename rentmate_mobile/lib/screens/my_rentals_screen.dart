import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../services/auth_service.dart';
import '../services/condition_report_service.dart';
import '../services/item_service.dart';
import '../services/payment_service.dart';
import '../services/shipping_service.dart';
import '../services/rental_service.dart';
import '../services/wallet_service.dart';
import '../theme.dart';
import '../widgets/ui.dart';
import '../widgets/kit.dart';
import '../widgets/policy_sheet.dart';
import 'notifications_screen.dart';
import 'condition_report_screen.dart';
import 'rental_chat_screen.dart';
import 'shipping_screen.dart';
import 'vnpay_screen.dart';
import 'wallet_screen.dart';
import 'main_shell.dart';
import '../l10n/l10n.dart';
import '../services/config_service.dart';

/// Danh sách đơn thuê: nút gạt "Tôi đi thuê / Đồ tôi cho thuê" trong đầu trang, hàng lọc theo trạng thái,
/// mỗi đơn là một thẻ kiểu "Deals" của mẫu (nhãn trạng thái, ảnh giữa, tên giữa, mô tả xám, nút "Xem chi tiết").
class MyRentalsScreen extends StatefulWidget {
  const MyRentalsScreen({super.key});

  @override
  State<MyRentalsScreen> createState() => _MyRentalsScreenState();
}

class _MyRentalsScreenState extends State<MyRentalsScreen> with SingleTickerProviderStateMixin {
  late Future<(List<Rental>, String)> _future = _load();
  late final TabController _tabs = TabController(length: 2, vsync: this)
    ..addListener(() {
      if (!_tabs.indexIsChanging) {
        setState(() {
          _filter = 'all';
          _onlyAction = false;
        });
      }
    });
  String _filter = 'all';
  bool _onlyAction = false;

  // Nhóm trạng thái cho hàng lọc
  static const _groups = <String, List<String>>{
    'waiting': ['Pending', 'Approved', 'WaitingForPickup'],
    'renting': ['Rented', 'Overdue', 'Returned', 'DamageClaimed', 'Disputed'],
    'done': ['Completed'],
    'closed': ['Cancelled', 'Rejected'],
  };

  Map<String, String> get _groupTitles => {
    'all': tr('Tất cả'),
    'waiting': tr('Đang chờ'),
    'renting': tr('Đang thuê'),
    'done': tr('Hoàn tất'),
    'closed': tr('Đã hủy'),
  };

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<(List<Rental>, String)> _load() async {
    final userId = await AuthService().getUserId();
    if (userId == null) throw Exception(tr('Bạn cần đăng nhập lại'));
    return (await RentalService().getMyRentals(), userId);
  }

  Future<void> _reload() async {
    setState(() {
      _future = _load();
    });
    await _future;
  }

  Future<void> _open(Rental r, bool isOwner) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => RentalDetailScreen(rental: r, isOwner: isOwner),
      ),
    );
    if (mounted) await _reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: RcAppBar(
        title: Text(tr('Đơn thuê')),
        actions: const [NotificationBell()],
        bottom: SegmentTabs([tr('Tôi đi thuê'), tr('Đồ tôi cho thuê')], controller: _tabs),
      ),
      body: FutureBuilder<(List<Rental>, String)>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done && !snap.hasData) return const LoadingView();
          if (snap.hasError) return ErrorView(message: errorText(snap.error!), onRetry: _reload);
          final (rentals, userId) = snap.data!;
          final isOwner = _tabs.index == 1;
          final mine = rentals.where((r) => isOwner ? r.ownerId == userId : r.renterId == userId).toList();
          final actionCount = mine.where((r) => needsMe(r, isOwner)).length;
          var shown = _filter == 'all' ? mine : mine.where((r) => _groups[_filter]!.contains(r.status)).toList();
          if (_onlyAction) {
            shown = shown.where((r) => needsMe(r, isOwner)).toList();
          }
          int count(String g) => g == 'all' ? mine.length : mine.where((r) => _groups[g]!.contains(r.status)).length;
          // Chỉ hiện bảng tạm tính tổng thanh toán ở tab "Tôi đi thuê" (tránh rối mắt ở tab "Đồ tôi cho thuê")
          final activeList = isOwner
              ? const <Rental>[]
              : mine.where((r) => ['Pending', 'Approved', 'WaitingForPickup', 'Rented'].contains(r.status)).toList();
          final activeRent = activeList.fold<num>(0, (s, r) => s + r.totalPrice);
          final activeDeposit = activeList.fold<num>(0, (s, r) => s + r.depositAmount);
          return RefreshIndicator(
            color: AppColors.primary,
            onRefresh: _reload,
            child: ListView(
              padding: EdgeInsets.only(top: 10, bottom: navPillSpace(context)),
              children: [
                if (actionCount > 0) ...[
                  _actionBanner(actionCount),
                  const SizedBox(height: 12),
                ],
                if (mine.isNotEmpty) ...[
                  SizedBox(
                    height: 38,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: pagePadding),
                      children: [
                        for (final g in _groupTitles.keys) ...[
                          if (g != 'all') const SizedBox(width: 8),
                          RcChip(
                            label: '${_groupTitles[g]} (${count(g)})',
                            selected: !_onlyAction && _filter == g,
                            onTap: () => setState(() {
                              _onlyAction = false;
                              _filter = g;
                            }),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                ],
                if (shown.isEmpty)
                  RcCard(
                    margin: const EdgeInsets.symmetric(horizontal: pagePadding),
                    child: mine.isEmpty
                        ? EmptyView(
                            icon: isOwner ? Icons.handshake_outlined : Icons.shopping_cart_outlined,
                            title: isOwner ? tr('Chưa có ai thuê đồ của bạn') : tr('Bạn chưa thuê đồ nào'),
                            subtitle: isOwner
                                ? tr('Đăng thêm đồ trong mục "Đồ của tôi" để có người thuê.')
                                : tr('Vào Sản phẩm để tìm đồ cần thuê.'),
                          )
                        : EmptyView(icon: Icons.filter_alt_off_outlined, title: tr('Không có đơn nào ở mục này')),
                  )
                else ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: pagePadding),
                    child: Column(
                      children: [
                        for (var i = 0; i < shown.length; i++) ...[
                          _cartRow(shown[i], isOwner),
                        ],
                      ],
                    ),
                  ),
                  if (activeList.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Container(
                      margin: const EdgeInsets.symmetric(horizontal: pagePadding),
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                      decoration: BoxDecoration(
                        color: AppColors.card,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          InfoRow(tr('Tiền thuê ({0} đơn)', [activeList.length]), formatVnd(activeRent)),
                          InfoRow(tr('Tiền cọc (hoàn lại)'), formatVnd(activeDeposit)),
                          const Divider(height: 18),
                          InfoRow(tr('Tổng thanh toán'), formatVnd(activeRent + activeDeposit), bold: true),
                        ],
                      ),
                    ),
                  ],
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  /// Thanh thông báo gọn đầu danh sách khi có đơn cần bạn xử lý, bấm để lọc ngay.
  Widget _actionBanner(int count) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: pagePadding),
      child: Material(
        color: AppColors.accentSoft,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: AppColors.accent.withValues(alpha: 0.45)),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => setState(() {
            _onlyAction = !_onlyAction;
            if (_onlyAction) _filter = 'all';
          }),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            child: Row(
              children: [
                Container(
                  width: 9,
                  height: 9,
                  decoration: const BoxDecoration(color: AppColors.accent, shape: BoxShape.circle),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    tr('Bạn có {0} đơn cần xử lý', [count]),
                    style: kText(13.5, FontWeight.w500, color: AppColors.primary),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  _onlyAction ? tr('Hiện tất cả') : tr('Lọc ngay'),
                  style: kText(13, FontWeight.w600, color: AppColors.link),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // Đơn đang chờ chính mình làm bước tiếp theo
  static bool needsMe(Rental r, bool isOwner) {
    if (isOwner) {
      return r.status == 'Pending' ||
          r.status == 'Returned' ||
          r.hasPendingExtension ||
          r.ownerCanFinalizeDamage ||
          r.ownerCanCancel ||
          (r.status == 'WaitingForPickup' && r.isShipping && r.shippingOrderCode == null);
    }
    return r.status == 'Approved' ||
        r.status == 'WaitingForPickup' ||
        r.status == 'Rented' ||
        r.status == 'Overdue' ||
        r.status == 'DamageClaimed' ||
        r.renterCanForceComplete;
  }

  /// Thẻ đơn thuê chuẩn Selmate: thẻ trắng bo 20 viền mảnh, ảnh tràn khung, chấm xanh lá mạ báo cần xử lý, nút pill.
  Widget _cartRow(Rental r, bool isOwner) {
    final actionNeeded = needsMe(r, isOwner);
    final shortRange = '${two(r.startDate.day)}/${two(r.startDate.month)} – ${two(r.endDate.day)}/${two(r.endDate.month)}';
    final otherPerson = isOwner ? r.renterName : r.ownerName;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: AppColors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: AppColors.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => _open(r, isOwner),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        ItemThumb(
                          categoryName: r.categoryName,
                          imageUrl: r.itemImageUrl,
                          size: 74,
                          height: 74,
                          radius: 14,
                        ),
                        if (actionNeeded)
                          Positioned(
                            top: -3,
                            right: -3,
                            child: Container(
                              width: 13,
                              height: 13,
                              decoration: BoxDecoration(
                                color: AppColors.accent,
                                shape: BoxShape.circle,
                                border: Border.all(color: Colors.white, width: 2),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  r.itemName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: kHead(15.5, weight: FontWeight.w600, lh: 20),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(tr('#{0}', [r.id]), style: kText(12.5, FontWeight.w500, color: AppColors.muted)),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '$otherPerson · $shortRange',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: kText(13, FontWeight.w400, color: AppColors.muted),
                          ),
                          const SizedBox(height: 8),
                          StatusBadge(rentalStatusLabels[r.status] ?? r.status, statusColor(r.status)),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Divider(height: 1, color: AppColors.divider),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: Text(formatVnd(r.totalPrice), style: kHead(16, weight: FontWeight.w700)),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(
                        color: actionNeeded ? AppColors.primary : AppColors.background,
                        borderRadius: BorderRadius.circular(20),
                        border: actionNeeded ? null : Border.all(color: AppColors.border),
                      ),
                      child: Text(
                        tr('Xem Chi Tiết'),
                        style: kText(
                          13,
                          FontWeight.w600,
                          color: actionNeeded ? Colors.white : AppColors.ink,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Chi tiết một đơn thuê (mở từ thẻ ở danh sách): các khối trắng như "Pickup & Return" của mẫu,
/// các nút thao tác theo bước nằm ở thanh đáy.
class RentalDetailScreen extends StatefulWidget {
  final Rental rental;
  final bool isOwner;
  const RentalDetailScreen({super.key, required this.rental, required this.isOwner});

  @override
  State<RentalDetailScreen> createState() => _RentalDetailScreenState();
}

class _RentalDetailScreenState extends State<RentalDetailScreen> {
  late Rental _rental = widget.rental;
  final _busy = <int>{}; // đơn đang gửi thao tác, khóa nút để không bấm 2 lần
  Timer? _inspectionTimer;
  bool _shippingEnabled = false;

  @override
  void initState() {
    super.initState();
    _syncTimer();
    ShippingService().isEnabled().then((on) {
      if (mounted) {
        setState(() {
          _shippingEnabled = on;
        });
      }
    });
  }

  @override
  void dispose() {
    _inspectionTimer?.cancel();
    super.dispose();
  }

  void _syncTimer() {
    _inspectionTimer?.cancel();
    if (!widget.isOwner && _rental.inInspectionWindow) {
      _inspectionTimer = Timer.periodic(const Duration(minutes: 1), (_) {
        if (!mounted) return;
        setState(() {});
        if (!_rental.inInspectionWindow) _inspectionTimer?.cancel();
      });
    }
  }

  // Api chưa có lấy riêng 1 đơn: tải danh sách đơn của mình rồi lấy đúng đơn này
  Future<void> _reload() async {
    try {
      final list = await RentalService().getMyRentals();
      final fresh = list.where((x) => x.id == _rental.id).firstOrNull;
      if (fresh != null && mounted) {
        setState(() {
          _rental = fresh;
        });
        _syncTimer();
      }
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    }
  }

  bool _actionLocked = false;

  // Khóa đồng bộ ngay trước mọi await (dialog, nạp số dư, API) để chống bấm đúp khi máy lag
  Future<void> _guard(Future<void> Function() fn) async {
    if (_actionLocked) return;
    _actionLocked = true;
    try {
      await fn();
    } finally {
      _actionLocked = false;
    }
  }

  Future<void> _act(Rental r, String action, String doneText) async {
    if (_busy.contains(r.id)) return;
    setState(() {
      _busy.add(r.id);
    });
    try {
      await RentalService().updateStatus(r.id, action);
      if (!mounted) return;
      showSnack(context, doneText);
      await _reload();
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    } finally {
      if (mounted) {
        setState(() {
          _busy.remove(r.id);
        });
      }
    }
  }

  Future<void> _confirmAndAct(
    Rental r,
    String action,
    String doneText, {
    required String title,
    required String message,
    required String confirmText,
    bool danger = false,
  }) => _guard(() async {
    if (_busy.contains(r.id)) return;
    if (await confirmDialog(context, title: title, message: message, confirmText: confirmText, danger: danger)) {
      await _act(r, action, doneText);
    }
  });

  // Thanh toán: xem số dư trước, thiếu thì mời nạp tiền.
  Future<void> _pay(Rental r) => _guard(() async {
    if (_busy.contains(r.id)) return;
    WalletSummary wallet;
    try {
      wallet = await WalletService().getSummary();
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
      return;
    }
    if (!mounted) return;
    if (wallet.availableBalance < r.amountToPay) {
      final missing = r.amountToPay - wallet.availableBalance;
      if (await PaymentService().isVnPayEnabled()) {
        if (!mounted) return;
        final ok = await confirmDialog(
          context,
          title: tr('Ví còn thiếu {0}', [formatVnd(missing)]),
          message: tr(
            'Cần {0}, ví của bạn có {1}.\nThanh toán phần còn thiếu qua VNPay (thẻ ATM / QR ngân hàng). Xong, đơn được trả tiền tự động.',
            [formatVnd(r.amountToPay), formatVnd(wallet.availableBalance)],
          ),
          confirmText: tr('Trả qua VNPay'),
        );
        if (ok) await _payWithVnPay(r);
        return;
      }
      if (!mounted) return;
      final topUp = await confirmDialog(
        context,
        title: tr('Số dư không đủ'),
        message: tr('Cần {0}, ví của bạn có {1}.\nNạp thêm ít nhất {2} để thanh toán.', [
          formatVnd(r.amountToPay),
          formatVnd(wallet.availableBalance),
          formatVnd(r.amountToPay - wallet.availableBalance),
        ]),
        confirmText: tr('Nạp tiền'),
      );
      if (topUp && mounted) {
        await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const WalletScreen(standalone: true)));
        await _reload();
      }
      return;
    }
    final ok = await confirmDialog(
      context,
      title: tr('Thanh toán đơn #{0}?', [r.id]),
      message: (r.shippingFee ?? 0) > 0
          ? tr('Trừ {0} từ ví (thuê {1} + cọc {2} + ship {3}).\nSố dư sau thanh toán: {4}.', [
              formatVnd(r.amountToPay),
              formatVnd(r.totalPrice),
              formatVnd(r.depositAmount),
              formatVnd(r.shippingFee!),
              formatVnd(wallet.availableBalance - r.amountToPay),
            ])
          : tr('Trừ {0} từ ví (thuê {1} + cọc {2}).\nSố dư sau thanh toán: {3}.', [
              formatVnd(r.amountToPay),
              formatVnd(r.totalPrice),
              formatVnd(r.depositAmount),
              formatVnd(wallet.availableBalance - r.amountToPay),
            ]),
      confirmText: tr('Thanh toán'),
    );
    if (ok && mounted) {
      await _act(r, 'pay', tr('Thanh toán thành công. Chờ chủ đồ giao đồ.'));
    }
  });

  // Chạy một thao tác có gọi API, khóa nút của đơn trong lúc chờ
  Future<void> _run(Rental r, Future<void> Function() call, String doneText) async {
    if (_busy.contains(r.id)) return;
    setState(() {
      _busy.add(r.id);
    });
    try {
      await call();
      if (!mounted) return;
      showSnack(context, doneText);
      await _reload();
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    } finally {
      if (mounted) {
        setState(() {
          _busy.remove(r.id);
        });
      }
    }
  }

  // Chủ đồ hoàn tất: xem nhận xét AI của biên bản nhận lại, nhập số tiền trừ cọc (0 = hoàn đủ)
  Future<void> _complete(Rental r) => _guard(() async {
    if (_busy.contains(r.id)) return;
    ConditionReport? after;
    try {
      final reports = await ConditionReportService().getReports(r.id);
      after = reports.where((x) => x.reportType == 'AfterRental').firstOrNull;
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
      return;
    }
    if (!mounted) return;
    if (after == null) {
      showSnack(context, tr('Hãy chụp ảnh lập biên bản lúc nhận lại trước (nút "Biên bản")'), error: true);
      return;
    }

    final report = after;
    final result = await showModalBottomSheet<(num, String)>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _CompleteSheet(rental: r, report: report),
    );
    if (result == null || !mounted) return;
    final (damage, reason) = result;
    if (damage > r.depositAmount) {
      showSnack(context, tr('Không trừ quá tiền cọc {0}', [formatVnd(r.depositAmount)]), error: true);
      return;
    }
    if (damage > 0 && reason.isEmpty) {
      showSnack(context, tr('Hãy ghi lý do trừ cọc để người thuê biết'), error: true);
      return;
    }
    await _run(
      r,
      () => RentalService().complete(r.id, damageAmount: damage, damageNote: damage > 0 ? reason : null),
      damage > 0
          ? tr('Đã gửi yêu cầu bồi thường. Chờ người thuê đồng ý (tối đa {0} ngày).', [AppConfig.renterResponseDays])
          : tr('Đơn đã hoàn tất. Tiền đã vào ví.'),
    );
  });

  // Người thuê không đồng ý mức trừ cọc: gửi lý do, quản trị viên phân xử
  Future<void> _dispute(Rental r) => _guard(() async {
    if (_busy.contains(r.id)) return;
    final text = await showDialog<String>(
      context: context,
      builder: (_) => _ReasonDialog(
        title: tr('Khiếu nại bồi thường'),
        hint: tr('Vì sao bạn không đồng ý? (vd. vết xước đã có từ lúc giao)'),
        confirmText: tr('Gửi khiếu nại'),
      ),
    );
    if (text == null || !mounted) return;
    if (text.isEmpty) {
      showSnack(context, tr('Hãy nhập lý do khiếu nại'), error: true);
      return;
    }
    await _run(
      r,
      () => RentalService().dispute(r.id, text),
      tr('Đã gửi khiếu nại. Quản trị viên sẽ xem ảnh biên bản và phân xử.'),
    );
  });

  Future<void> _payWithVnPay(Rental r) async {
    if (_busy.contains(r.id)) return;
    setState(() {
      _busy.add(r.id);
    });
    try {
      final payment = await PaymentService().createVnPay(rentalId: r.id);
      if (!mounted) return;
      await Navigator.of(
        context,
      ).push<bool>(MaterialPageRoute(builder: (_) => VnPayScreen(paymentUrl: payment.paymentUrl)));
      await _reload();
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    } finally {
      if (mounted) {
        setState(() {
          _busy.remove(r.id);
        });
      }
    }
  }

  // Chủ đồ gửi hàng: chọn khối lượng để GHN tính phí rồi tạo vận đơn
  Future<void> _ship(Rental r) => _guard(() async {
    if (_busy.contains(r.id)) return;
    final grams = await _pickWeightDialog(tr('Khối lượng món đồ (cả hộp)'));
    if (grams == null || !mounted) return;
    await _run(
      r,
      () => ShippingService().createShipment(r.id, grams),
      tr('Đã tạo đơn GHN. Shipper sẽ đến lấy hàng tại địa chỉ cửa hàng.'),
    );
  });

  Future<int?> _pickWeightDialog(String title) {
    return showDialog<int>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(title),
        children: [
          for (final g in const [500, 1000, 2000, 5000, 10000, 20000])
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, g),
              child: Text(g < 1000 ? tr('Dưới {0}g', [g]) : tr('Khoảng {0} kg', [g ~/ 1000])),
            ),
        ],
      ),
    );
  }

  // Người thuê chuyển chiều trả của đơn Meetup sang GHN nếu bận
  Future<void> _switchReturnToGhn(Rental r) => _guard(() async {
    if (_busy.contains(r.id)) return;
    final ok = await confirmDialog(
      context,
      title: tr('Chuyển chiều trả sang GHN?'),
      message: tr(
        'Sau khi chuyển sang trả qua GHN, bạn cần chụp biên bản đóng gói (mục Biên bản) rồi bấm "Tạo vận đơn trả GHN". Phí ship chiều trả sẽ trừ vào tiền cọc khi tất toán.',
      ),
      confirmText: tr('Chuyển sang GHN'),
    );
    if (!ok || !mounted) return;
    await _run(
      r,
      () => ShippingService().switchReturnToGhn(r.id),
      tr('Đã chuyển chiều trả sang GHN. Hãy vào Biên bản chụp ảnh đóng gói trước khi tạo vận đơn trả.'),
    );
  });

  // Người thuê tạo vận đơn GHN chiều trả về
  Future<void> _createReturnShipment(Rental r) => _guard(() async {
    if (_busy.contains(r.id)) return;
    final grams = await _pickWeightDialog(tr('Khối lượng kiện hàng gửi trả'));
    if (grams == null || !mounted) return;
    await _run(
      r,
      () => ShippingService().createReturnShipment(r.id, grams),
      tr('Đã tạo vận đơn GHN chiều trả. Shipper sẽ đến lấy hàng; phí trả sẽ khấu trừ vào tiền cọc lúc tất toán.'),
    );
  });

  // Người thuê xin gia hạn thêm ngày thuê (tạm trừ phí gia hạn vào ví tạm giữ)
  Future<void> _requestExtension(Rental r) => _guard(() async {
    if (_busy.contains(r.id)) return;
    final first = r.endDate.add(const Duration(days: 1));
    final maxEnd = r.startDate.add(Duration(days: AppConfig.maxRentalDays - 1));
    if (first.isAfter(maxEnd)) {
      showSnack(context, tr('Đơn đã đạt giới hạn tối đa {0} ngày thuê', [AppConfig.maxRentalDays]), error: true);
      return;
    }
    final picked = await showDatePicker(
      context: context,
      initialDate: first,
      firstDate: first,
      lastDate: maxEnd,
      helpText: tr('Chọn ngày trả mới'),
    );
    if (picked == null || !mounted) return;
    final extraDays = picked.difference(r.endDate).inDays;
    final extraAmount = (extraDays * r.pricePerDay * (100 - r.discountPercent) / 100).round();
    final ok = await confirmDialog(
      context,
      title: tr('Xin gia hạn thêm {0} ngày?', [extraDays]),
      message: tr(
        'Ngày trả mới: {0}.\nHệ thống sẽ tạm giữ {1} từ ví của bạn trong Ví tạm giữ chờ chủ đồ duyệt. Nếu chủ đồ từ chối hoặc không duyệt kịp, tiền sẽ hoàn 100% về ví.',
        [fmtDate(picked), formatVnd(extraAmount)],
      ),
      confirmText: tr('Gửi yêu cầu gia hạn'),
    );
    if (!ok || !mounted) return;
    await _run(
      r,
      () => RentalService().requestExtension(r.id, picked),
      tr('Đã gửi yêu cầu gia hạn đến {0}. Chờ chủ đồ xác nhận.', [fmtDate(picked)]),
    );
  });

  // Chủ đồ báo chưa nhận lại được đồ → chuyển Disputed khóa cọc ngay
  Future<void> _reportNotReceived(Rental r) => _guard(() async {
    if (_busy.contains(r.id)) return;
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => _ReasonDialog(
        title: tr('Báo chưa nhận được đồ'),
        hint: tr('Ghi rõ tình huống (vd. người thuê chưa hẹn gặp giao lại đồ)...'),
        confirmText: tr('Báo cáo & Khóa cọc'),
      ),
    );
    if (reason == null || !mounted) return;
    await _run(
      r,
      () => RentalService().reportReturnNotReceived(r.id, reason: reason),
      tr('Đã báo cáo chưa nhận được đồ. Tiền cọc đã được khóa trong Ví tạm giữ chờ Admin xác minh.'),
    );
  });

  // Người thuê hủy đơn khi chủ đồ chậm giao quá 24h sau ngày bắt đầu thuê
  Future<void> _cancelOwnerDelayed(Rental r) => _guard(() async {
    if (_busy.contains(r.id)) return;
    final ok = await confirmDialog(
      context,
      title: tr('Hủy do chủ đồ chậm giao?'),
      message: tr(
        'Đã quá 24 giờ sau ngày bắt đầu thuê mà chủ đồ chưa giao hàng. Bạn sẽ được hoàn 100% ({0}) về ví ngay lập tức.',
        [formatVnd(r.amountToPay)],
      ),
      confirmText: tr('Hủy & Hoàn 100%'),
      danger: true,
    );
    if (!ok || !mounted) return;
    await _run(
      r,
      () => RentalService().cancelOwnerDelayed(r.id),
      tr('Đã hủy đơn do chủ đồ chậm giao và hoàn 100% về ví.'),
    );
  });

  // Người thuê từ chối nhận hàng (giao sai món / hư hỏng sẵn) → chuyển Disputed để Admin xác minh & hoàn 100%
  Future<void> _rejectPickup(Rental r) => _guard(() async {
    if (_busy.contains(r.id)) return;
    bool hasRenterReport = false;
    try {
      final reports = await ConditionReportService().getReports(r.id);
      hasRenterReport = reports.any((x) => x.reportType == 'RenterReceived');
    } catch (_) {}
    if (!mounted) return;

    final result = await showModalBottomSheet<(String, List<XFile>)>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.background,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => _EvidenceDisputeSheet(
        title: tr('Từ chối nhận hàng'),
        subtitle: hasRenterReport
            ? tr('Bạn đã chụp biên bản lúc nhận. Ghi rõ lý do giao sai món hoặc hư hỏng sẵn (có thể chụp thêm ảnh bằng Camera) để chuyển Admin xác minh và hoàn 100% tiền.')
            : tr('Chụp ít nhất 1 ảnh bằng chứng mở hộp bằng Camera và ghi rõ lý do giao sai món / hư hỏng sẵn. Tiền sẽ được giữ trong Ví tạm giữ chờ Admin xác minh hoàn 100%.'),
        hint: tr('Ví dụ: Mở hộp thấy sai model đăng thuê / màn hình bị nứt vỡ sẵn...'),
        confirmLabel: tr('Gửi từ chối nhận hàng'),
        requirePhoto: !hasRenterReport,
      ),
    );
    if (result == null || !mounted) return;
    final (reason, photos) = result;
    await _run(
      r,
      () => RentalService().rejectDelivery(r.id, reason: reason, images: photos),
      tr('Đã gửi từ chối nhận hàng. Đơn chuyển sang Tranh chấp để Admin xác minh và hoàn 100% nếu lỗi chủ đồ.'),
    );
  });

  // Người thuê báo lỗi ẩn trong khung giờ vàng (InspectionWindowHours giờ đầu kể từ lúc nhận đồ)
  Future<void> _reportHiddenDefect(Rental r) => _guard(() async {
    if (_busy.contains(r.id)) return;
    final result = await showModalBottomSheet<(String, List<XFile>)>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.background,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (_) => _EvidenceDisputeSheet(
        title: tr('Báo lỗi ẩn từ trước'),
        subtitle: tr(
          'Chụp bằng chứng trực tiếp bằng Camera (màn hình báo lỗi, pin sập nguồn, liệt nút...) và mô tả rõ lỗi bên trong. Đơn sẽ đóng băng giao dịch để bảo vệ bạn khỏi bị vu khống lúc trả đồ.',
        ),
        hint: tr('Ví dụ: Dùng thử 30 phút máy tự sập nguồn do chai pin, nút chụp bị liệt...'),
        confirmLabel: tr('Gửi báo lỗi ẩn'),
        requirePhoto: true,
      ),
    );
    if (result == null || !mounted) return;
    final (reason, photos) = result;
    await _run(
      r,
      () => RentalService().reportHiddenDefect(r.id, reason: reason, images: photos),
      tr('Đã ghi nhận báo lỗi ẩn trong khung giờ vàng và đóng băng giao dịch chờ Quản trị viên phân xử.'),
    );
  });

  @override
  Widget build(BuildContext context) {
    final r = _rental;
    final isOwner = widget.isOwner;
    final hint = _hint(r, isOwner);
    final all = _actions(r, isOwner);
    final rows = all.whereType<ActionRow>().toList();
    final buttons = all.where((b) => b is! ActionRow).toList();
    return Scaffold(
      appBar: RcAppBar(
        title: Text(tr('Đơn #{0}', [r.id])),
        actions: [
          IconButton(
            tooltip: tr('Nhắn tin trao đổi'),
            icon: const Icon(Icons.chat_bubble_outline_rounded, color: AppColors.primary),
            onPressed: () => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => RentalChatScreen(rental: r, isOwner: isOwner))),
          ),
          IconButton(
            tooltip: tr('Quy định cho thuê'),
            icon: const Icon(Icons.gavel_rounded, color: AppColors.primary),
            onPressed: () => showRentalPolicySheet(context, initialTab: isOwner ? 0 : 1),
          ),
        ],
      ),
      body: RefreshIndicator(
        color: AppColors.primary,
        onRefresh: _reload,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(pagePadding, 12, pagePadding, 24),
          children: [
            _itemCard(r, isOwner),
            if (r.status == 'Overdue') ...[
              const SizedBox(height: 12),
              _overdueBanner(r),
            ],
            if (r.hasPendingExtension) ...[
              const SizedBox(height: 12),
              _pendingExtensionCard(r, isOwner),
            ],
            if (isOwner && r.status == 'Returned' && r.ownerConfirmedReturnAt == null) ...[
              const SizedBox(height: 12),
              _ownerReturnConfirmCard(r),
            ],
            if (!isOwner && r.inInspectionWindow) ...[
              const SizedBox(height: 12),
              _inspectionWindowCard(r),
            ],
            if (hint != null) ...[
              const SizedBox(height: 12),
              _section(tr('Bước tiếp theo'), [NoticeBox(hint, color: statusColor(r.status))]),
            ],
            const SizedBox(height: 12),
            _contactSafetySection(r, isOwner),
            const SizedBox(height: 12),
            _section(tr('Tiến trình'), [_timeline(r)]),
            const SizedBox(height: 12),
            _section(tr('Thời gian thuê'), [
              Row(
                children: [
                  Expanded(child: _dateBox(tr('Ngày nhận'), r.startDate)),
                  const SizedBox(width: 10),
                  Expanded(child: _dateBox(tr('Ngày trả'), r.endDate)),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                [
                  tr('{0} ngày', [r.days]),
                  r.isShipping ? tr('Giao đi: GHN') : tr('Giao đi: Gặp trực tiếp'),
                  r.isReturnShipping ? tr('Trả về: GHN') : tr('Trả về: Gặp trực tiếp'),
                  if (r.shiftedDays > 0) tr('Hạn trả đã lùi {0} ngày', [r.shiftedDays]),
                ].join(' · '),
                style: kBody12Hint,
              ),
            ]),
            const SizedBox(height: 12),
            _section(tr('Chi tiết giá'), [
              InfoRow(tr('Giá thuê / ngày'), formatVnd(r.pricePerDay)),
              InfoRow(
                tr('Tiền thuê ({0} ngày)', [r.days]),
                formatVnd(r.totalPrice + r.discountAmount + r.lateDeliveryRefund),
              ),
              if (r.discountAmount > 0)
                InfoRow(tr('Ưu đãi thuê dài ngày (-{0}%)', [r.discountPercent]), '-${formatVnd(r.discountAmount)}'),
              InfoRow(tr('Tiền cọc (được hoàn lại)'), formatVnd(r.depositAmount)),
              if ((r.shippingFee ?? 0) > 0) InfoRow(tr('Phí ship GHN chiều đi'), formatVnd(r.shippingFee!)),
              if ((r.returnShippingFee ?? 0) > 0)
                InfoRow(tr('Phí ship GHN chiều trả (trừ cọc)'), formatVnd(r.returnShippingFee!), valueColor: AppColors.warning),
              if (r.pendingExtensionAmount > 0)
                InfoRow(tr('Phí gia hạn đang tạm giữ'), formatVnd(r.pendingExtensionAmount), valueColor: AppColors.primary),
              if (r.lateDeliveryRefund > 0) InfoRow(tr('Hoàn vì đồ đến trễ'), '-${formatVnd(r.lateDeliveryRefund)}'),
              if (r.earlyReturnRefund > 0)
                InfoRow(tr('Hoàn tiền trả sớm'), '+${formatVnd(r.earlyReturnRefund)}', valueColor: AppColors.success),
              if (r.lateFee > 0)
                InfoRow(tr('Phí trả trễ ({0} ngày)', [r.lateDays]), formatVnd(r.lateFee), valueColor: AppColors.error),
              if (r.damageAmount > 0)
                InfoRow(tr('Trừ cọc bồi thường'), formatVnd(r.damageAmount), valueColor: AppColors.error),
              if (r.exceedDepositPenalty > 0)
                InfoRow(tr('Nợ phạt vượt cọc'), formatVnd(r.exceedDepositPenalty), valueColor: AppColors.error),
              if (isOwner) InfoRow(tr('Phí nền tảng'), '${r.feeText}%'),
              const Divider(height: 18),
              InfoRow(
                isOwner ? tr('Tổng tiền thuê') : tr('Tổng thanh toán'),
                formatVnd(isOwner ? r.totalPrice : r.amountToPay),
                bold: true,
              ),
            ]),
            if ((r.requestNote ?? '').isNotEmpty) ...[
              const SizedBox(height: 12),
              _section(tr('Lời nhắn của người thuê'), [
                Text(r.requestNote!, style: kText(14, FontWeight.w300, lh: 21)),
              ]),
            ],
            if (r.damageAmount > 0 || (r.disputeReason ?? '').isNotEmpty || r.disputeEvidenceUrls.isNotEmpty) ...[
              const SizedBox(height: 12),
              _section(tr('Tranh chấp & Bồi thường'), [
                if (r.disputeTypeLabel != null) ...[
                  Align(
                    alignment: Alignment.centerLeft,
                    child: StatusBadge(r.disputeTypeLabel!, AppColors.error),
                  ),
                  const SizedBox(height: 8),
                ],
                if (r.hiddenDefectReportedAt != null) ...[
                  Text(
                    tr('Thời điểm báo lỗi ẩn: {0}', [fmtDateTime(r.hiddenDefectReportedAt!)]),
                    style: kText(13, FontWeight.w600, color: AppColors.error),
                  ),
                  const SizedBox(height: 6),
                ],
                if ((r.damageNote ?? '').isNotEmpty)
                  Text(tr('Lý do trừ cọc: {0}', [r.damageNote]), style: kText(14, FontWeight.w400, lh: 21)),
                if ((r.disputeReason ?? '').isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(tr('Khiếu nại: {0}', [r.disputeReason]), style: kText(14, FontWeight.w400, lh: 21)),
                ],
                if ((r.resolutionNote ?? '').isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(tr('Kết luận: {0}', [r.resolutionNote]), style: kText(14, FontWeight.w600, lh: 21)),
                ],
                if (r.disputeEvidenceUrls.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 82,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: r.disputeEvidenceUrls.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (context, i) {
                        final fullUrl = imageFullUrl(r.disputeEvidenceUrls[i]);
                        return GestureDetector(
                          onTap: () => showImageViewer(context, fullUrl),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: Image.network(
                              fullUrl,
                              width: 82,
                              height: 82,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => Container(
                                width: 82,
                                height: 82,
                                color: AppColors.surface,
                                child: const Icon(Icons.broken_image_outlined, color: AppColors.muted),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ]),
            ],
            if (rows.isNotEmpty) ...[
              const SizedBox(height: 12),
              RcMenuGroup(
                label: tr('Biên bản và giao nhận'),
                children: [for (final a in rows) RcMenuItem(icon: a.icon, title: a.label, onTap: a.onTap)],
              ),
            ],
            const SizedBox(height: 12),
            RentalPolicyBannerButton(initialTab: isOwner ? 0 : 1),
          ],
        ),
      ),
      bottomNavigationBar: buttons.isEmpty
          ? null
          : Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                border: Border(top: BorderSide(color: AppColors.border)),
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(pagePadding, 12, pagePadding, 12),
                  child: Row(
                    children: [
                      for (var i = 0; i < buttons.length; i++) ...[
                        if (i > 0) const SizedBox(width: 10),
                        Expanded(child: buttons[i]),
                      ],
                    ],
                  ),
                ),
              ),
            ),
    );
  }

  // Cảnh báo đơn quá hạn trả đồ + công thức tính phí phạt 150%/ngày
  Widget _overdueBanner(Rental r) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.error.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.error.withValues(alpha: 0.4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.warning_amber_rounded, color: AppColors.error, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tr('Đơn thuê đã quá hạn trả đồ!'), style: kText(14, FontWeight.w700, color: AppColors.error)),
                const SizedBox(height: 4),
                Text(
                  tr('Hạn trả là {0}. Phí phạt trả trễ là {1}% giá thuê/ngày (khấu trừ vào cọc khi tất toán). Với trả GHN, ngày trễ dừng tính ngay khi shipper lấy hàng.', [
                    fmtDate(r.endDate),
                    AppConfig.lateFeePercent,
                  ]),
                  style: kText(12.5, FontWeight.w400, color: AppColors.ink, lh: 18),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // Thẻ yêu cầu gia hạn đang chờ chủ đồ duyệt
  Widget _pendingExtensionCard(Rental r, bool isOwner) {
    final busy = _busy.contains(r.id);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.accentSoft,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.accent.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.event_repeat_rounded, color: AppColors.primary, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  tr('Yêu cầu gia hạn đến {0}', [fmtDate(r.pendingExtensionEndDate!)]),
                  style: kText(14, FontWeight.w600, color: AppColors.primary),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            isOwner
                ? tr('Người thuê đã tạm giữ thêm {0} trong ví để gia hạn đến {1}. Bạn có đồng ý gia hạn không?', [
                    formatVnd(r.pendingExtensionAmount),
                    fmtDate(r.pendingExtensionEndDate!),
                  ])
                : tr('Đã tạm giữ {0} trong ví chờ chủ đồ duyệt gia hạn đến {1}.', [
                    formatVnd(r.pendingExtensionAmount),
                    fmtDate(r.pendingExtensionEndDate!),
                  ]),
            style: kText(12.5, FontWeight.w400, color: AppColors.ink, lh: 18),
          ),
          const SizedBox(height: 12),
          if (isOwner)
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: busy
                        ? null
                        : () => _run(
                            r,
                            () => RentalService().rejectExtension(r.id),
                            tr('Đã từ chối gia hạn và hoàn tiền cho người thuê.'),
                          ),
                    child: Text(tr('Từ chối')),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    onPressed: busy
                        ? null
                        : () => _run(
                            r,
                            () => RentalService().approveExtension(r.id),
                            tr('Đã đồng ý gia hạn thuê.'),
                          ),
                    child: Text(tr('Đồng ý gia hạn')),
                  ),
                ),
              ],
            )
          else
            OutlinedButton(
              onPressed: busy
                  ? null
                  : () => _run(
                      r,
                      () => RentalService().rejectExtension(r.id),
                      tr('Đã hủy yêu cầu gia hạn và hoàn 100% tiền về ví.'),
                    ),
              child: Text(tr('Hủy yêu cầu gia hạn')),
            ),
        ],
      ),
    );
  }

  // Chống bấm "Đã trả đồ" khống: chủ đồ xác nhận đã cầm lại hàng hoặc báo chưa nhận được đồ!
  Widget _ownerReturnConfirmCard(Rental r) {
    final busy = _busy.contains(r.id);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.inventory_outlined, color: AppColors.warning, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  tr('Bạn đã nhận lại món đồ chưa?'),
                  style: kText(14, FontWeight.w600, color: AppColors.ink),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            r.isReturnShipping
                ? tr('Người thuê đã tạo vận đơn trả GHN. Bấm xác nhận khi kiện hàng đã tới tay bạn, hoặc báo cáo nếu có sự cố.')
                : tr('Người thuê vừa báo đã bàn giao trả đồ trực tiếp. Hãy xác nhận nếu đã nhận lại đồ, hoặc bấm "Chưa nhận được đồ!" để khóa cọc ngay.'),
            style: kText(12.5, FontWeight.w400, color: AppColors.ink, lh: 18),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: busy ? null : () => _reportNotReceived(r),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.error,
                    side: BorderSide(color: AppColors.error.withValues(alpha: 0.55)),
                  ),
                  child: Text(tr('Chưa nhận được đồ!')),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  onPressed: busy
                      ? null
                      : () => _run(
                          r,
                          () => RentalService().confirmReturnReceived(r.id),
                          tr('Đã xác nhận nhận lại đồ. Tiếp theo hãy lập biên bản nhận lại rồi bấm Hoàn tất.'),
                        ),
                  child: Text(tr('Đã nhận lại đồ')),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // Khung giờ vàng kiểm tra lỗi ẩn bên trong (InspectionWindowHours giờ đầu sau khi nhận đồ)
  Widget _inspectionWindowCard(Rental r) {
    final rem = r.inspectionRemaining;
    final hours = rem.inHours;
    final mins = rem.inMinutes.remainder(60);
    final timeLeftText = hours > 0 ? tr('Còn {0} giờ {1} phút', [hours, mins]) : tr('Còn {0} phút', [mins < 1 ? 1 : mins]);
    final busy = _busy.contains(r.id);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: AppColors.warning.withValues(alpha: 0.16),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.timer_outlined, size: 19, color: AppColors.warning),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr('Bạn có {0} giờ đầu để kiểm tra chức năng bên trong', [AppConfig.inspectionWindowHours]),
                      style: kText(13.5, FontWeight.w600, color: AppColors.ink),
                    ),
                    const SizedBox(height: 2),
                    Text(timeLeftText, style: kText(12.5, FontWeight.w700, color: AppColors.warning)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            tr('Hãy kiểm tra kỹ pin, màn hình, nút bấm và các chức năng bên trong. Nếu phát hiện lỗi có sẵn, hãy báo ngay trong khung giờ này để đóng băng giao dịch.'),
            style: kText(12.5, FontWeight.w400, color: AppColors.ink, lh: 18),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: busy ? null : () => _reportHiddenDefect(r),
            icon: const Icon(Icons.report_problem_outlined, size: 18, color: AppColors.error),
            label: Text(tr('Báo lỗi ẩn từ trước'), style: kText(13.5, FontWeight.w600, color: AppColors.error)),
            style: OutlinedButton.styleFrom(
              side: BorderSide(color: AppColors.error.withValues(alpha: 0.55)),
              foregroundColor: AppColors.error,
            ),
          ),
        ],
      ),
    );
  }

  // Khối liên hệ & chống giao dịch ngoài luồng: ẩn SĐT trước khi thanh toán vào Ví tạm giữ.
  Widget _contactSafetySection(Rental r, bool isOwner) {
    final otherRole = isOwner ? tr('Người thuê') : tr('Chủ đồ');
    final otherName = isOwner ? r.renterName : r.ownerName;
    final phone = isOwner ? r.renterPhone : r.ownerPhone;
    final isLockedStage = r.status == 'Pending' || r.status == 'Approved';
    final isClosed = r.status == 'Cancelled' || r.status == 'Rejected';

    return _section(tr('Liên hệ & An toàn giao dịch'), [
      Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: const BoxDecoration(
              color: AppColors.accentSoft,
              shape: BoxShape.circle,
            ),
            child: Icon(
              isLockedStage ? Icons.lock_outline_rounded : Icons.phone_in_talk_outlined,
              size: 19,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('$otherRole · $otherName', style: kText(14, FontWeight.w600)),
                const SizedBox(height: 2),
                Text(
                  isLockedStage
                      ? tr('SĐT tạm ẩn cho đến khi thanh toán')
                      : (phone != null && phone.isNotEmpty ? phone : tr('Chưa cập nhật số điện thoại')),
                  style: kText(
                    13,
                    isLockedStage ? FontWeight.w400 : FontWeight.w600,
                    color: isLockedStage ? AppColors.muted : AppColors.primary,
                  ),
                ),
              ],
            ),
          ),
          if (!isLockedStage && !isClosed && phone != null && phone.isNotEmpty)
            TextButton.icon(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: phone));
                showSnack(context, tr('Đã sao chép số điện thoại'));
              },
              icon: const Icon(Icons.copy_rounded, size: 16),
              label: Text(tr('Sao chép')),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.primary,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              ),
            ),
        ],
      ),
      const SizedBox(height: 10),
      OutlinedButton.icon(
        onPressed: () => Navigator.of(
          context,
        ).push(MaterialPageRoute(builder: (_) => RentalChatScreen(rental: r, isOwner: isOwner))),
        icon: const Icon(Icons.chat_bubble_outline_rounded, size: 18),
        label: Text(tr('Nhắn tin trao đổi')),
      ),
      const SizedBox(height: 10),
      NoticeBox(
        isLockedStage
            ? tr('SĐT của hai bên được ẩn để chống giao dịch ngoài luồng và tự mở khóa sau khi thanh toán vào Ví tạm giữ RentMate.')
            : tr('An toàn giao dịch: Tuyệt đối không chuyển tiền mặt hoặc giao dịch ngoài RentMate để luôn được bảo vệ tiền cọc.'),
        color: isLockedStage ? AppColors.primary : AppColors.warning,
      ),
    ]);
  }

  // Khối trắng bo 20 chuẩn Selmate
  Widget _section(String label, List<Widget> children) {
    return RcCard(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(label, style: kText(13.5, FontWeight.w600, color: AppColors.ink)),
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    );
  }

  // Món đồ: nhãn trạng thái, ảnh lớn ở giữa, tên, người còn lại của đơn
  Widget _itemCard(Rental r, bool isOwner) {
    return RcCard(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              StatusBadge(rentalStatusLabels[r.status] ?? r.status, statusColor(r.status)),
              const Spacer(),
              Text(fmtDateTime(r.requestedAt), style: kSub12),
            ],
          ),
          const SizedBox(height: 12),
          Center(
            child: ItemThumb(
              categoryName: r.categoryName,
              imageUrl: r.itemImageUrl,
              size: 210,
              height: 170,
              radius: 12,
            ),
          ),
          const SizedBox(height: 12),
          Text(r.itemName, textAlign: TextAlign.center, style: kHead(18, weight: FontWeight.w500, lh: 24)),
          const SizedBox(height: 4),
          Text(
            isOwner ? tr('Người thuê: {0}', [r.renterName]) : tr('Chủ đồ: {0}', [r.ownerName]),
            textAlign: TextAlign.center,
            style: kText(13, FontWeight.w400, color: AppColors.muted),
          ),
          if ((r.cancelReason ?? '').isNotEmpty && ['Cancelled', 'Rejected'].contains(r.status)) ...[
            const SizedBox(height: 10),
            NoticeBox(tr('Lý do: {0}', [r.cancelReason]), color: AppColors.error),
          ],
        ],
      ),
    );
  }

  // Ô ngày nền nhạt bo 14 đồng bộ Selmate
  Widget _dateBox(String label, DateTime date) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 10, 11),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: kSub12),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(child: Text(fmtDate(date), style: kText(14.5, FontWeight.w600))),
              const Icon(Icons.calendar_today_outlined, size: 16, color: AppColors.primary),
            ],
          ),
        ],
      ),
    );
  }

  // Dòng tiến trình chuẩn Selmate: tích tròn xanh lá mạ #8AC926 cho bước đã qua
  Widget _timeline(Rental r) {
    final closed = ['Cancelled', 'Rejected'].contains(r.status);
    final stage = switch (r.status) {
      'Pending' => 1,
      'Approved' => 2,
      'WaitingForPickup' => 3,
      'Rented' || 'Overdue' => 4,
      'Returned' || 'DamageClaimed' || 'Disputed' => 5,
      'Completed' => 6,
      _ => 1,
    };
    final steps = closed
        ? [(tr('Gửi yêu cầu'), r.requestedAt), (rentalStatusLabels[r.status] ?? r.status, null)]
        : [
            (tr('Gửi yêu cầu'), r.requestedAt),
            (tr('Chủ đồ duyệt'), r.approvedAt),
            (tr('Thanh toán'), null),
            (tr('Nhận đồ'), r.receivedAt),
            (tr('Trả đồ'), r.returnedAt),
            (tr('Hoàn tất'), null),
          ];
    final doneCount = closed ? steps.length : stage;
    return Column(
      children: [
        for (var i = 0; i < steps.length; i++)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 24,
                  child: Column(
                    children: [
                      Container(
                        width: 22,
                        height: 22,
                        margin: const EdgeInsets.only(top: 1),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: i < doneCount
                              ? (closed && i == steps.length - 1 ? AppColors.error : AppColors.accent)
                              : Colors.white,
                          border: Border.all(
                            color: i < doneCount ? Colors.transparent : AppColors.border,
                            width: 1.8,
                          ),
                        ),
                        child: i < doneCount
                            ? Icon(
                                closed && i == steps.length - 1 ? Icons.close_rounded : Icons.check_rounded,
                                size: 14,
                                color: Colors.white,
                              )
                            : null,
                      ),
                      if (i < steps.length - 1)
                        Expanded(
                          child: Container(
                            width: 2,
                            color: i < doneCount - 1
                                ? (closed ? AppColors.error.withValues(alpha: 0.4) : AppColors.accent)
                                : AppColors.border,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(bottom: i < steps.length - 1 ? 16 : 0),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            steps[i].$1,
                            style: kText(
                              14,
                              i < doneCount ? FontWeight.w500 : FontWeight.w400,
                              color: i < doneCount ? AppColors.ink : AppColors.muted,
                            ),
                          ),
                        ),
                        if (steps[i].$2 != null) Text(fmtDateTime(steps[i].$2!), style: kSub12),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  // Câu hướng dẫn bước tiếp theo, theo luồng trong RentalService.cs.
  String? _hint(Rental r, bool isOwner) {
    if (isOwner) {
      return switch (r.status) {
        'Pending' => tr('Có người muốn thuê. Duyệt hoặc từ chối yêu cầu.'),
        'Approved' =>
          r.ownerCanCancel
              ? tr('Người thuê chưa thanh toán sau {0} giờ. Bạn có thể hủy đơn.', [AppConfig.paymentTimeoutHours])
              : r.isShipping
              ? tr('Chờ người thuê thanh toán (trong {0} giờ). Bạn có thể chụp biên bản lúc giao GHN trước.', [
                  AppConfig.paymentTimeoutHours,
                ])
              : tr('Chờ người thuê thanh toán (trong {0} giờ).', [AppConfig.paymentTimeoutHours]),
        'WaitingForPickup' =>
          !r.isShipping
              ? tr('Người thuê đã thanh toán. Hẹn gặp giao đồ trực tiếp; người thuê sẽ chụp ảnh biên bản lúc nhận rồi bấm "Đã nhận đồ".')
              : r.shippingOrderCode == null
              ? tr('Người thuê đã thanh toán. Chụp ảnh biên bản lúc giao, đóng gói rồi bấm "Gửi hàng GHN".')
              : tr('Đã gửi GHN (mã {0}). Chờ người thuê nhận hàng.', [r.shippingOrderCode]),
        'Rented' => tr('Đang cho thuê, hạn trả {0}.{1}', [
          fmtDate(r.endDate),
          r.shiftedDays > 0 ? tr(' Hạn trả đã lùi {0} ngày vì đồ đến tay trễ.', [r.shiftedDays]) : '',
        ]),
        'Overdue' => tr('Đơn đã quá hạn trả ({0}). Phí trả trễ {1}%/ngày sẽ tự tính khi tất toán.', [
          fmtDate(r.endDate),
          AppConfig.lateFeePercent,
        ]),
        'Cancelled' => r.cancelReason == null ? null : tr('Đơn đã hủy. Lý do: {0}', [r.cancelReason]),
        'Returned' => tr(
          'Người thuê đã trả đồ. Trong {0} ngày, chụp ảnh lập biên bản nhận lại (AI so sánh với lúc giao) rồi bấm "Hoàn tất".',
          [AppConfig.ownerInspectionDays],
        ),
        'DamageClaimed' =>
          r.ownerCanFinalizeDamage
              ? tr('Người thuê không phản hồi sau {0} ngày. Bạn có thể chốt mức bồi thường.', [
                  AppConfig.renterResponseDays,
                ])
              : tr('Chờ người thuê đồng ý hoặc khiếu nại mức bồi thường (tối đa {0} ngày).', [
                  AppConfig.renterResponseDays,
                ]),
        'Disputed' => tr('Người thuê khiếu nại: {0}. Quản trị viên đang phân xử.', [r.disputeReason ?? '']),
        'Completed' =>
          r.damageAmount > 0
              ? tr('Đã hoàn tất. Tiền thuê (trừ {2}% phí) và {0} bồi thường đã vào ví.{1}', [
                  formatVnd(r.damageAmount),
                  r.resolutionNote != null ? tr(' Kết luận: {0}', [r.resolutionNote]) : '',
                  r.feeText,
                ])
              : tr('Đã hoàn tất. Tiền thuê (trừ {0}% phí) đã vào ví của bạn.', [r.feeText]),
        _ => null,
      };
    }
    return switch (r.status) {
      'Pending' => tr('Đang chờ chủ đồ duyệt.'),
      'Approved' => tr('Chủ đồ đã duyệt! Thanh toán {0} trong {1} giờ để giữ đơn.', [
        formatVnd(r.amountToPay),
        AppConfig.paymentTimeoutHours,
      ]),
      'WaitingForPickup' => tr(
        '{0}Khi nhận: vào "Biên bản" chụp ảnh trực tiếp bằng Camera, đúng đồ thì bấm "Đã nhận đồ"; giao sai hoặc hư hỏng sẵn thì bấm "Từ chối nhận hàng" để Admin xác minh hoàn 100%.',
        [
          r.isShipping
              ? (r.shippingOrderCode == null
                    ? tr('Chờ chủ đồ gửi hàng GHN. ')
                    : tr('Đang giao (mã {0}). ', [r.shippingOrderCode]))
              : tr('Hẹn gặp chủ đồ để nhận đồ. '),
        ],
      ),
      'Rented' => tr(
        r.isReturnShipping
            ? 'Bạn đang thuê, hạn trả {0}. Khi gửi trả GHN, vào "Biên bản" chụp ảnh đóng gói trả trước rồi bấm "Tạo vận đơn trả GHN".{1}{2}'
            : 'Bạn đang thuê, hạn trả {0}. Bạn có thể gia hạn trước hạn hoặc trả sớm (hoàn {3}% tiền ngày chưa dùng).{1}{2}',
        [
          fmtDate(r.endDate),
          r.shiftedDays > 0 ? tr(' Hạn trả đã lùi {0} ngày vì đồ đến tay trễ.', [r.shiftedDays]) : '',
          r.lateDeliveryRefund > 0 ? tr(' Đã hoàn {0} tiền thuê vì đồ đến trễ.', [formatVnd(r.lateDeliveryRefund)]) : '',
          AppConfig.earlyReturnRefundPercent,
        ],
      ),
      'Overdue' => tr(
        r.isReturnShipping
            ? 'Đơn đã quá hạn trả ({0}). Hãy chụp biên bản đóng gói và bấm "Tạo vận đơn trả GHN" ngay để dừng tính phí trễ.'
            : 'Đơn đã quá hạn trả ({0}). Hãy bàn giao trả đồ ngay để dừng tính phí phạt {1}%/ngày.',
        [fmtDate(r.endDate), AppConfig.lateFeePercent],
      ),
      'Cancelled' => r.cancelReason == null ? null : tr('Đơn đã hủy. Lý do: {0}', [r.cancelReason]),
      'Returned' =>
        r.isReturnShipping && r.returnDeliveredAt == null && r.ownerConfirmedReturnAt == null
            ? tr('Đang chờ GHN giao kiện hàng trả tới tay chủ đồ. Đồng hồ kiểm tra {0} ngày sẽ bắt đầu khi giao thành công.', [
                AppConfig.ownerInspectionDays,
              ])
            : r.renterCanForceComplete
            ? (!r.isReturnShipping && r.ownerConfirmedReturnAt == null
                  ? tr('Chủ đồ chưa xác nhận nhận lại đồ sau {0} ngày. Bấm "Yêu cầu Admin xác minh" để được hỗ trợ an toàn.', [
                      AppConfig.ownerInspectionDays,
                    ])
                  : tr('Chủ đồ chưa kiểm tra sau {0} ngày. Bạn có thể tự hoàn tất để nhận lại đủ cọc.', [
                      AppConfig.ownerInspectionDays,
                    ]))
            : tr('Chờ chủ đồ xác nhận & kiểm tra (tối đa {0} ngày). Tiền cọc sẽ hoàn vào ví khi đơn hoàn tất.', [
                AppConfig.ownerInspectionDays,
              ]),
      'DamageClaimed' => tr(
        'Chủ đồ đề nghị trừ {0} tiền cọc. Xem ảnh biên bản rồi đồng ý hoặc khiếu nại trong {1} ngày.',
        [formatVnd(r.damageAmount), AppConfig.renterResponseDays],
      ),
      'Disputed' => tr('Bạn đã khiếu nại. Quản trị viên đang xem ảnh biên bản để phân xử.'),
      'Completed' =>
        r.damageAmount > 0
            ? tr('Đã hoàn tất. Trừ {0} bồi thường, hoàn {1} cọc vào ví.{2}', [
                formatVnd(r.damageAmount),
                formatVnd(r.depositAmount - r.damageAmount),
                r.resolutionNote != null ? tr(' Kết luận: {0}', [r.resolutionNote]) : '',
              ])
            : tr('Đã hoàn tất. Tiền cọc {0} đã hoàn vào ví.', [formatVnd(r.depositAmount)]),
      _ => null,
    };
  }

  // Ai được bấm nút nào: theo kiểm tra quyền trong RentalService.cs.
  List<Widget> _actions(Rental r, bool isOwner) {
    final busy = _busy.contains(r.id);
    final s = r.status;
    void Function()? guard(void Function() f) => busy ? null : f;

    final buttons = <Widget>[
      // Biên bản có từ lúc duyệt trở đi; chủ đồ lập, người thuê xem.
      if (!['Pending', 'Rejected', 'Cancelled'].contains(s))
        ActionRow(
          icon: Icons.fact_check_outlined,
          label: tr('Biên bản'),
          onTap: guard(() async {
            final created = await Navigator.of(context).push<bool>(
              MaterialPageRoute(
                builder: (_) => ConditionReportScreen(rental: r, isOwner: isOwner),
              ),
            );
            if (created == true) await _reload();
          }),
        ),
      if (['WaitingForPickup', 'Rented', 'Overdue', 'Returned', 'DamageClaimed', 'Disputed', 'Completed'].contains(s))
        ActionRow(
          icon: r.isShipping || r.isReturnShipping ? Icons.local_shipping_outlined : Icons.timeline,
          label: tr('Giao nhận'),
          onTap: guard(() => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ShippingScreen(rental: r)))),
        ),
      if (!isOwner && s == 'Rented' && !r.hasPendingExtension)
        ActionRow(
          icon: Icons.event_repeat_rounded,
          label: tr('Gia hạn thuê'),
          onTap: guard(() => _requestExtension(r)),
        ),
      if (!isOwner && (s == 'Rented' || s == 'Overdue') && !r.isReturnShipping && _shippingEnabled)
        ActionRow(
          icon: Icons.local_shipping_outlined,
          label: tr('Chuyển chiều trả sang GHN'),
          onTap: guard(() => _switchReturnToGhn(r)),
        ),
      if (!isOwner && r.canCancelOwnerDelayed)
        ActionRow(
          icon: Icons.cancel_schedule_send_outlined,
          label: tr('Hủy do chủ đồ chậm giao'),
          onTap: guard(() => _cancelOwnerDelayed(r)),
        ),

      // ===== Người thuê =====
      if (!isOwner && s == 'WaitingForPickup')
        OutlinedButton(onPressed: guard(() => _rejectPickup(r)), child: Text(tr('Từ chối nhận hàng'))),
      if (!isOwner && ['Pending', 'Approved'].contains(s))
        OutlinedButton(
          onPressed: guard(
            () => _confirmAndAct(
              r,
              'cancel',
              tr('Đã hủy đơn'),
              title: tr('Hủy đơn #{0}?', [r.id]),
              message: s == 'WaitingForPickup'
                  ? tr('Bạn đã thanh toán, {0} sẽ được hoàn 100% vào ví.', [formatVnd(r.amountToPay)])
                  : tr('Yêu cầu thuê sẽ bị hủy.'),
              confirmText: tr('Hủy đơn'),
              danger: true,
            ),
          ),
          child: Text(tr('Hủy đơn')),
        ),
      if (!isOwner && s == 'Approved') FilledButton(onPressed: guard(() => _pay(r)), child: Text(tr('Thanh toán'))),
      if (!isOwner && s == 'WaitingForPickup')
        FilledButton(
          onPressed: guard(
            () => _confirmAndAct(
              r,
              'pickup',
              tr('Đã xác nhận nhận đồ. Nhớ trả đúng hạn.'),
              title: tr('Bạn đã nhận đồ?'),
              message: tr(
                'Chỉ bấm khi đã cầm đồ trên tay và thấy đúng như ảnh biên bản lúc giao. Không đúng thì đừng nhận, có thể hủy đơn để được hoàn tiền.',
              ),
              confirmText: tr('Đã nhận đồ'),
            ),
          ),
          child: Text(tr('Đã nhận đồ')),
        ),
      if (!isOwner && r.renterCanForceComplete)
        FilledButton(
          onPressed: guard(
            () => _run(
              r,
              () => RentalService().complete(r.id),
              !r.isReturnShipping && r.ownerConfirmedReturnAt == null
                  ? tr('Đã chuyển sang Tranh chấp để Quản trị viên xác minh an toàn.')
                  : tr('Đơn đã hoàn tất, tiền cọc đã hoàn vào ví.'),
            ),
          ),
          child: Text(
            !r.isReturnShipping && r.ownerConfirmedReturnAt == null
                ? tr('Yêu cầu Admin xác minh')
                : tr('Tự hoàn tất'),
          ),
        ),
      if (!isOwner && s == 'DamageClaimed') ...[
        OutlinedButton(onPressed: guard(() => _dispute(r)), child: Text(tr('Khiếu nại'))),
        FilledButton(
          onPressed: guard(
            () => _confirmAndAct(
              r,
              'accept-damage',
              tr('Đã đồng ý. Phần cọc còn lại đã hoàn vào ví.'),
              title: tr('Đồng ý trừ {0}?', [formatVnd(r.damageAmount)]),
              message: tr('Bạn nhận lại {0} tiền cọc. Không hoàn tác được.', [
                formatVnd(r.depositAmount - r.damageAmount),
              ]),
              confirmText: tr('Đồng ý'),
            ),
          ),
          child: Text(tr('Đồng ý')),
        ),
      ],
      if (!isOwner && (s == 'Rented' || s == 'Overdue'))
        r.isReturnShipping
            ? FilledButton.icon(
                icon: const Icon(Icons.local_shipping_outlined, size: 18),
                onPressed: guard(() => _createReturnShipment(r)),
                label: Text(tr('Tạo vận đơn trả GHN')),
              )
            : FilledButton(
                onPressed: guard(
                  () => _confirmAndAct(
                    r,
                    'return',
                    tr('Đã báo trả đồ. Chờ chủ đồ xác nhận nhận lại.'),
                    title: tr('Bạn đã bàn giao trả đồ?'),
                    message: tr('Chỉ bấm khi đã bàn giao lại đồ trực tiếp cho chủ đồ.'),
                    confirmText: tr('Đã trả'),
                  ),
                ),
                child: Text(tr('Đã bàn giao trả đồ')),
              ),

      // ===== Chủ đồ =====
      if (isOwner && s == 'Pending') ...[
        OutlinedButton(
          onPressed: guard(
            () => _confirmAndAct(
              r,
              'reject',
              tr('Đã từ chối yêu cầu'),
              title: tr('Từ chối yêu cầu?'),
              message: tr('Người thuê sẽ thấy đơn bị từ chối.'),
              confirmText: tr('Từ chối'),
              danger: true,
            ),
          ),
          child: Text(tr('Từ chối')),
        ),
        FilledButton(
          onPressed: guard(() => _act(r, 'approve', tr('Đã duyệt. Chờ người thuê thanh toán.'))),
          child: Text(tr('Duyệt')),
        ),
      ],
      if (isOwner && r.ownerCanCancel)
        OutlinedButton(
          onPressed: guard(
            () => _confirmAndAct(
              r,
              'cancel',
              tr('Đã hủy đơn'),
              title: tr('Hủy đơn #{0}?', [r.id]),
              message: tr('Người thuê chưa thanh toán sau {0} giờ.', [AppConfig.paymentTimeoutHours]),
              confirmText: tr('Hủy đơn'),
              danger: true,
            ),
          ),
          child: Text(tr('Hủy đơn')),
        ),
      if (isOwner && s == 'Returned') FilledButton(onPressed: guard(() => _complete(r)), child: Text(tr('Hoàn tất'))),
      if (isOwner && s == 'WaitingForPickup' && r.isShipping && r.shippingOrderCode == null)
        FilledButton.icon(
          icon: const Icon(Icons.local_shipping_outlined, size: 18),
          onPressed: guard(() => _ship(r)),
          label: Text(tr('Gửi hàng GHN')),
        ),
      if (isOwner && r.ownerCanFinalizeDamage)
        FilledButton(
          onPressed: guard(
            () => _confirmAndAct(
              r,
              'complete',
              tr('Đã chốt bồi thường. Tiền đã vào ví.'),
              title: tr('Chốt bồi thường {0}?', [formatVnd(r.damageAmount)]),
              message: tr('Người thuê không phản hồi sau {0} ngày nên áp dụng mức bạn đã đề nghị.', [
                AppConfig.renterResponseDays,
              ]),
              confirmText: tr('Chốt'),
            ),
          ),
          child: Text(tr('Chốt bồi thường')),
        ),
    ];
    return buttons;
  }
}

/// Bảng hoàn tất đơn của chủ đồ. Tự giữ ô nhập để không bị hủy khi bảng đang đóng
/// (hủy sớm sẽ gây lỗi "dependents.isEmpty").
class _CompleteSheet extends StatefulWidget {
  final Rental rental;
  final ConditionReport report;
  const _CompleteSheet({required this.rental, required this.report});

  @override
  State<_CompleteSheet> createState() => _CompleteSheetState();
}

class _CompleteSheetState extends State<_CompleteSheet> {
  late final _amount = TextEditingController(text: moneyText(_suggested));
  late final _note = TextEditingController(text: _suggested > 0 ? widget.report.aiDamages.join('; ') : '');

  num get _suggested => widget.report.aiSuggestedDeduction ?? 0;

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.rental;
    return Padding(
      padding: EdgeInsets.fromLTRB(pagePadding, 0, pagePadding, MediaQuery.of(context).viewInsets.bottom + 16),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(child: Text(tr('Hoàn tất đơn #{0}', [r.id]), style: kText(20, FontWeight.w400))),
            const SizedBox(height: 16),
            if (widget.report.hasAi) ...[AiReviewBox(report: widget.report), const SizedBox(height: 12)],
            LabeledField(
              label: tr('Trừ cọc bồi thường'),
              child: TextField(
                controller: _amount,
                keyboardType: TextInputType.number,
                inputFormatters: [MoneyInputFormatter()],
                decoration: InputDecoration(
                  suffixText: tr('đ'),
                  helperText: tr('Từ 0 đến {0}. Nhập 0 nếu đồ không hư hỏng.', [formatVnd(r.depositAmount)]),
                ),
              ),
            ),
            const SizedBox(height: 16),
            LabeledField(
              label: tr('Lý do trừ cọc (bắt buộc nếu trừ)'),
              child: TextField(controller: _note, maxLines: 2),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: () => Navigator.pop(context, (parseMoney(_amount.text) ?? 0, _note.text.trim())),
              child: Text(tr('Xác nhận')),
            ),
          ],
        ),
      ),
    );
  }
}

/// Bottom sheet chuẩn Selmate để Từ chối nhận hàng hoặc Báo lỗi ẩn kèm ảnh chụp trực tiếp bằng Camera.
class _EvidenceDisputeSheet extends StatefulWidget {
  final String title;
  final String subtitle;
  final String hint;
  final String confirmLabel;
  final bool requirePhoto;

  const _EvidenceDisputeSheet({
    required this.title,
    required this.subtitle,
    required this.hint,
    required this.confirmLabel,
    required this.requirePhoto,
  });

  @override
  State<_EvidenceDisputeSheet> createState() => _EvidenceDisputeSheetState();
}

class _EvidenceDisputeSheetState extends State<_EvidenceDisputeSheet> {
  final _reason = TextEditingController();
  final _photos = <XFile>[];
  bool _submitting = false;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _capture() async {
    if (_photos.length >= 6) {
      showSnack(context, tr('Tối đa 6 ảnh bằng chứng'));
      return;
    }
    try {
      final file = await ImagePicker().pickImage(
        source: ImageSource.camera,
        maxWidth: 1200,
        maxHeight: 1200,
        imageQuality: 75,
      );
      if (file == null || !mounted) return;
      setState(() {
        _photos.add(file);
      });
    } catch (e) {
      if (mounted) showSnack(context, tr('Không mở được camera: {0}', [errorText(e)]), error: true);
    }
  }

  Future<void> _pickDemoGallery() async {
    if (!kDebugMode) return;
    if (_photos.length >= 6) {
      showSnack(context, tr('Tối đa 6 ảnh bằng chứng'));
      return;
    }
    try {
      final file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1200,
        maxHeight: 1200,
        imageQuality: 75,
      );
      if (file == null || !mounted) return;
      setState(() {
        _photos.add(file);
      });
    } catch (e) {
      if (mounted) showSnack(context, tr('Không mở được ảnh: {0}', [errorText(e)]), error: true);
    }
  }

  void _submit() {
    if (_submitting) return;
    final text = _reason.text.trim();
    if (text.isEmpty) {
      showSnack(context, tr('Vui lòng nhập lý do cụ thể'), error: true);
      return;
    }
    if (widget.requirePhoto && _photos.isEmpty) {
      showSnack(context, tr('Vui lòng chụp ít nhất 1 ảnh bằng chứng bằng Camera'), error: true);
      return;
    }
    _submitting = true;
    Navigator.of(context).pop((text, List<XFile>.from(_photos)));
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(pagePadding, 16, pagePadding, MediaQuery.of(context).viewInsets.bottom + 20),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            const SizedBox(height: 14),
            Text(widget.title, textAlign: TextAlign.center, style: kHead(18, weight: FontWeight.w600)),
            const SizedBox(height: 8),
            NoticeBox(widget.subtitle, color: AppColors.error),
            const SizedBox(height: 14),
            LabeledField(
              label: tr('Lý do / mô tả chi tiết'),
              child: TextField(
                controller: _reason,
                maxLines: 3,
                maxLength: 500,
                decoration: InputDecoration(hintText: widget.hint),
              ),
            ),
            const SizedBox(height: 12),
            SectionTitle(
              widget.requirePhoto ? tr('Ảnh bằng chứng Camera (bắt buộc)') : tr('Ảnh bằng chứng Camera (tùy chọn)'),
              actionText: '${_photos.length}/6',
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final f in _photos)
                  Stack(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Image.file(File(f.path), width: 82, height: 82, cacheWidth: 256, fit: BoxFit.cover),
                      ),
                      Positioned(
                        top: 3,
                        right: 3,
                        child: InkWell(
                          onTap: () => setState(() {
                            _photos.remove(f);
                          }),
                          child: const CircleAvatar(
                            radius: 11,
                            backgroundColor: Colors.black54,
                            child: Icon(Icons.close, size: 13, color: Colors.white),
                          ),
                        ),
                      ),
                    ],
                  ),
                if (_photos.length < 6)
                  SizedBox(
                    width: 82,
                    child: DashedBox(
                      height: 82,
                      onTap: _capture,
                      child: const Icon(Icons.camera_alt_outlined, color: AppColors.primary),
                    ),
                  ),
              ],
            ),
            if (kDebugMode && _photos.length < 6) ...[
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: _pickDemoGallery,
                icon: const Icon(Icons.photo_library_outlined, size: 18),
                label: Text(tr('[Test/Demo] Chọn ảnh có sẵn')),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.link,
                  side: const BorderSide(color: AppColors.border),
                ),
              ),
            ],
            const SizedBox(height: 18),
            FilledButton(
              onPressed: _submit,
              style: FilledButton.styleFrom(backgroundColor: AppColors.error),
              child: Text(widget.confirmLabel),
            ),
          ],
        ),
      ),
    );
  }
}

/// Hộp thoại nhập lý do (khiếu nại, từ chối nhận đồ).
class _ReasonDialog extends StatefulWidget {
  final String title;
  final String hint;
  final String confirmText;
  const _ReasonDialog({required this.title, required this.hint, required this.confirmText});

  @override
  State<_ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<_ReasonDialog> {
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _reason,
        maxLines: 3,
        maxLength: 500,
        autofocus: true,
        decoration: InputDecoration(hintText: widget.hint),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(tr('Đóng'))),
        FilledButton(onPressed: () => Navigator.pop(context, _reason.text.trim()), child: Text(widget.confirmText)),
      ],
    );
  }
}
