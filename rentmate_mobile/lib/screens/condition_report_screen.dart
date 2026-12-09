import 'dart:io';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../services/condition_report_service.dart';
import '../services/config_service.dart';
import '../services/item_service.dart';
import '../services/rental_service.dart';
import '../theme.dart';
import '../widgets/ui.dart';
import '../widgets/kit.dart';
import '../widgets/policy_sheet.dart';
import '../l10n/l10n.dart';

/// Xem biên bản của một đơn; chủ đồ chụp ảnh lập biên bản, AI nhận xét ảnh.
class ConditionReportScreen extends StatefulWidget {
  final Rental rental;
  final bool isOwner;
  const ConditionReportScreen({super.key, required this.rental, required this.isOwner});

  @override
  State<ConditionReportScreen> createState() => _ConditionReportScreenState();
}

class _ConditionReportScreenState extends State<ConditionReportScreen> {
  late Future<List<ConditionReport>> _future = ConditionReportService().getReports(widget.rental.id);
  final _description = TextEditingController();
  final _images = <XFile>[];
  String _condition = 'Good';
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    AppConfig.load().whenComplete(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _description.dispose();
    super.dispose();
  }

  // Loại biên bản được lập lúc này, thống nhất 2 lần cho Meetup và 4 lần cho GHN:
  // - Meetup (2 biên bản): Người thuê chụp RenterReceived lúc nhận; Chủ đồ chụp AfterRental lúc nhận lại.
  // - GHN (4 biên bản): Chủ đồ chụp BeforeRental → Người thuê chụp RenterReceived → Người thuê chụp RenterReturned → Chủ đồ chụp AfterRental.
  String? _typeToCreate(List<ConditionReport> existing) {
    final s = widget.rental.status;
    final isGhn = widget.rental.isShipping;
    final isReturnGhn = widget.rental.isReturnShipping;
    final has = existing.map((r) => r.reportType).toSet();

    if (!widget.isOwner) {
      if (s == 'WaitingForPickup' && !has.contains('RenterReceived')) {
        if (!isGhn || has.contains('BeforeRental')) return 'RenterReceived';
      }
      if (isReturnGhn && (s == 'Rented' || s == 'Overdue') && !has.contains('RenterReturned')) {
        return 'RenterReturned';
      }
      return null;
    }

    if (isGhn && (s == 'Approved' || s == 'WaitingForPickup') && !has.contains('BeforeRental')) {
      return 'BeforeRental';
    }
    if (s == 'Returned' && !has.contains('AfterRental')) return 'AfterRental';
    return null;
  }

  /// Bắt buộc chụp trực tiếp bằng Camera để chống lấy ảnh cũ từ thư viện.
  Future<void> _capturePhoto() async {
    if (_images.length >= maxReportImages) {
      showSnack(context, tr('Đã đạt tối đa {0} ảnh cho biên bản này', [maxReportImages]));
      return;
    }
    // Thu nhỏ ảnh trước khi gửi: Api nhận JPG/PNG tối đa 2MB, nhẹ RAM và AI đọc nhanh hơn
    const maxSide = 1200.0;
    const quality = 75;
    try {
      final file = await ImagePicker().pickImage(
        source: ImageSource.camera,
        maxWidth: maxSide,
        maxHeight: maxSide,
        imageQuality: quality,
      );
      if (file == null || !mounted) return;
      setState(() {
        _images.add(file);
      });
    } catch (e) {
      if (mounted) showSnack(context, tr('Không mở được camera: {0}', [errorText(e)]), error: true);
    }
  }

