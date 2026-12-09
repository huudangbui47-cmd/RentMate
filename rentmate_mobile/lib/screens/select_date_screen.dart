import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../services/config_service.dart';
import '../services/item_service.dart';
import '../theme.dart';
import '../widgets/kit.dart';
import '../widgets/policy_sheet.dart';

/// Chọn ngày nhận – ngày trả, theo khung "Select Date" (Figma 1:8246).
/// RentMate thuê theo ngày nên bỏ 2 thanh kéo giờ của mẫu, thay bằng dòng tóm tắt số ngày và tiền thuê.
class SelectDateScreen extends StatefulWidget {
  final int? itemId;
  final DateTimeRange? initial;
  final num Function(int days)? rentFor; // có thì hiện tạm tính tiền thuê (đã trừ ưu đãi)
  const SelectDateScreen({super.key, this.itemId, this.initial, this.rentFor});

  /// Mở màn hình, trả về khoảng ngày đã chọn (null nếu quay lại).
  static Future<DateTimeRange?> open(
    BuildContext context, {
    int? itemId,
    DateTimeRange? initial,
    num Function(int)? rentFor,
  }) => Navigator.of(context).push<DateTimeRange>(
    MaterialPageRoute(
      builder: (_) => SelectDateScreen(itemId: itemId, initial: initial, rentFor: rentFor),
    ),
  );

  @override
  State<SelectDateScreen> createState() => _SelectDateScreenState();
}

class _SelectDateScreenState extends State<SelectDateScreen> {
  final _today = DateUtils.dateOnly(DateTime.now());
  late DateTime? _start = widget.initial?.start;
  late DateTime? _end = widget.initial?.end;
  late DateTime _month = DateTime((_start ?? _today).year, (_start ?? _today).month);
  List<DateTimeRange> _bookedRanges = const [];
  bool _loadingBooked = false;
  bool _submitted = false;
  String? _bookedError;

  @override
  void initState() {
    super.initState();
    AppConfig.load().whenComplete(() {
      if (mounted) setState(() {});
    });
    if (widget.itemId != null) {
      _loadBookedDates();
    }
  }

