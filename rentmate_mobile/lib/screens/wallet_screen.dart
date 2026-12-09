import 'package:flutter/material.dart';

import '../services/account_service.dart';
import '../services/item_service.dart';
import '../services/wallet_service.dart';
import '../theme.dart';
import '../widgets/ui.dart';
import '../widgets/kit.dart';
import 'notifications_screen.dart';
import 'deposit_screen.dart';
import 'withdraw_screen.dart';
import 'main_shell.dart';
import '../l10n/l10n.dart';

/// Màn Ví RentMate bám sát từng chi tiết màn "Payment" của mẫu Carvo:
/// 2 nút tab cam/xám ("Ví RentMate" / "Lịch sử"), tiêu đề + liên kết cam "Nạp thêm",
/// thẻ Ví RentMate màu đen nhám ánh kính có chip và số dư thật động từ API,
/// dải 3 phương thức nhanh ("Nạp tiền", "Ngân hàng", "Rút tiền") và nút cam phía dưới.
class WalletScreen extends StatefulWidget {
  final bool standalone;
  const WalletScreen({super.key, this.standalone = false});

  @override
  State<WalletScreen> createState() => _WalletScreenState();
}

class _WalletScreenState extends State<WalletScreen> {
  late Future<(WalletSummary, List<WalletTransaction>, String)> _future = _load();
  int _tab = 0; // 0: Ví RentMate · 1: Lịch sử giao dịch
  bool _payingPenalty = false;

  Future<(WalletSummary, List<WalletTransaction>, String)> _load() async {
    final service = WalletService();
    final results = await Future.wait([
      service.getSummary(),
      service.getHistory(),
      AccountService().getProfile().then((p) => p.fullName).catchError((_) => 'RENTMATE USER'),
    ]);
    return (
      results[0] as WalletSummary,
      results[1] as List<WalletTransaction>,
      results[2] as String,
    );
  }

  Future<void> _reload() async {
    setState(() {
      _future = _load();
    });
    await _future;
  }

