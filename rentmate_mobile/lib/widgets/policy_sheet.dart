import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../services/config_service.dart';
import '../theme.dart';
import 'kit.dart';

/// Bottom sheet hiển thị Bộ Quy định Cho thuê động tải từ AdminSite (AppConfig).
/// [initialTab]: 0 = Chủ đồ, 1 = Người thuê, 2 = Bồi thường & Hao mòn.
Future<void> showRentalPolicySheet(BuildContext context, {int initialTab = 1}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.background,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => _RentalPolicySheet(initialTab: initialTab),
  );
}

/// Nút gọn mở sheet Quy định cho thuê dùng chung trên các màn Đặt thuê, Biên bản, Chi tiết đơn.
class RentalPolicyBannerButton extends StatelessWidget {
  final int initialTab;
  final String? subtitle;
  const RentalPolicyBannerButton({super.key, this.initialTab = 1, this.subtitle});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: AppColors.border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => showRentalPolicySheet(context, initialTab: initialTab),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: const BoxDecoration(
                  color: AppColors.accentSoft,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.gavel_rounded, size: 19, color: AppColors.primary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(tr('Quy định cho thuê & Bảo vệ cọc'), style: kText(14, FontWeight.w600)),
                    const SizedBox(height: 2),
                    Text(
                      subtitle ??
                          tr('Test lỗi ẩn {0}h · Phạt trễ {1}% · Hoàn trả sớm {2}%', [
                            AppConfig.inspectionWindowHours,
                            AppConfig.lateFeePercent,
                            AppConfig.earlyReturnRefundPercent,
                          ]),
                      style: kText(12, FontWeight.w400, color: AppColors.muted),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: AppColors.link),
            ],
          ),
        ),
      ),
    );
  }
}

class _RentalPolicySheet extends StatefulWidget {
  final int initialTab;
  const _RentalPolicySheet({required this.initialTab});

  @override
  State<_RentalPolicySheet> createState() => _RentalPolicySheetState();
}

class _RentalPolicySheetState extends State<_RentalPolicySheet> {
  late int _tab = widget.initialTab.clamp(0, 2);
  bool _refreshing = true;

  @override
  void initState() {
    super.initState();
    AppConfig.load().whenComplete(() {
      if (mounted) {
        setState(() {
          _refreshing = false;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final titles = [tr('Chủ đồ'), tr('Người thuê'), tr('Bồi thường')];
    final contents = [AppConfig.ownerPolicy, AppConfig.renterPolicy, AppConfig.compensationPolicy];
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.78,
      maxChildSize: 0.92,
      minChildSize: 0.5,
      builder: (ctx, scroll) => Column(
        children: [
          if (_refreshing)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: pagePadding),
              child: LinearProgressIndicator(minHeight: 2, color: AppColors.primary),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(pagePadding, 4, pagePadding, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(tr('Quy định cho thuê RentMate'), textAlign: TextAlign.center, style: kHead(18, weight: FontWeight.w600)),
                const SizedBox(height: 12),
                // 4 mốc vận hành nổi bật
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    _statPill(Icons.timer_outlined, tr('Test lỗi ẩn {0}h', [AppConfig.inspectionWindowHours])),
                    _statPill(Icons.warning_amber_rounded, tr('Phạt trễ {0}%/ngày', [AppConfig.lateFeePercent])),
                    _statPill(Icons.savings_outlined, tr('Trả sớm hoàn {0}%', [AppConfig.earlyReturnRefundPercent])),
                    _statPill(Icons.schedule_rounded, tr('Duyệt trong {0}h', [AppConfig.pendingTimeoutHours])),
                  ],
                ),
                const SizedBox(height: 14),
                // 3 tab chuyển nội dung dạng viên thuốc chuẩn Selmate
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: AppColors.card,
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    children: [
                      for (var i = 0; i < 3; i++)
                        Expanded(
                          child: GestureDetector(
                            onTap: () => setState(() {
                              _tab = i;
                            }),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 160),
                              height: 38,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: _tab == i ? AppColors.primary : Colors.transparent,
                                borderRadius: BorderRadius.circular(24),
                              ),
                              child: Text(
                                titles[i],
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: kText(
                                  13,
                                  _tab == i ? FontWeight.w600 : FontWeight.w400,
                                  color: _tab == i ? Colors.white : AppColors.muted,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              controller: scroll,
              padding: EdgeInsets.fromLTRB(pagePadding, 4, pagePadding, 20 + MediaQuery.of(ctx).padding.bottom),
              children: [
                RcCard(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    contents[_tab],
                    style: kText(14, FontWeight.w400, lh: 22, color: AppColors.ink),
                  ),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: () => Navigator.pop(ctx),
                  child: Text(tr('Đã hiểu')),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _statPill(IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.accentSoft,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: AppColors.primary),
          const SizedBox(width: 5),
          Text(label, style: kText(11.5, FontWeight.w600, color: AppColors.primary)),
        ],
      ),
    );
  }
}