  Future<void> _loadBookedDates() async {
    setState(() {
      _loadingBooked = true;
      _bookedError = null;
    });
    try {
      final ranges = await ItemService().getBookedDates(widget.itemId!);
      if (!mounted) return;
      setState(() {
        _bookedRanges = ranges;
        _loadingBooked = false;
        // Nếu khoảng ngày chọn sẵn trùng ngày đã có khách thuê thì bỏ chọn để khách chọn lại
        if (_start != null && _hasBookedBetween(_start!, _end ?? _start!)) {
          _start = null;
          _end = null;
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingBooked = false;
        _bookedError = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  // Khớp giới hạn của Api: bắt đầu trong N ngày tới, mỗi đơn tối đa M ngày
  DateTime get _lastStart => _today.add(Duration(days: AppConfig.maxDaysAhead));
  DateTime get _lastDay => _today.add(Duration(days: AppConfig.maxDaysAhead + AppConfig.maxRentalDays - 1));

  bool get _canPrev => _month.isAfter(DateTime(_today.year, _today.month));
  bool get _canNext => _month.isBefore(DateTime(_lastDay.year, _lastDay.month));

  int get _days => _start == null ? 0 : (_end ?? _start!).difference(_start!).inDays + 1;

  bool _isBooked(DateTime d) => _bookedRanges.any((r) => !d.isBefore(r.start) && !d.isAfter(r.end));

  bool _hasBookedBetween(DateTime start, DateTime end) =>
      _bookedRanges.any((r) => !start.isAfter(r.end) && !end.isBefore(r.start));

  bool _disabled(DateTime d) {
    if (d.isBefore(_today) || d.isAfter(_lastDay) || _isBooked(d)) return true;
    // Đang chọn ngày trả: không quá số ngày tối đa của một đơn
    if (_start != null && _end == null && !d.isBefore(_start!)) {
      return d.difference(_start!).inDays + 1 > AppConfig.maxRentalDays;
    }
    return d.isAfter(_lastStart) && (_start == null || _end != null);
  }

  void _tap(DateTime d) {
    setState(() {
      if (_start == null || _end != null || d.isBefore(_start!) || _hasBookedBetween(_start!, d)) {
        _start = d;
        _end = null;
      } else {
        _end = d;
      }
    });
  }

  String _dayLabel(DateTime d) {
    final loc = MaterialLocalizations.of(context);
    // "10 thg 8, T5" / "10 Aug, Thu" theo ngôn ngữ đang dùng
    return '${loc.formatShortMonthDay(d)}, ${loc.narrowWeekdays[d.weekday % 7]}';
  }

  @override
  Widget build(BuildContext context) {
    final loc = MaterialLocalizations.of(context);
    final first = loc.firstDayOfWeekIndex;
    final daysInMonth = DateUtils.getDaysInMonth(_month.year, _month.month);
    final offset = (DateTime(_month.year, _month.month).weekday % 7 - first) % 7;
    // Đủ 6 hàng như mẫu: ngày tháng trước/sau mờ 10%
    final firstCell = DateTime(_month.year, _month.month, 1 - offset);
    final rows = ((offset + daysInMonth) / 7).ceil();
    final cells = [for (var i = 0; i < rows * 7; i++) DateTime(firstCell.year, firstCell.month, firstCell.day + i)];

    return Scaffold(
      appBar: RcAppBar(
        title: Text(tr('Chọn ngày thuê')),
        actions: [
          IconButton(
            tooltip: tr('Quy định cho thuê'),
            icon: const Icon(Icons.gavel_rounded, size: 22),
            onPressed: () => showRentalPolicySheet(context, initialTab: 1),
          ),
        ],
      ),
      body: Column(
        children: [
          // Ngày nhận / ngày trả theo phong cách Carvo: ô trắng bo 10 viền mảnh, ô đang chọn viền cam
          RcCard(
            margin: const EdgeInsets.fromLTRB(pagePadding, 8, pagePadding, 0),
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(tr('Ngày nhận'), style: kText(13, FontWeight.w400, color: AppColors.muted)),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(tr('Ngày trả'), style: kText(13, FontWeight.w400, color: AppColors.muted)),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(child: _edge(_start, active: _start == null || _end != null)),
                    const SizedBox(width: 10),
                    Expanded(child: _edge(_end, active: _start != null && _end == null)),
                  ],
                ),
                if (_start != null)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: () => setState(() {
                        _start = null;
                        _end = null;
                      }),
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.primary,
                        padding: const EdgeInsets.only(top: 6),
                      ),
                      child: Text(
                        tr('Chọn lại'),
                        style: kText(13.5, FontWeight.w500, color: AppColors.primary),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: RcCard(
              margin: const EdgeInsets.symmetric(horizontal: pagePadding),
              padding: EdgeInsets.zero,
              child: _loadingBooked
                  ? const Center(child: CircularProgressIndicator())
                  : _bookedError != null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _bookedError!,
                              textAlign: TextAlign.center,
                              style: kText(14, FontWeight.w400, color: AppColors.muted),
                            ),
                            const SizedBox(height: 12),
                            OutlinedButton(
                              onPressed: _loadBookedDates,
                              child: Text(tr('Thử lại')),
                            ),
                          ],
                        ),
                      ),
                    )
                  : ListView(
                padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                children: [
                  // Ô tháng trắng bo 14: mũi tên hai bên, tên tháng ở giữa
                  Container(
                    height: 46,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: AppColors.background,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Row(
                      children: [
                        _arrow('cal_prev', _canPrev, -1),
                        Expanded(
                          child: Text(
                            _capitalize(loc.formatMonthYear(_month)),
                            textAlign: TextAlign.center,
                            style: kText(15, FontWeight.w500, lh: 23, tracking: -0.01),
                          ),
                        ),
                        _arrow('cal_next', _canNext, 1),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      for (var i = 0; i < 7; i++)
                        Expanded(
                          child: SizedBox(
                            height: 44,
                            child: Center(
                              child: Text(
                                loc.narrowWeekdays[(i + first) % 7],
                                style: kText(13.5, FontWeight.w400, lh: 22, color: AppColors.muted),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  for (var r = 0; r < rows; r++)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Row(children: [for (var c = 0; c < 7; c++) Expanded(child: _cell(cells[r * 7 + c], c))]),
                    ),
                  if (_bookedRanges.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(
                      tr('Ngày gạch ngang đã có khách thuê'),
                      style: kText(12, FontWeight.w400, color: AppColors.muted),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          // Thanh đáy trắng bo góc trên 24 + viền mảnh: tóm tắt + nút Lưu xanh rừng
          Container(
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
              border: Border(top: BorderSide(color: AppColors.border)),
            ),
            padding: EdgeInsets.fromLTRB(pagePadding, 14, pagePadding, 12 + MediaQuery.of(context).padding.bottom),
            child: Column(
              children: [
                Row(
                  children: [
                    Text(tr('Số ngày thuê'), style: kText(13, FontWeight.w300, lh: 20, color: AppColors.muted)),
                    const Spacer(),
                    Text(_days == 0 ? '-' : tr('{0} ngày', [_days]), style: kText(14, FontWeight.w500, lh: 20)),
                  ],
                ),
                if (widget.rentFor != null) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Text(tr('Tạm tính tiền thuê'), style: kText(13, FontWeight.w300, lh: 20, color: AppColors.muted)),
                      const Spacer(),
                      Text(
                        _days == 0 ? '-' : formatVnd(widget.rentFor!(_days)),
                        style: kText(17, FontWeight.w600, lh: 22),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 10),
                GestureDetector(
                  onTap: () => showRentalPolicySheet(context, initialTab: 1),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.gavel_rounded, size: 15, color: AppColors.link),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          tr('Xem quy định test lỗi ẩn {0}h, trả sớm & phạt trễ', [AppConfig.inspectionWindowHours]),
                          style: kText(12.5, FontWeight.w500, color: AppColors.link),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: KitButton(
                    tr('Lưu'),
                    onPressed: _start == null || _loadingBooked || _bookedError != null || _submitted
                        ? null
                        : () {
                            if (_submitted) return;
                            _submitted = true;
                            Navigator.pop(context, DateTimeRange(start: _start!, end: _end ?? _start!));
                          },
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static String _capitalize(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

  // Khung trắng bo 14: icon lịch + ngày. Ô đang chờ chọn có viền xanh rừng #164234.
  Widget _edge(DateTime? d, {required bool active}) {
    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: active ? AppColors.background : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: active ? AppColors.primary : AppColors.border, width: active ? 1.5 : 1),
      ),
      child: Row(
        children: [
          Icon(Icons.event_outlined, size: 19, color: active ? AppColors.primary : AppColors.muted),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              d == null ? tr('Chọn ngày') : _dayLabel(d),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: kText(13.5, d == null ? FontWeight.w400 : FontWeight.w500, color: d == null ? AppColors.muted : AppColors.ink),
            ),
          ),
        ],
      ),
    );
  }

  Widget _band(bool on, {bool left = false, bool right = false}) {
    if (!on) return const SizedBox();
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.accentSoft,
        borderRadius: BorderRadius.horizontal(
          left: left ? const Radius.circular(24) : Radius.zero,
          right: right ? const Radius.circular(24) : Radius.zero,
        ),
      ),
    );
  }

  Widget _arrow(String icon, bool enabled, int delta) {
    return GestureDetector(
      onTap: enabled
          ? () => setState(() {
              _month = DateTime(_month.year, _month.month + delta);
            })
          : null,
      child: Opacity(
        opacity: enabled ? 1 : 0.3,
        child: Icon(delta < 0 ? Icons.chevron_left_rounded : Icons.chevron_right_rounded, size: 26),
      ),
    );
  }

  Widget _cell(DateTime d, int col) {
    final inMonth = d.month == _month.month;
    final booked = inMonth && _isBooked(d);
    final disabled = !inMonth || _disabled(d);
    final isStart = !booked && _start != null && DateUtils.isSameDay(d, _start);
    final isEnd = !booked && _end != null && DateUtils.isSameDay(d, _end);
    final edge = isStart || isEnd;
    final inside = !booked && _start != null && _end != null && d.isAfter(_start!) && d.isBefore(_end!);
    final hasRange = _start != null && _end != null && !DateUtils.isSameDay(_start, _end);
    return GestureDetector(
      onTap: disabled ? null : () => _tap(d),
      child: SizedBox(
        height: 48,
        child: Stack(
          alignment: Alignment.center,
          children: [
            // Dải xám nối ngày đầu – ngày cuối (mẫu: #F8F8F8)
            if (inMonth && (inside || (hasRange && edge)))
              Positioned.fill(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Nửa trái / nửa phải ô; đầu và cuối hàng bo tròn như mẫu
                    Expanded(child: _band(inside || isEnd, left: col == 0 || d.day == 1)),
                    Expanded(
                      child: _band(
                        inside || isStart,
                        right: col == 6 || d.day == DateUtils.getDaysInMonth(d.year, d.month),
                      ),
                    ),
                  ],
                ),
              ),
            if (booked)
              Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(color: AppColors.divider, shape: BoxShape.circle),
              ),
            if (edge && inMonth)
              Container(
                width: 44,
                height: 44,
                decoration: const BoxDecoration(color: AppColors.primary, shape: BoxShape.circle),
              ),
            Text(
              '${d.day}',
              style: kText(
                15,
                edge || inside ? FontWeight.w500 : FontWeight.w300,
                lh: 24,
                color: edge && inMonth
                    ? Colors.white
                    : booked
                    ? AppColors.muted
                    : disabled
                    ? AppColors.ink.withValues(alpha: 0.1)
                    : AppColors.ink,
              ).copyWith(decoration: booked ? TextDecoration.lineThrough : null),
            ),
          ],
        ),
      ),
    );
  }
}
