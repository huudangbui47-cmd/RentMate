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
                // 2 nút tab chuẩn màn "Payment" ("Card" cam / "Scan" xám)
                Row(
                  children: [
                    Expanded(child: _tabButton(tr('Ví RentMate'), 0)),
                    const SizedBox(width: 10),
                    Expanded(child: _tabButton(tr('Lịch sử ({0})', [history.length]), 1)),
                  ],
                ),
                const SizedBox(height: 20),
                if (_tab == 0) ...[
                  Text(tr('Ví RentMate'), style: kHead(18, weight: FontWeight.w500)),
                  const SizedBox(height: 12),
                  _walletBlackCard(wallet, holderName),
                  const SizedBox(height: 22),
                  Text(tr('Thao tác nhanh'), style: kHead(16, weight: FontWeight.w500)),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: _quickMethodTile(
                          icon: Icons.add_card_rounded,
                          label: tr('Nạp tiền'),
                          onTap: () => _open(const DepositScreen()),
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
                      const SizedBox(width: 10),
                      Expanded(
                        child: _quickMethodTile(
                          icon: Icons.north_east_rounded,
                          label: tr('Rút tiền'),
                          onTap: () => _open(
                            wallet.hasBankInfo ? WithdrawScreen(wallet: wallet) : const BankInfoScreen(thenWithdraw: true),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  // Dòng tóm tắt trực tiếp trên nền trắng sạch đúng Board 4 trái
                  InfoRow(
                    tr('Tài khoản nhận tiền'),
                    wallet.hasBankInfo ? '${wallet.bankName} · ${wallet.maskedAccountNumber}' : tr('Chưa liên kết'),
                  ),
                  if (wallet.pendingWithdrawAmount > 0)
                    InfoRow(tr('Đang chờ rút'), formatVnd(wallet.pendingWithdrawAmount)),
                  const Divider(height: 18),
                  InfoRow(tr('Số dư khả dụng'), formatVnd(wallet.availableBalance), bold: true),
                  const SizedBox(height: 18),
                  FilledButton(
                    onPressed: () => _open(const DepositScreen()),
                    child: Text(tr('Nạp Tiền Vào Ví')),
                  ),
                  if (history.isNotEmpty) ...[
                    const SizedBox(height: 24),
                    Row(
                      children: [
                        Expanded(child: Text(tr('Giao dịch gần đây'), style: kHead(16, weight: FontWeight.w500))),
                        GestureDetector(
                          onTap: () => setState(() => _tab = 1),
                          child: Text(tr('Xem tất cả'), style: kText(13.5, FontWeight.w500, color: AppColors.primary)),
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

  Widget _tabButton(String label, int index) {
    final active = _tab == index;
    return Material(
      color: active ? AppColors.primary : AppColors.card,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => setState(() => _tab = index),
        child: Container(
          height: 44,
          alignment: Alignment.center,
          child: Text(
            label,
            style: kText(14, active ? FontWeight.w500 : FontWeight.w400, color: active ? Colors.white : AppColors.ink),
          ),
        ),
      ),
    );
  }

  /// Thẻ Ví đen nhám ánh kính chuẩn Board 4 trái (có vân chip EMV kim loại và số dư thật động từ API).
  Widget _walletBlackCard(WalletSummary w, String holderName) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: Container(
        height: 188,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF2B2D33), Color(0xFF101114), Color(0xFF09090B)],
          ),
          boxShadow: [BoxShadow(color: Color(0x28000000), blurRadius: 18, offset: Offset(0, 8))],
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
                      colors: [Colors.white.withValues(alpha: 0.09), Colors.transparent],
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
                        style: kText(11.5, FontWeight.w500, color: const Color(0xFFD0D3DA)).copyWith(letterSpacing: 1.4),
                      ),
                      const Spacer(),
                      SizedBox(
                        width: 34,
                        height: 20,
                        child: Stack(
                          children: [
                            const Positioned(
                              left: 0,
                              child: CircleAvatar(radius: 10, backgroundColor: AppColors.primary),
                            ),
                            Positioned(
                              right: 0,
                              child: CircleAvatar(
                                radius: 10,
                                backgroundColor: const Color(0xFFFFB800).withValues(alpha: 0.88),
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
                      // Chip EMV bạc có đường vi mạch giống thẻ thật trên Board 4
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
                              style: kText(9.5, FontWeight.w400, color: const Color(0xFF9AA0AB)).copyWith(letterSpacing: 1),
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
                            style: kText(9.5, FontWeight.w400, color: const Color(0xFF9AA0AB)).copyWith(letterSpacing: 1),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            tr('Sẵn sàng'),
                            style: kText(13, FontWeight.w600, color: Colors.white),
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
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
          child: Column(
            children: [
              Icon(icon, size: 22, color: AppColors.ink),
              const SizedBox(height: 6),
              Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: kText(12.5, FontWeight.w500)),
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
        child: Row(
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
                  if (t.status != 'Completed')
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: StatusBadge(
                        pendingDeposit
                            ? tr('Chờ duyệt · bấm xem chuyển khoản')
                            : walletStatusLabels[t.status] ?? t.status,
                        statusColor(t.status == 'Pending' ? 'Pending' : 'Rejected'),
                      ),
                    ),
                  if (rejected && (t.note ?? '').isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        tr('Lý do: {0}', [t.note]),
                        style: const TextStyle(color: AppColors.muted, fontSize: 12.5),
                      ),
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
