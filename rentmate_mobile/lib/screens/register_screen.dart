import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/auth_service.dart';
import '../theme.dart';
import '../widgets/ui.dart';
import '../widgets/kit.dart';
import '../l10n/l10n.dart';
import 'forgot_password_screen.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _fullName = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  final _code = TextEditingController();
  final _auth = AuthService();

  int _step = 0; // 0: nhập thông tin, 1: nhập mã OTP 6 số xác thực email
  bool _loading = false;
  int _resendSeconds = 0;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    for (final c in [_fullName, _email, _phone, _password, _confirm, _code]) {
      c.dispose();
    }
    super.dispose();
  }

  void _startCooldown() {
    _timer?.cancel();
    setState(() {
      _resendSeconds = 60;
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_resendSeconds <= 1) {
        t.cancel();
        setState(() {
          _resendSeconds = 0;
        });
      } else {
        setState(() {
          _resendSeconds--;
        });
      }
    });
  }

  Future<void> _sendCode({bool resend = false}) async {
    if (!resend && !_formKey.currentState!.validate()) return;
    setState(() {
      _loading = true;
    });
    try {
      final msg = await _auth.sendRegisterCode(
        fullName: _fullName.text.trim(),
        email: _email.text.trim(),
        phoneNumber: _phone.text.trim(),
      );
      if (!mounted) return;
      showSnack(context, msg);
      _code.clear();
      setState(() {
        _step = 1;
      });
      _startCooldown();
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  Future<void> _submit() async {
    final code = _code.text.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      showSnack(context, tr('Mã gồm 6 chữ số'), error: true);
      return;
    }
    setState(() {
      _loading = true;
    });
    try {
      await _auth.register(
        fullName: _fullName.text.trim(),
        email: _email.text.trim(),
        phoneNumber: _phone.text.trim(),
        password: _password.text,
        code: code,
      );
      if (!mounted) return;
      showSnack(context, tr('Đăng ký thành công, vui lòng đăng nhập.'));
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) showSnack(context, errorText(e), error: true);
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  void _backToInfo() {
    setState(() {
      _step = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _step == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _step == 1) _backToInfo();
      },
      child: _step == 0 ? _buildInfoStep() : _buildOtpStep(),
    );
  }

  Widget _buildInfoStep() {
    return RcAuthLayout(
      title: tr('Tạo tài khoản'),
      subtitle: tr('Điền thông tin bên dưới. RentMate sẽ gửi mã OTP về email để xác thực chính chủ.'),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LabeledField(
              label: tr('Họ tên'),
              child: TextFormField(
                controller: _fullName,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(hintText: tr('Nguyễn Văn A')),
                validator: (v) => (v == null || v.trim().isEmpty) ? tr('Vui lòng nhập họ tên') : null,
              ),
            ),
            const SizedBox(height: 14),
            LabeledField(
              label: 'Email',
              child: TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(hintText: 'email@example.com'),
                validator: emailError,
              ),
            ),
            const SizedBox(height: 14),
            LabeledField(
              label: tr('Số điện thoại'),
              child: TextFormField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.next,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(10),
                ],
                decoration: const InputDecoration(hintText: '09xxxxxxxx'),
                validator: phoneError,
              ),
            ),
            const SizedBox(height: 14),
            LabeledField(
              label: tr('Mật khẩu'),
              child: PasswordField(
                controller: _password,
                hint: tr('Mật khẩu'),
                action: TextInputAction.next,
                helper: tr('Ít nhất 6 ký tự, có chữ hoa, chữ thường, số và ký tự đặc biệt'),
                validator: passwordError,
              ),
            ),
            const SizedBox(height: 14),
            LabeledField(
              label: tr('Nhập lại mật khẩu'),
              child: PasswordField(
                controller: _confirm,
                hint: tr('Nhập lại mật khẩu'),
                onSubmitted: (_) => _sendCode(),
                validator: (v) => v != _password.text ? tr('Mật khẩu nhập lại không khớp') : null,
              ),
            ),
            const SizedBox(height: 22),
            BusyButton(busy: _loading, onPressed: _sendCode, label: tr('Gửi mã xác nhận')),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(tr('Đã có tài khoản?'), style: kText(14, FontWeight.w400, color: AppColors.muted)),
                TextButton(
                  onPressed: _loading ? null : () => Navigator.of(context).pop(),
                  child: Text(tr('Đăng nhập'), style: kText(14, FontWeight.w600, color: AppColors.primary)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOtpStep() {
    return RcAuthLayout(
      title: tr('Xác thực email'),
      subtitle: tr('Nhập mã 6 số vừa gửi tới {0} (có hiệu lực trong 10 phút).', [_email.text.trim()]),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 10),
          CodeInput(controller: _code, length: 6, onCompleted: _loading ? null : _submit),
          const SizedBox(height: 24),
          BusyButton(busy: _loading, onPressed: _submit, label: tr('Xác nhận & Đăng ký')),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(tr('Không nhận được mã?'), style: kText(13.5, FontWeight.w400, color: AppColors.muted)),
              TextButton(
                onPressed: _loading || _resendSeconds > 0 ? null : () => _sendCode(resend: true),
                child: Text(
                  _resendSeconds > 0 ? tr('Gửi lại sau {0}s', [_resendSeconds]) : tr('Gửi lại mã'),
                  style: kText(
                    13.5,
                    FontWeight.w600,
                    color: _resendSeconds > 0 ? AppColors.muted : AppColors.link,
                  ),
                ),
              ),
            ],
          ),
          Center(
            child: TextButton.icon(
              onPressed: _loading ? null : _backToInfo,
              icon: const Icon(Icons.edit_outlined, size: 17),
              label: Text(tr('Sửa thông tin đăng ký')),
            ),
          ),
        ],
      ),
    );
  }
}
