import 'package:flutter/material.dart';

import 'login_screen.dart';
import 'register_screen.dart';
import '../l10n/l10n.dart';
import '../widgets/language_picker.dart';
import 'main_shell.dart';
import '../theme.dart';
import '../widgets/ui.dart';
import '../widgets/kit.dart';
import '../widgets/ubi.dart';

void goToLogin(BuildContext context, {bool register = false}) {
  final navigator = Navigator.of(context, rootNavigator: true);
  navigator.push(MaterialPageRoute(builder: (_) => const LoginScreen()));
  if (register) navigator.push(MaterialPageRoute(builder: (_) => const RegisterScreen()));
}

Future<void> requireLogin(BuildContext context, String action) {
  return showModalBottomSheet<void>(
    context: context,
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(pagePadding, 8, pagePadding, pagePadding),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Center(child: RingIcon(Icons.lock_person_rounded, size: 112)),
            const SizedBox(height: 20),
            Text(
              tr('Cần đăng nhập'),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Text(
              tr('Bạn cần đăng nhập để {0}.', [action]),
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.muted),
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: () {
                Navigator.pop(ctx);
                goToLogin(context);
              },
              child: Text(tr('Đăng nhập')),
            ),
            const SizedBox(height: 10),
            OutlinedButton(
              onPressed: () {
                Navigator.pop(ctx);
                goToLogin(context, register: true);
              },
              child: Text(tr('Đăng ký')),
            ),
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('Để sau'))),
          ],
        ),
      ),
    ),
  );
}

class GuestScreen extends StatelessWidget {
  const GuestScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: ubiStatusBarSpace,
      body: ListView(
        padding: EdgeInsets.fromLTRB(pagePadding, 14, pagePadding, navPillSpace(context)),
        children: [
          Text(tr('Tài khoản'), textAlign: TextAlign.center, style: kHead(20, weight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text(
            tr('Bạn đang xem với tư cách khách'),
            textAlign: TextAlign.center,
            style: kText(13, FontWeight.w400, color: AppColors.muted),
          ),
          const SizedBox(height: 18),
          RcCard(
            padding: const EdgeInsets.fromLTRB(18, 20, 18, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  tr('Đăng nhập để thuê đồ, đăng đồ cho thuê, xem hồ sơ người khác và quản lý ví.'),
                  textAlign: TextAlign.center,
                  style: kText(14, FontWeight.w400, lh: 21, color: AppColors.muted),
                ),
                const SizedBox(height: 16),
                FilledButton(onPressed: () => goToLogin(context), child: Text(tr('Đăng nhập'))),
                const SizedBox(height: 10),
                OutlinedButton(
                  onPressed: () => goToLogin(context, register: true),
                  child: Text(tr('Đăng ký tài khoản')),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          RcMenuGroup(
            label: tr('Cài đặt'),
            children: [
              RcMenuItem(
                icon: Icons.translate_rounded,
                title: tr('Ngôn ngữ'),
                trailing: LanguageBadge(code: currentLanguage),
                onTap: () => showLanguagePicker(
                  context,
                  rebuild: () => const MainShell(guest: true, initialIndex: MainShell.accountTab),
                ),
              ),
              RcMenuItem(
                icon: Icons.support_agent_rounded,
                title: tr('Hỗ trợ'),
                onTap: () => showSupportSheet(context),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
