import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../services/account_service.dart';
import '../services/auth_service.dart';
import '../services/item_service.dart' show formatVnd;
import '../theme.dart';
import '../widgets/ui.dart';
import 'notifications_screen.dart';
import '../l10n/l10n.dart';
import '../widgets/language_picker.dart';
import 'main_shell.dart';
import 'my_items_screen.dart';
import 'favorites_screen.dart';
import 'wallet_screen.dart';
import '../services/notification_service.dart';
import '../widgets/kit.dart';
import '../widgets/policy_sheet.dart';
import '../widgets/ubi.dart';
import 'identity_verification_screen.dart';

/// Màn Tài khoản chuẩn bản thiết kế Carvo (Board 4):
/// Tiêu đề "Tài khoản" giữa, thẻ hồ sơ #F6F6F6, nhóm menu gọn với icon tròn nền cam nhạt, nút Đăng xuất đỏ.
class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key});

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  late Future<Profile> _future = AccountService().getProfile();
  bool _uploadingAvatar = false;

  Future<void> _reload() async {
    setState(() {
      _future = AccountService().getProfile();
    });
    await _future;
  }

  Future<void> _avatarMenu(Profile p) async {
    Widget row(BuildContext ctx, IconData icon, String label, String value) => InkWell(
      onTap: () => Navigator.pop(ctx, value),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: pagePadding, vertical: 10),
        child: Row(
          children: [
            IconCircle(icon, size: 46),
            const SizedBox(width: 14),
            Expanded(child: Text(label, style: const TextStyle(fontSize: 15))),
          ],
        ),
      ),
    );
    final action = await showAppSheet<String>(
      context,
      title: tr('Ảnh đại diện'),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (p.avatarUrl != null) row(ctx, Icons.visibility_outlined, tr('Xem ảnh đại diện'), 'view'),
            row(ctx, Icons.photo_library_outlined, tr('Đổi ảnh đại diện'), 'change'),
          ],
        ),
      ),
    );
    if (!mounted) return;
    if (action == 'view') showImageViewer(context, p.avatarUrl!);
    if (action == 'change') await _changeAvatar();
  }

  Future<void> _changeAvatar() async {
    final file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 512,
      maxHeight: 512,
      imageQuality: 85,
    );
    if (file == null || !mounted) return;
    setState(() => _uploadingAvatar = true);
    try {
      await AccountService().uploadAvatar(file);
      if (!mounted) return;
      showSnack(context, tr('Đã đổi ảnh đại diện'));
      await _reload();
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _uploadingAvatar = false);
    }
  }

  Future<void> _logout() async {
    if (!await confirmDialog(
      context,
      title: tr('Đăng xuất?'),
      message: tr('Bạn sẽ cần đăng nhập lại để dùng RentMate.'),
      confirmText: tr('Đăng xuất'),
      danger: true,
    )) {
      return;
    }
    await AuthService().logout();
    NotificationCenter.instance.reset();
    if (!mounted) return;
    Navigator.of(
      context,
    ).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const MainShell(guest: true)), (_) => false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: ubiStatusBarSpace,
      body: FutureBuilder<Profile>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done && !snap.hasData) return const LoadingView();
          if (snap.hasError) return ErrorView(message: errorText(snap.error!), onRetry: _reload);
          final p = snap.data!;
          return RefreshIndicator(
            color: AppColors.primary,
            onRefresh: _reload,
            child: ListView(
              padding: EdgeInsets.fromLTRB(pagePadding, 14, pagePadding, navPillSpace(context)),
              children: [
                Text(
                  tr('Tài khoản'),
                  textAlign: TextAlign.center,
                  style: kHead(19, weight: FontWeight.w500),
                ),
                const SizedBox(height: 16),
                _profileCard(p),
                if (p.unpaidPenaltyAmount > 0) ...[
                  const SizedBox(height: 12),
                  _penaltyWarningCard(p.unpaidPenaltyAmount),
                ],
                const SizedBox(height: 16),
                RcMenuGroup(
                  label: tr('Tiện ích'),
                  children: [
                    RcMenuItem(
                      icon: Icons.verified_user_outlined,
                      title: tr('Xác thực danh tính (CCCD)'),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _identityPill(p.identityStatus),
                          const SizedBox(width: 4),
                          const Icon(Icons.chevron_right_rounded, size: 22, color: AppColors.muted),
                        ],
                      ),
                      onTap: () async {
                        final changed = await Navigator.of(context).push<bool>(
                          MaterialPageRoute(builder: (_) => IdentityVerificationScreen(profile: p)),
                        );
                        if (changed == true && mounted) await _reload();
                      },
                    ),
                    RcMenuItem(
                      icon: Icons.inventory_2_outlined,
                      title: tr('Đồ cho thuê của tôi'),
                      onTap: () =>
                          Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MyItemsScreen())),
                    ),
                    RcMenuItem(
                      icon: Icons.account_balance_wallet_outlined,
                      title: tr('Ví RentMate'),
                      onTap: () async {
                        await Navigator.of(
                          context,
                        ).push(MaterialPageRoute(builder: (_) => const WalletScreen(standalone: true)));
                        if (mounted) await _reload();
                      },
                    ),
                    RcMenuItem(
                      icon: Icons.favorite_border_rounded,
                      title: tr('Yêu thích'),
                      onTap: () =>
                          Navigator.of(context).push(MaterialPageRoute(builder: (_) => const FavoritesScreen())),
                    ),
                    ValueListenableBuilder<int>(
                      valueListenable: NotificationCenter.instance.unread,
                      builder: (_, count, _) => RcMenuItem(
                        icon: Icons.notifications_none_rounded,
                        title: tr('Thông báo'),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (count > 0)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(
                                  color: AppColors.primary,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  count > 99 ? '99+' : '$count',
                                  style: kText(12, FontWeight.w600, color: Colors.white),
                                ),
                              ),
                            const SizedBox(width: 4),
                            const Icon(Icons.chevron_right_rounded, size: 22, color: AppColors.muted),
                          ],
                        ),
                        onTap: NotificationsScreen.open,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                RcMenuGroup(
                  label: tr('Cài đặt'),
                  children: [
                    RcMenuItem(
                      icon: Icons.gavel_rounded,
                      title: tr('Quy định cho thuê'),
                      onTap: () => showRentalPolicySheet(context, initialTab: 1),
                    ),
                    RcMenuItem(
                      icon: Icons.translate_rounded,
                      title: tr('Ngôn ngữ ({0})', [currentLanguage.toUpperCase()]),
                      onTap: () => showLanguagePicker(
                        context,
                        rebuild: () => const MainShell(initialIndex: MainShell.accountTab),
                      ),
                    ),
                    RcMenuItem(
                      icon: Icons.support_agent_rounded,
                      title: tr('Hỗ trợ'),
                      onTap: () => showSupportSheet(context),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Center(
                  child: TextButton(
                    onPressed: _logout,
                    style: TextButton.styleFrom(foregroundColor: AppColors.error),
                    child: Text(tr('Đăng Xuất'), style: kText(15, FontWeight.w500, color: AppColors.error)),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _identityPill(String status) {
    final (label, bg, fg) = switch (status) {
      'Verified' => (tr('Đã xác thực'), AppColors.accentSoft, AppColors.primary),
      'Pending' => (tr('Chờ duyệt'), AppColors.warning.withValues(alpha: 0.14), AppColors.warning),
      'Rejected' => (tr('Bị từ chối'), AppColors.error.withValues(alpha: 0.12), AppColors.error),
      _ => (tr('Chưa xác thực'), AppColors.surface, AppColors.muted),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(label, style: kText(11.5, FontWeight.w600, color: fg)),
    );
  }

  Widget _penaltyWarningCard(num amount) {
    return Material(
      color: AppColors.error.withValues(alpha: 0.08),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: AppColors.error.withValues(alpha: 0.35)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () async {
          await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const WalletScreen(standalone: true)));
          if (mounted) await _reload();
        },
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              const Icon(Icons.warning_amber_rounded, color: AppColors.error, size: 22),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr('Bạn đang có nợ bồi thường {0}', [formatVnd(amount)]),
                      style: kText(13.5, FontWeight.w600, color: AppColors.error),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      tr('Nhấn để mở Ví RentMate và thanh toán, mở khóa thuê đồ & rút tiền.'),
                      style: kText(12, FontWeight.w400, color: AppColors.ink),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: AppColors.error),
            ],
          ),
        ),
      ),
    );
  }

  Widget _profileCard(Profile p) {
    return RcCard(
      padding: const EdgeInsets.all(14),
      onTap: () async {
        final changed = await Navigator.of(
          context,
        ).push<bool>(MaterialPageRoute(builder: (_) => EditProfileScreen(profile: p)));
        if (changed == true) await _reload();
      },
      child: Row(
        children: [
          GestureDetector(
            onTap: _uploadingAvatar ? null : () => _avatarMenu(p),
            child: _uploadingAvatar
                ? const SizedBox(
                    width: 52,
                    height: 52,
                    child: Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator(strokeWidth: 2)),
                  )
                : UserAvatar(name: p.fullName, url: p.avatarUrl, radius: 26),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  p.fullName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: kHead(16, weight: FontWeight.w600),
                ),
                const SizedBox(height: 2),
                Text(
                  p.email,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: kText(13, FontWeight.w400, color: AppColors.muted),
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
        ],
      ),
    );
  }
}

