import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../l10n/l10n.dart';
import '../services/account_service.dart';
import '../theme.dart';
import '../widgets/kit.dart';
import '../widgets/ui.dart';

/// Màn hình Xác thực danh tính CCCD (eKYC) cho khách hàng trên app (chuẩn Selmate).
class IdentityVerificationScreen extends StatefulWidget {
  final Profile profile;
  const IdentityVerificationScreen({super.key, required this.profile});

  @override
  State<IdentityVerificationScreen> createState() => _IdentityVerificationScreenState();
}

class _IdentityVerificationScreenState extends State<IdentityVerificationScreen> {
  final _formKey = GlobalKey<FormState>();
  late Profile _profile = widget.profile;
  late final _cccd = TextEditingController(text: widget.profile.citizenIdNumber);
  XFile? _front;
  XFile? _back;
  bool _busy = false;

  @override
  void dispose() {
    _cccd.dispose();
    super.dispose();
  }

  Future<void> _pick(bool isFront) async {
    final source = await pickImageSource(context);
    if (source == null) return;
    try {
      final file = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1600,
        maxHeight: 1600,
        imageQuality: 85,
      );
      if (file == null || !mounted) return;
      setState(() {
        if (isFront) {
          _front = file;
        } else {
          _back = file;
        }
      });
    } catch (e) {
      if (mounted) showSnack(context, tr('Không mở được ảnh: {0}', [errorText(e)]), error: true);
    }
  }

  Future<void> _submit() async {
    if (_busy) return;
    if (!_formKey.currentState!.validate()) return;
    if (_front == null || _back == null) {
      showSnack(context, tr('Vui lòng chụp hoặc chọn đủ ảnh mặt trước và mặt sau CCCD'), error: true);
      return;
    }
    setState(() {
      _busy = true;
    });
    try {
      final updated = await AccountService().submitIdentity(
        citizenIdNumber: _cccd.text.trim(),
        frontFile: _front!,
        backFile: _back!,
      );
      if (!mounted) return;
      setState(() {
        _profile = updated;
      });
      showSnack(context, tr('Đã gửi hồ sơ CCCD. Quản trị viên sẽ duyệt trong thời gian sớm nhất.'));
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = _profile.identityStatus;
    final canEdit = status == 'None' || status == 'Rejected';
    return Scaffold(
      appBar: RcAppBar(title: Text(tr('Xác thực danh tính (CCCD)'))),
      body: Form(
        key: _formKey,
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(pagePadding, 10, pagePadding, 20),
                children: [
                  _statusBanner(status),
                  const SizedBox(height: 12),
                  RcCard(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(tr('Thông tin CCCD'), style: kHead(15.5, weight: FontWeight.w600)),
                        const SizedBox(height: 12),
                        LabeledField(
                          label: tr('Số CCCD (12 chữ số)'),
                          child: TextFormField(
                            controller: _cccd,
                            enabled: canEdit && !_busy,
                            keyboardType: TextInputType.number,
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(12),
                            ],
                            decoration: const InputDecoration(hintText: '079200012345'),
                            validator: (v) {
                              final t = (v ?? '').trim();
                              if (!RegExp(r'^\d{12}$').hasMatch(t)) {
                                return tr('Số CCCD phải gồm đúng 12 chữ số');
                              }
                              return null;
                            },
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(tr('Ảnh mặt trước CCCD'), style: kText(13.5, FontWeight.w500)),
                        const SizedBox(height: 8),
                        _photoPickerBox(
                          picked: _front,
                          existingUrl: canEdit ? null : _profile.citizenIdFrontUrl,
                          enabled: canEdit && !_busy,
                          label: tr('Chụp / chọn mặt trước CCCD'),
                          onTap: () => _pick(true),
                        ),
                        const SizedBox(height: 16),
                        Text(tr('Ảnh mặt sau CCCD'), style: kText(13.5, FontWeight.w500)),
                        const SizedBox(height: 8),
                        _photoPickerBox(
                          picked: _back,
                          existingUrl: canEdit ? null : _profile.citizenIdBackUrl,
                          enabled: canEdit && !_busy,
                          label: tr('Chụp / chọn mặt sau CCCD'),
                          onTap: () => _pick(false),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  NoticeBox(
                    tr(
                      'Thông tin CCCD được bảo mật, chỉ dùng để xác minh tài khoản khi thuê các món đồ giá trị cao và giải quyết tranh chấp nếu có.',
                    ),
                  ),
                ],
              ),
            ),
            if (canEdit)
              BottomActionBar(
                child: SizedBox(
                  width: double.infinity,
                  child: BusyButton(
                    busy: _busy,
                    onPressed: _submit,
                    label: status == 'Rejected' ? tr('Gửi lại hồ sơ CCCD') : tr('Gửi duyệt CCCD'),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _statusBanner(String status) {
    return switch (status) {
      'Verified' => Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: AppColors.accentSoft, borderRadius: BorderRadius.circular(18)),
          child: Row(
            children: [
              const Icon(Icons.verified_user_rounded, color: AppColors.primary, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  tr('Tài khoản đã xác thực CCCD thành công. Bạn có thể đặt thuê mọi món đồ giá trị cao trên RentMate.'),
                  style: kText(13, FontWeight.w500, color: AppColors.primary, lh: 19),
                ),
              ),
            ],
          ),
        ),
      'Pending' => NoticeBox(
          tr('Hồ sơ CCCD của bạn đang chờ quản trị viên xét duyệt. Bạn sẽ nhận được thông báo ngay khi có kết quả.'),
          icon: Icons.hourglass_top_rounded,
          color: AppColors.warning,
        ),
      'Rejected' => NoticeBox(
          tr('Hồ sơ CCCD bị từ chối: {0}. Vui lòng chụp lại rõ nét và gửi lại.', [
            _profile.identityRejectionReason ?? tr('Ảnh chưa rõ thông tin'),
          ]),
          icon: Icons.error_outline_rounded,
          color: AppColors.error,
        ),
      _ => NoticeBox(
          tr('Xác thực CCCD giúp tăng độ tin cậy và cho phép bạn thuê các món đồ giá trị cao có yêu cầu xác minh danh tính.'),
        ),
    };
  }

  Widget _photoPickerBox({
    required XFile? picked,
    required String? existingUrl,
    required bool enabled,
    required String label,
    required VoidCallback onTap,
  }) {
    if (picked != null) {
      return Stack(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Image.file(File(picked.path), width: double.infinity, height: 180, fit: BoxFit.cover),
          ),
          if (enabled)
            Positioned(
              top: 8,
              right: 8,
              child: FilledButton.tonalIcon(
                onPressed: onTap,
                icon: const Icon(Icons.camera_alt_outlined, size: 16),
                label: Text(tr('Chọn lại')),
              ),
            ),
        ],
      );
    }
    if (existingUrl != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: CachedNetworkImage(
          imageUrl: existingUrl,
          width: double.infinity,
          height: 180,
          fit: BoxFit.cover,
          placeholder: (_, _) => const SizedBox(height: 180, child: Center(child: CircularProgressIndicator())),
          errorWidget: (_, _, _) => Container(
            height: 180,
            color: AppColors.imageBg,
            child: const Center(child: Icon(Icons.broken_image_outlined, color: AppColors.muted)),
          ),
        ),
      );
    }
    return DashedBox(
      height: 136,
      radius: 16,
      onTap: enabled ? onTap : null,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.badge_outlined, size: 36, color: AppColors.primary),
          const SizedBox(height: 8),
          Text(label, style: kText(13.5, FontWeight.w500, color: AppColors.ink)),
          const SizedBox(height: 2),
          Text(tr('Chụp rõ 4 góc, không bị chói sáng'), style: kSub12),
        ],
      ),
    );
  }
}