  Future<void> _open(Widget screen) async {
    final changed = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => screen));
    if (changed == true) await _reload();
  }

  Future<void> _payPenalty(WalletSummary wallet) async {
    if (wallet.availableBalance < wallet.unpaidPenaltyAmount) {
      final missing = wallet.unpaidPenaltyAmount - wallet.availableBalance;
      final goDeposit = await confirmDialog(
        context,
        title: tr('Số dư không đủ'),
        message: tr('Bạn cần nạp thêm ít nhất {0} để thanh toán khoản nợ bồi thường {1}.', [
          formatVnd(missing),
          formatVnd(wallet.unpaidPenaltyAmount),
        ]),
        confirmText: tr('Nạp tiền'),
      );
      if (goDeposit && mounted) {
        await _open(const DepositScreen());
      }
      return;
    }

    final ok = await confirmDialog(
      context,
      title: tr('Thanh toán nợ bồi thường?'),
      message: tr(
        'Trừ {0} từ số dư khả dụng trong ví để tất toán nợ bồi thường vượt cọc. Sau khi thanh toán, bạn có thể tiếp tục thuê đồ và rút tiền bình thường.',
        [formatVnd(wallet.unpaidPenaltyAmount)],
      ),
      confirmText: tr('Thanh toán'),
    );
    if (!ok || !mounted) return;

    setState(() {
      _payingPenalty = true;
    });
    try {
      await WalletService().payPenalty();
      if (!mounted) return;
      showSnack(context, tr('Đã thanh toán toàn bộ nợ bồi thường'));
      await _reload();
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    } finally {
      if (mounted) {
        setState(() {
          _payingPenalty = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: RcAppBar(
        title: Text(tr('Ví RentMate')),
        automaticallyImplyLeading: widget.standalone,
        actions: [if (!widget.standalone) const NotificationBell()],
      ),
      body: FutureBuilder<(WalletSummary, List<WalletTransaction>, String)>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done && !snap.hasData) return const LoadingView();
          if (snap.hasError) return ErrorView(message: errorText(snap.error!), onRetry: _reload);
          final (wallet, history, holderName) = snap.data!;
          return RefreshIndicator(
            color: AppColors.primary,
            onRefresh: _reload,
            child: ListView(
              padding: EdgeInsets.fromLTRB(pagePadding, 8, pagePadding, widget.standalone ? 28 : navPillSpace(context)),
              children: [
                // Thanh chọn 2 tab dạng viên thuốc gọn chuẩn Selmate
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: AppColors.card,
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    children: [
                      Expanded(child: _tabButton(tr('Ví RentMate'), 0)),
                      const SizedBox(width: 4),
                      Expanded(child: _tabButton(tr('Lịch sử ({0})', [history.length]), 1)),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                if (_tab == 0) ...[
                  _walletBlackCard(wallet, holderName),
                  if (wallet.unpaidPenaltyAmount > 0) ...[
                    const SizedBox(height: 14),
                    _penaltyDebtCard(wallet),
                  ],
                  const SizedBox(height: 16),
                  // Thao tác chính không trùng lặp: Nạp tiền (nổi bật) + Rút tiền & Ngân hàng bên dưới
                  FilledButton.icon(
                    onPressed: () => _open(const DepositScreen()),
                    icon: const Icon(Icons.add_card_rounded, size: 19),
                    label: Text(tr('Nạp tiền vào ví')),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _quickMethodTile(
                          icon: Icons.north_east_rounded,
                          label: tr('Rút tiền'),
                          onTap: () => _open(
                            wallet.hasBankInfo ? WithdrawScreen(wallet: wallet) : const BankInfoScreen(thenWithdraw: true),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _quickMethodTile(
                          icon: Icons.account_balance_outlined,
                          label: tr('Ngân hàng'),
                          onTap: () => _open(const BankInfoScreen()),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  RcCard(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                    child: Column(
                      children: [
                        InfoRow(
                          tr('Tài khoản nhận tiền'),
                          wallet.hasBankInfo ? '${wallet.bankName} · ${wallet.maskedAccountNumber}' : tr('Chưa liên kết'),
                        ),
                        if (wallet.pendingWithdrawAmount > 0)
                          InfoRow(tr('Đang chờ rút'), formatVnd(wallet.pendingWithdrawAmount)),
                        if (wallet.unpaidPenaltyAmount > 0)
                          InfoRow(
                            tr('Nợ bồi thường chưa trả'),
                            formatVnd(wallet.unpaidPenaltyAmount),
                            valueColor: AppColors.error,
                          ),
                        const Divider(height: 18),
                        InfoRow(tr('Số dư khả dụng'), formatVnd(wallet.availableBalance), bold: true),
                      ],
                    ),
                  ),
                  if (history.isNotEmpty) ...[
                    const SizedBox(height: 22),
                    Row(
                      children: [
                        Expanded(child: Text(tr('Giao dịch gần đây'), style: kHead(16, weight: FontWeight.w600))),
                        GestureDetector(
                          onTap: () => setState(() {
                            _tab = 1;
                          }),
                          child: Text(tr('Xem tất cả'), style: kText(13.5, FontWeight.w500, color: AppColors.link)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    RcCard(
                      padding: const EdgeInsets.fromLTRB(14, 4, 14, 4),
                      child: Column(
                        children: [
                          for (var i = 0; i < history.take(4).length; i++)
                            _transactionTile(history[i], last: i == history.take(4).length - 1),
                        ],
                      ),
                    ),
                  ],
                ] else ...[
                  if (history.isEmpty)
                    RcCard(
                      child: EmptyView(
                        icon: Icons.receipt_outlined,
                        title: tr('Chưa có giao dịch'),
                        subtitle: tr('Nạp tiền để thanh toán đơn thuê nhanh chóng.'),
                      ),
                    )
                  else
                    RcCard(
                      padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (var i = 0; i < history.length; i++)
                            _transactionTile(history[i], last: i == history.length - 1),
                        ],
                      ),
                    ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _penaltyDebtCard(WalletSummary wallet) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.error.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.error.withValues(alpha: 0.35)),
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
                  color: AppColors.error.withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.gavel_rounded, size: 19, color: AppColors.error),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr('Khoản nợ bồi thường chưa thanh toán'),
                      style: kText(14, FontWeight.w600, color: AppColors.error),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      formatVnd(wallet.unpaidPenaltyAmount),
                      style: kHead(18, weight: FontWeight.w700, color: AppColors.error),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            tr('Tài khoản đang tạm khóa đặt thuê mới và rút tiền cho đến khi thanh toán đủ khoản nợ này.'),
            style: kText(12.5, FontWeight.w400, color: AppColors.ink, lh: 18),
          ),
          const SizedBox(height: 12),
          BusyButton(
            busy: _payingPenalty,
            onPressed: () => _payPenalty(wallet),
            label: tr('Thanh toán nợ bồi thường'),
          ),
        ],
      ),
    );
  }

  Widget _tabButton(String label, int index) {
    final active = _tab == index;
    return Material(
      color: active ? AppColors.primary : Colors.transparent,
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: () => setState(() {
          _tab = index;
        }),
        child: Container(
          height: 40,
          alignment: Alignment.center,
          child: Text(
            label,
            style: kText(14, active ? FontWeight.w600 : FontWeight.w400, color: active ? Colors.white : AppColors.muted),
          ),
        ),
      ),
    );
  }

  /// Thẻ Ví xanh rừng đậm sang trọng chuẩn Selmate (chip EMV + điểm nhấn xanh lá mạ #8AC926 + số dư động).
  Widget _walletBlackCard(WalletSummary w, String holderName) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: Container(
        height: 192,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF1E5644), Color(0xFF164234), Color(0xFF0E2C22)],
          ),
        ),
        child: Stack(
          children: [
            Positioned(
              left: -40,
              top: -60,
              child: Transform.rotate(
                angle: -0.45,
                child: Container(
                  width: 190,
                  height: 300,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Colors.white.withValues(alpha: 0.08), Colors.transparent],
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        'RENTMATE WALLET',
                        style: kText(11.5, FontWeight.w600, color: const Color(0xFFCDE2D8)).copyWith(letterSpacing: 1.4),
                      ),
                      const Spacer(),
                      SizedBox(
                        width: 34,
                        height: 20,
                        child: Stack(
                          children: [
                            const Positioned(
                              left: 0,
                              child: CircleAvatar(radius: 10, backgroundColor: AppColors.link),
                            ),
                            Positioned(
                              right: 0,
                              child: CircleAvatar(
                                radius: 10,
                                backgroundColor: AppColors.accent.withValues(alpha: 0.92),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const Spacer(),
                  Row(
                    children: [
                      // Chip EMV bạc có đường vi mạch
                      Container(
                        width: 40,
                        height: 30,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(6),
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [Color(0xFFD5D8DF), Color(0xFF8C919C)],
                          ),
                          border: Border.all(color: Colors.white38, width: 0.8),
                        ),
                        child: CustomPaint(painter: _ChipLinesPainter()),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Text(
                          formatVnd(w.availableBalance),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: kHead(25, weight: FontWeight.w700, color: Colors.white),
                        ),
                      ),
                    ],
                  ),
                  const Spacer(),
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              tr('CHỦ VÍ'),
                              style: kText(9.5, FontWeight.w400, color: const Color(0xFFA7C4B7)).copyWith(letterSpacing: 1),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              holderName.toUpperCase(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: kText(13, FontWeight.w500, color: Colors.white),
                            ),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            tr('KHẢ DỤNG'),
                            style: kText(9.5, FontWeight.w400, color: const Color(0xFFA7C4B7)).copyWith(letterSpacing: 1),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            tr('Sẵn sàng'),
                            style: kText(13, FontWeight.w600, color: AppColors.accent),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _quickMethodTile({required IconData icon, required String label, required VoidCallback onTap}) {
    return Material(
      color: AppColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(26),
        side: const BorderSide(color: AppColors.border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(26),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18, color: AppColors.primary),
              const SizedBox(width: 8),
              Flexible(
                child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: kText(13.5, FontWeight.w600)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _transactionTile(WalletTransaction t, {bool last = false}) {
    final incoming = t.amount >= 0;
    final pendingDeposit = t.type == 'Deposit' && t.status == 'Pending';
    final rejected = t.status == 'Rejected';
    return InkWell(
      onTap: pendingDeposit ? () => _open(DepositInfoScreen(depositId: t.id)) : null,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: last
            ? null
            : const BoxDecoration(
                border: Border(bottom: BorderSide(color: AppColors.divider)),
              ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                RcIconCircle(incoming ? Icons.south_west_rounded : Icons.north_east_rounded, size: 38),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(walletTypeLabels[t.type] ?? t.type, style: kText(14.5, FontWeight.w500)),
                      const SizedBox(height: 3),
                      Text(
                        [
                          fmtDateTime(t.createdAt),
                          if (t.code != null) tr('Mã {0}', [t.code]),
                          if (t.rentalId != null) tr('Đơn #{0}', [t.rentalId]),
                        ].join(' · '),
                        style: kSub12,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${incoming ? '+' : ''}${formatVnd(t.amount)}',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: rejected ? AppColors.muted : (incoming ? AppColors.success : AppColors.ink),
                    decoration: rejected ? TextDecoration.lineThrough : null,
                  ),
                ),
              ],
            ),
            if (t.status != 'Completed')
              Padding(
                padding: const EdgeInsets.only(left: 50, top: 8),
                child: StatusBadge(
                  pendingDeposit
                      ? tr('Chờ duyệt · bấm xem chuyển khoản')
                      : walletStatusLabels[t.status] ?? t.status,
                  statusColor(t.status == 'Pending' ? 'Pending' : 'Rejected'),
                ),
              ),
            if (rejected && (t.note ?? '').isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(left: 50, top: 4),
                child: Text(
                  tr('Lý do: {0}', [t.note]),
                  style: const TextStyle(color: AppColors.muted, fontSize: 12.5),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ChipLinesPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = Colors.black.withValues(alpha: 0.28)
      ..strokeWidth = 0.9
      ..style = PaintingStyle.stroke;
    final w = size.width;
    final h = size.height;
    canvas.drawLine(Offset(w * 0.34, 0), Offset(w * 0.34, h), p);
    canvas.drawLine(Offset(w * 0.66, 0), Offset(w * 0.66, h), p);
    canvas.drawLine(Offset(0, h * 0.5), Offset(w * 0.34, h * 0.5), p);
    canvas.drawLine(Offset(w * 0.66, h * 0.5), Offset(w, h * 0.5), p);
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(w * 0.34, h * 0.25, w * 0.32, h * 0.5), const Radius.circular(2)),
      p,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