  /// Chỉ hiển thị ở chế độ Debug để chọn ảnh mẫu trên máy ảo (bản Release 100% bắt buộc dùng Camera).
  Future<void> _pickDemoGallery() async {
    if (!kDebugMode || _saving) return;
    final remaining = maxReportImages - _images.length;
    if (remaining <= 0) {
      showSnack(context, tr('Đã đạt tối đa {0} ảnh cho biên bản này', [maxReportImages]));
      return;
    }
    const maxSide = 1200.0;
    const quality = 75;
    try {
      final file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: maxSide,
        maxHeight: maxSide,
        imageQuality: quality,
      );
      if (file == null || !mounted) return;
      setState(() {
        _images.add(file);
      });
    } catch (e) {
      if (mounted) showSnack(context, tr('Không mở được ảnh: {0}', [errorText(e)]), error: true);
    }
  }

  Future<void> _submit(String type) async {
    if (_saving) return;
    if (_images.isEmpty) {
      showSnack(context, tr('Chụp ít nhất 1 ảnh món đồ bằng Camera'), error: true);
      return;
    }
    setState(() {
      _saving = true;
    });
    try {
      final report = await ConditionReportService().create(
        rentalId: widget.rental.id,
        reportType: type,
        condition: _condition,
        description: _description.text.trim(),
        images: _images,
      );
      if (!mounted) return;
      if (report.suspectedSwap) {
        showSnack(
          context,
          tr('Đã lưu biên bản làm bằng chứng! AI nghi ngờ giao sai / tráo hàng nên đơn đã tự động chuyển Tranh chấp và khóa tiền tạm giữ chờ Admin phân xử.'),
          error: true,
        );
        Navigator.of(context).pop(true);
        return;
      }
      final next = switch (type) {
        'BeforeRental' => tr('Giờ bấm "Gửi hàng GHN".'),
        'RenterReceived' => tr('Đúng đồ thì bấm "Đã nhận đồ".'),
        'RenterReturned' => tr('Giờ đóng gói gửi trả GHN và bấm "Đã trả đồ".'),
        _ => tr('Giờ bấm "Hoàn tất" để chốt tiền cọc.'),
      };
      showSnack(
        context,
        report.hasAi ? tr('Đã lưu biên bản, AI đã nhận xét. {0}', [next]) : tr('Đã lưu biên bản. {0}', [next]),
      );
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: RcAppBar(
        title: Text(tr('Biên bản')),
        actions: [
          IconButton(
            tooltip: tr('Quy định bồi thường'),
            icon: const Icon(Icons.gavel_rounded, size: 22),
            onPressed: () => showRentalPolicySheet(context, initialTab: 2),
          ),
        ],
      ),
      body: FutureBuilder<List<ConditionReport>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const LoadingView();
          if (snap.hasError) {
            return ErrorView(
              message: errorText(snap.error!),
              onRetry: () => setState(() {
                _future = ConditionReportService().getReports(widget.rental.id);
              }),
            );
          }
          final reports = snap.data!;
          final type = _typeToCreate(reports);
          final r = widget.rental;
          return ListView(
            padding: const EdgeInsets.fromLTRB(pagePadding, 12, pagePadding, 24),
            children: [
              // Món đồ của đơn trong khối trắng
              RcCard(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 0),
                child: ItemRow(
                  divider: false,
                  thumb: ItemThumb(categoryName: r.categoryName, imageUrl: r.itemImageUrl, size: 72, radius: 14),
                  title: r.itemName,
                  subtitle: Text(tr('Đơn #{0}', [r.id]), style: kSub12),
                  bottom: Text('${fmtDate(r.startDate)} - ${fmtDate(r.endDate)}', style: kSub12),
                ),
              ),
              const SizedBox(height: 12),
              RentalPolicyBannerButton(
                initialTab: 2,
                subtitle: tr('Xem khung bồi thường & miễn trừ hao mòn tự nhiên'),
              ),
              const SizedBox(height: 12),
              if (reports.isEmpty && type == null)
                RcCard(
                  child: EmptyView(
                    icon: Icons.fact_check_outlined,
                    title: tr('Chưa có biên bản'),
                    subtitle: r.isShipping
                        ? tr('Đơn GHN gồm 4 biên bản: Chủ đồ giao → Người thuê nhận → Người thuê đóng gói trả → Chủ đồ nhận lại.')
                        : tr('Đơn gặp trực tiếp gồm 2 biên bản: Người thuê chụp lúc nhận và Chủ đồ chụp lúc nhận lại.'),
                  ),
                ),
              for (final r in reports) _reportCard(r),
              if (type != null)
                RcCard(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _form(type)),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _reportCard(ConditionReport r) {
    final isRenterReport = r.reportType == 'RenterReceived' || r.reportType == 'RenterReturned';
    return RcCard(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(reportTypeLabels[r.reportType] ?? r.reportType, style: kText(16, FontWeight.w600))),
              Text(fmtDateTime(r.createdAt), style: kSub12),
            ],
          ),
          if (r.suspectedSwap) ...[
            const SizedBox(height: 10),
            NoticeBox(
              tr('⚠ Cảnh báo nghi tráo / giao sai đồ · Biên bản đã lưu làm bằng chứng và đơn đã khóa tiền tạm giữ chờ Admin phân xử.'),
              color: AppColors.error,
            ),
          ],
          const SizedBox(height: 10),
          Text(
            isRenterReport
                ? tr('Người thuê ghi: {0}', [conditionLabels[r.condition] ?? r.condition])
                : tr('Chủ đồ ghi: {0}', [conditionLabels[r.condition] ?? r.condition]),
            style: kText(14, FontWeight.w400),
          ),
          if (r.description.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(r.description, style: const TextStyle(color: AppColors.muted, height: 1.45)),
          ],
          if (r.imageUrls.isNotEmpty) ...[
            const SizedBox(height: 14),
            SizedBox(
              height: 96,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: r.imageUrls.length,
                separatorBuilder: (_, _) => const SizedBox(width: 10),
                itemBuilder: (context, i) => GestureDetector(
                  onTap: () => _openImage(r.imageUrls[i]),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Image.network(
                      imageFullUrl(r.imageUrls[i]),
                      width: 96,
                      height: 96,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Container(
                        width: 96,
                        height: 96,
                        color: const Color(0xFFF2F3F5),
                        child: const Icon(Icons.broken_image_outlined, color: AppColors.muted),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
          if (r.hasAi) ...[const SizedBox(height: 14), AiReviewBox(report: r)],
        ],
      ),
    );
  }

  void _openImage(String url) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white),
          body: Center(child: InteractiveViewer(child: Image.network(imageFullUrl(url)))),
        ),
      ),
    );
  }

  // Mẫu "Write a review": khung tải ảnh viền đứt, ô ghi chú, nút chính
  List<Widget> _form(String type) {
    return [
      const SizedBox(height: 20),
      SectionTitle(tr('Lập {0}', [reportTypeLabels[type]!.toLowerCase()])),
      const SizedBox(height: 12),
      NoticeBox(switch (type) {
        'BeforeRental' => tr(
          'Chụp rõ các mặt của món đồ, phụ kiện và lúc đóng gói gửi GHN. AI so với ảnh tin đăng để xác nhận đúng món.',
        ),
        'RenterReceived' => tr(
          'Chụp món đồ bạn vừa nhận. Nếu đồ khác món hoặc hư hỏng sẵn, biên bản vẫn được lưu làm bằng chứng hoặc bấm "Từ chối nhận hàng" để được hoàn tiền.',
        ),
        'RenterReturned' => tr(
          'Chụp rõ tình trạng món đồ và đóng gói trước khi gửi trả GHN để bảo vệ bạn nếu phát sinh va đập trong quá trình vận chuyển.',
        ),
        _ => tr(
          'Chụp cùng các góc như lúc giao. AI đối chiếu với ảnh mốc, miễn trừ hao mòn tự nhiên (0đ) và chỉ gợi ý mức trừ cọc nếu có hư hỏng mới rõ rệt.',
        ),
      }),
      const SizedBox(height: 12),
      // Hộp hướng dẫn chống tráo linh kiện & bắt buộc dùng Camera trực tiếp
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.accentSoft,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.accent.withValues(alpha: 0.45)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.camera_alt_rounded, size: 18, color: AppColors.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    tr('Hướng dẫn chụp ảnh bằng chứng (Chỉ dùng Camera)'),
                    style: kText(13.5, FontWeight.w600, color: AppColors.primary),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              tr('• Chụp trực tiếp tại hiện trường (chặn lấy ảnh cũ từ Thư viện).'),
              style: kText(12.5, FontWeight.w400, color: AppColors.ink, lh: 18),
            ),
            const SizedBox(height: 2),
            Text(
              tr('• Nên chụp ít nhất 1 ảnh thiết bị đang bật sáng màn hình / lên nguồn.'),
              style: kText(12.5, FontWeight.w400, color: AppColors.ink, lh: 18),
            ),
            const SizedBox(height: 2),
            Text(
              tr('• Chụp rõ số Serial, tem ốc và đầy đủ phụ kiện (nếu có) để chống tráo linh kiện.'),
              style: kText(12.5, FontWeight.w400, color: AppColors.ink, lh: 18),
            ),
          ],
        ),
      ),
      const SizedBox(height: 20),
      SectionTitle(tr('Ảnh chụp trực tiếp'), actionText: '${_images.length}/$maxReportImages'),
      const SizedBox(height: 12),
      if (_images.isEmpty)
        DashedBox(
          onTap: _saving ? null : _capturePhoto,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.camera_alt_outlined, size: 44, color: AppColors.primary),
              const SizedBox(height: 10),
              Text(tr('Bấm để chụp ảnh bằng Camera'), style: kText(14, FontWeight.w600, color: AppColors.primary)),
              const SizedBox(height: 4),
              Text(
                tr('Chỉ nhận ảnh chụp trực tiếp, không chọn từ thư viện'),
                style: kText(12, FontWeight.w400, color: AppColors.muted),
              ),
            ],
          ),
        )
      else
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final f in _images)
              Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Image.file(File(f.path), width: 96, height: 96, cacheWidth: 256, fit: BoxFit.cover),
                  ),
                  Positioned(
                    top: 4,
                    right: 4,
                    child: InkWell(
                      onTap: _saving
                          ? null
                          : () => setState(() {
                              _images.remove(f);
                            }),
                      child: const CircleAvatar(
                        radius: 12,
                        backgroundColor: Colors.black54,
                        child: Icon(Icons.close, size: 14, color: Colors.white),
                      ),
                    ),
                  ),
                ],
              ),
            if (_images.length < maxReportImages)
              SizedBox(
                width: 96,
                child: DashedBox(
                  height: 96,
                  onTap: _saving ? null : _capturePhoto,
                  child: const Icon(Icons.add_a_photo_outlined, color: AppColors.primary),
                ),
              ),
          ],
        ),
      if (kDebugMode && _images.length < maxReportImages) ...[
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: _saving ? null : _pickDemoGallery,
          icon: const Icon(Icons.photo_library_outlined, size: 18),
          label: Text(tr('[Test/Demo] Chọn ảnh có sẵn')),
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.link,
            side: const BorderSide(color: AppColors.border),
          ),
        ),
      ],
      const SizedBox(height: 24),
      LabeledField(
        label: tr('Tình trạng theo bạn'),
        child: DropdownButtonFormField<String>(
          initialValue: _condition,
          items: [for (final e in conditionLabels.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
          onChanged: _saving
              ? null
              : (v) => setState(() {
                  _condition = v!;
                }),
        ),
      ),
      const SizedBox(height: 20),
      LabeledField(
        label: tr('Ghi chú'),
        child: TextField(
          controller: _description,
          maxLines: 4,
          enabled: !_saving,
          decoration: InputDecoration(hintText: tr('Ghi chú (phụ kiện đi kèm, vết xước có sẵn...)')),
        ),
      ),
      const SizedBox(height: 28),
      BusyButton(busy: _saving, onPressed: () => _submit(type), label: tr('Lưu biên bản')),
      if (_saving)
        Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Text(
            tr('AI đang xem ảnh, có thể mất 10-30 giây...'),
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.muted),
          ),
        ),
    ];
  }
}

