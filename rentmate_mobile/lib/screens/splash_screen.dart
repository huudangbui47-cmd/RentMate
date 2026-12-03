import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/l10n.dart';
import '../services/auth_service.dart';
import '../services/banner_service.dart';
import '../services/config_service.dart';
import '../theme.dart';
import '../widgets/ui.dart';
import 'main_shell.dart';
import 'onboarding_screen.dart';

/// Màn chào nền trắng tinh chuẩn Carvo: logo cam nổi bật + chữ RENTMATE.
/// Tải trước ngôn ngữ, cấu hình hệ thống và banner động của quản trị viên.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    final results = await Future.wait([
      loadLanguage(),
      AppConfig.load(),
      BannerCenter.load(),
      AuthService().getUserId(),
      SharedPreferences.getInstance(),
      Future.delayed(const Duration(milliseconds: 900)),
    ]);
    if (!mounted) return;
    final userId = results[3] as String?;
    final prefs = results[4] as SharedPreferences;

    final Widget next = userId != null
        ? const MainShell()
        : (prefs.getBool(onboardingDoneKey) ?? false)
        ? const MainShell(guest: true)
        : const OnboardingScreen();

    Navigator.of(context).pushReplacement(
      PageRouteBuilder(
        pageBuilder: (_, _, _) => next,
        transitionsBuilder: (_, animation, _, child) => FadeTransition(opacity: animation, child: child),
        transitionDuration: const Duration(milliseconds: 350),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const AppLogo(size: 84),
            const SizedBox(height: 26),
            Text(
              appName.toUpperCase(),
              style: kHead(24, weight: FontWeight.w700, color: AppColors.ink).copyWith(letterSpacing: 5),
            ),
          ],
        ),
      ),
    );
  }
}