class ProfileHeroHeader extends StatelessWidget {
  final String title;
  final String name;
  final String? avatarUrl;
  final bool busy;
  final VoidCallback? onAvatar;
  final bool showCamera;
  const ProfileHeroHeader({
    super.key,
    required this.title,
    required this.name,
    this.avatarUrl,
    this.busy = false,
    this.onAvatar,
    this.showCamera = true,
  });

  @override
  Widget build(BuildContext context) {
    const size = 108.0;
    return RcHeroBar(
      title: title,
      extra: 24,
      bottom: Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Center(
          child: GestureDetector(
            onTap: busy ? null : onAvatar,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: const BoxDecoration(color: AppColors.accentSoft, shape: BoxShape.circle),
                  child: busy
                      ? const CircleAvatar(
                          radius: size / 2 - 4,
                          backgroundColor: Colors.white,
                          child: CircularProgressIndicator(),
                        )
                      : UserAvatar(name: name, url: avatarUrl, radius: size / 2 - 4),
                ),
                if (onAvatar != null && showCamera)
                  const Positioned(
                    right: 0,
                    bottom: 4,
                    child: CircleAvatar(
                      radius: 15,
                      backgroundColor: AppColors.primary,
                      child: Icon(Icons.camera_alt_outlined, size: 16, color: Colors.white),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class EditProfileScreen extends StatefulWidget {
  final Profile profile;
  const EditProfileScreen({super.key, required this.profile});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.profile.fullName);
  late final _phone = TextEditingController(text: widget.profile.phoneNumber);
  late final _address = TextEditingController(text: widget.profile.address);
  late String? _avatarUrl = widget.profile.avatarUrl;
  bool _busy = false;
  bool _uploading = false;
  bool _avatarChanged = false;

  Future<void> _changeAvatar() async {
    final file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 512,
      maxHeight: 512,
      imageQuality: 85,
    );
    if (file == null || !mounted) return;
    setState(() => _uploading = true);
    try {
      await AccountService().uploadAvatar(file);
      final p = await AccountService().getProfile();
      if (!mounted) return;
      setState(() {
        _avatarUrl = p.avatarUrl;
        _avatarChanged = true;
      });
      showSnack(context, tr('Đã đổi ảnh đại diện'));
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  @override
  void dispose() {
    for (final c in [_name, _phone, _address]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await AccountService().updateProfile(
        fullName: _name.text.trim(),
        phoneNumber: _phone.text.trim(),
        address: _address.text.trim(),
      );
      if (!mounted) return;
      showSnack(context, tr('Đã lưu thông tin'));
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_avatarChanged,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.of(context).pop(true);
      },
      child: Scaffold(
        body: Form(
          key: _formKey,
          child: ListView(
            padding: EdgeInsets.only(bottom: 24 + MediaQuery.of(context).padding.bottom),
            children: [
              ProfileHeroHeader(
                title: tr('Thông tin cá nhân'),
                name: widget.profile.fullName,
                avatarUrl: _avatarUrl,
                busy: _uploading,
                onAvatar: _changeAvatar,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(pagePadding, 8, pagePadding, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    LabeledField(
                      label: tr('Họ tên'),
                      child: TextFormField(
                        controller: _name,
                        decoration: InputDecoration(hintText: tr('Nguyễn Văn A')),
                        validator: (v) => (v == null || v.trim().isEmpty) ? tr('Vui lòng nhập họ tên') : null,
                      ),
                    ),
                    const SizedBox(height: 14),
                    LabeledField(
                      label: tr('Số điện thoại'),
                      child: TextFormField(
                        controller: _phone,
                        keyboardType: TextInputType.phone,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(10),
                        ],
                        decoration: const InputDecoration(
                          prefixIcon: Padding(
                            padding: EdgeInsets.only(left: 14, right: 8),
                            child: RcFlag('vi', size: 22),
                          ),
                          prefixIconConstraints: BoxConstraints(minWidth: 0, minHeight: 0),
                        ),
                        validator: phoneError,
                      ),
                    ),
                    const SizedBox(height: 14),
                    LabeledField(
                      label: tr('Địa chỉ (không bắt buộc)'),
                      child: TextFormField(
                        controller: _address,
                        decoration: InputDecoration(hintText: tr('Nơi thuận tiện để giao nhận đồ')),
                      ),
                    ),
                    const SizedBox(height: 14),
                    LabeledField(
                      label: 'Email',
                      child: TextFormField(
                        initialValue: widget.profile.email,
                        enabled: false,
                        decoration: InputDecoration(
                          helperText: tr('Email dùng để đăng nhập, muốn đổi hãy liên hệ RentMate.'),
                          helperMaxLines: 2,
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    OutlinedButton.icon(
                      onPressed: () =>
                          Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ChangePasswordScreen())),
                      icon: const Icon(Icons.lock_outline_rounded, size: 18),
                      label: Text(tr('Đổi Mật Khẩu')),
                    ),
                    const SizedBox(height: 8),
                    BusyButton(busy: _busy, onPressed: _save, label: tr('Lưu thay đổi')),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _new = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_current, _new, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await AccountService().changePassword(_current.text, _new.text);
      if (!mounted) return;
      showSnack(context, tr('Đã đổi mật khẩu. Các máy khác đang đăng nhập sẽ bị đăng xuất.'));
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: RcAppBar(title: Text(tr('Đổi mật khẩu'))),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(pagePadding, 14, pagePadding, 24),
          children: [
            Text(tr('Tạo mật khẩu mới'), style: kHead(20, weight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text(tr('Nhập mật khẩu mới cho tài khoản của bạn'), style: kBody12Hint),
            const SizedBox(height: 18),
            LabeledField(
              label: tr('Mật khẩu hiện tại'),
              child: PasswordField(
                controller: _current,
                validator: (v) => (v == null || v.isEmpty) ? tr('Vui lòng nhập mật khẩu hiện tại') : null,
              ),
            ),
            const SizedBox(height: 14),
            LabeledField(
              label: tr('Mật khẩu mới'),
              child: PasswordField(
                controller: _new,
                helper: tr('Ít nhất 6 ký tự, có chữ hoa, chữ thường, số và ký tự đặc biệt'),
                validator: (v) {
                  if (v == _current.text) return tr('Mật khẩu mới phải khác mật khẩu hiện tại');
                  return passwordError(v);
                },
              ),
            ),
            const SizedBox(height: 14),
            LabeledField(
              label: tr('Nhập lại mật khẩu mới'),
              child: PasswordField(
                controller: _confirm,
                validator: (v) => v != _new.text ? tr('Mật khẩu nhập lại không khớp') : null,
              ),
            ),
            const SizedBox(height: 22),
            BusyButton(busy: _busy, onPressed: _save, label: tr('Đổi mật khẩu')),
          ],
        ),
      ),
    );
  }
}