/// Khung nhận xét của AI, dùng ở màn hình biên bản và hộp thoại hoàn tất đơn.
class AiReviewBox extends StatelessWidget {
  final ConditionReport report;
  const AiReviewBox({super.key, required this.report});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final r = report;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: r.aiSameItem == false ? AppColors.error.withValues(alpha: 0.08) : AppColors.accentSoft,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.auto_awesome,
                size: 18,
                color: r.aiSameItem == false ? AppColors.error : AppColors.primary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  tr('AI nhận xét{0}', [
                    r.aiSuggestedCondition != null
                        ? ' · ${conditionLabels[r.aiSuggestedCondition] ?? r.aiSuggestedCondition}'
                        : '',
                  ]),
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: r.aiSameItem == false ? AppColors.error : AppColors.primary,
                  ),
                ),
              ),
            ],
          ),
          if (r.aiSameItem == false) ...[
            const SizedBox(height: 6),
            Text(
              tr('⚠ Đồ trong ảnh có thể KHÁC món đã đăng / đã giao'),
              style: TextStyle(color: scheme.error, fontWeight: FontWeight.w700),
            ),
          ],
          const SizedBox(height: 6),
          Text(r.aiSummary!),
          for (final d in r.aiDamages) Padding(padding: const EdgeInsets.only(top: 4), child: Text('• $d')),
          if (r.aiSuggestedDeduction != null) ...[
            const SizedBox(height: 6),
            Text(
              r.aiSuggestedDeduction == 0
                  ? tr('Không thấy hư hỏng mới, gợi ý hoàn đủ cọc.')
                  : tr('Gợi ý trừ cọc: {0}', [formatVnd(r.aiSuggestedDeduction!)]),
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ],
          const SizedBox(height: 6),
          Text(
            tr('Chỉ là gợi ý, có thể sai do ánh sáng hoặc góc chụp.'),
            style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}
