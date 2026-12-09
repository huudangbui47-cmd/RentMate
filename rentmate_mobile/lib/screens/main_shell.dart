import 'package:flutter/material.dart';

import '../services/notification_service.dart';

import 'account_screen.dart';
import 'explore_screen.dart';
import 'favorites_screen.dart';
import 'item_form_screen.dart';
import 'guest_screen.dart';
import 'home_screen.dart';
import 'my_items_screen.dart';
import 'my_rentals_screen.dart';
import 'notifications_screen.dart';
import 'wallet_screen.dart';
import '../widgets/kit.dart';
import '../widgets/ubi.dart';
import '../services/favorite_service.dart';
import '../l10n/l10n.dart';
import '../theme.dart';

/// Khung chính với thanh điều hướng dưới phong cách Selmate tối giản:
/// Trang chủ · Sản phẩm · [+] Đăng đồ (#164234) · Đơn thuê · Tài khoản.
class MainShell extends StatefulWidget {
  final int initialIndex;
  final bool guest;
  const MainShell({super.key, this.initialIndex = 0, this.guest = false});

  static const homeTab = 0;
  static const rentalsTab = 1;
  static const chatTab = 2;
  static const accountTab = 3;
  static const catalogTab = 6;
  static const favoritesTab = 7;
  static const navOrder = [homeTab, catalogTab, rentalsTab, accountTab];
  static const itemsTarget = 4;
  static const walletTarget = 5;

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> with WidgetsBindingObserver {
  late int _index = widget.initialIndex;
  final _notifications = NotificationCenter.instance;

  @override
  void initState() {
    super.initState();
    FavoriteCenter.load();
    openShellTab = (tab) {
      if (!mounted) return;
      if (tab == MainShell.favoritesTab) {
        if (widget.guest) {
          requireLogin(context, tr('xem danh sách yêu thích'));
        } else {
          Navigator.of(context).push(MaterialPageRoute(builder: (_) => const FavoritesScreen()));
        }
        return;
      }
      final position = MainShell.navOrder.indexOf(tab);
      if (position >= 0) _select(position);
    };
    if (widget.guest) return;
    NotificationsScreen.register();
    _notifications.openTab = (tab) {
      if (!mounted) return;
      if (tab == MainShell.walletTarget) {
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => const WalletScreen(standalone: true)));
      } else if (tab == MainShell.itemsTarget) {
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MyItemsScreen()));
      } else {
        setState(() {
          _index = tab;
        });
      }
    };
    _notifications.start();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _notifications.start();
    } else if (state == AppLifecycleState.paused) {
      _notifications.stop();
    }
  }

  @override
  void dispose() {
    if (!widget.guest) {
      WidgetsBinding.instance.removeObserver(this);
      _notifications.openTab = null;
      _notifications.stop();
    }
    super.dispose();
  }

  void _select(int position) {
    final tab = MainShell.navOrder[position];
    if (widget.guest && tab == MainShell.rentalsTab) {
      requireLogin(context, tr('dùng tính năng này'));
      return;
    }
    setState(() {
      _index = tab;
    });
  }

  @override
  Widget build(BuildContext context) {
    final tab = MainShell.navOrder.contains(_index) ? _index : MainShell.homeTab;
    final Widget body = switch (tab) {
      MainShell.catalogTab => const CategoriesScreen(),
      MainShell.rentalsTab => const MyRentalsScreen(),
      MainShell.accountTab => widget.guest ? const GuestScreen() : const AccountScreen(),
      _ => const HomeScreen(),
    };
    final items = [
      (Icons.home_outlined, Icons.home_rounded, tr('Trang chủ')),
      (Icons.grid_view_outlined, Icons.grid_view_rounded, tr('Sản phẩm')),
      (Icons.shopping_bag_outlined, Icons.shopping_bag_rounded, tr('Đơn thuê')),
      (Icons.person_outline_rounded, Icons.person_rounded, tr('Tài khoản')),
    ];
    final position = MainShell.navOrder.indexOf(tab);
    final center = UbiCenterButton(icon: Icons.add_rounded, tooltip: tr('Đăng đồ'), onTap: _postItem);
    return Scaffold(
      backgroundColor: AppColors.background,
      body: body,
      extendBody: true,
      bottomNavigationBar: ValueListenableBuilder<bool>(
        valueListenable: navPillHidden,
        builder: (_, hidden, child) => hidden ? const SizedBox() : child!,
        child: widget.guest
            ? UbiNavBar(index: position, onTap: _select, items: items, center: center)
            : ValueListenableBuilder<int>(
                valueListenable: _notifications.unread,
                builder: (_, unread, _) => UbiNavBar(
                  index: position,
                  onTap: _select,
                  items: items,
                  center: center,
                  dots: unread > 0 ? {MainShell.navOrder.indexOf(MainShell.accountTab)} : const {},
                ),
              ),
      ),
    );
  }

  void _postItem() {
    if (widget.guest) {
      requireLogin(context, tr('đăng đồ cho thuê'));
      return;
    }
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ItemFormScreen()));
  }
}

void Function(int tab)? openShellTab;
final navPillHidden = ValueNotifier<bool>(false);
double navPillSpace(BuildContext context) => 96 + MediaQuery.of(context).padding.bottom;

class ComingSoonScreen extends StatelessWidget {
  final String title;
  final IconData icon;
  final String message;
  const ComingSoonScreen({super.key, required this.title, required this.icon, required this.message});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          RcHeroBar(title: title),
          Expanded(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(40, 0, 40, 120),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 88,
                      height: 88,
                      decoration: const BoxDecoration(color: AppColors.tint, shape: BoxShape.circle),
                      alignment: Alignment.center,
                      child: Icon(icon, size: 36, color: AppColors.primary),
                    ),
                    const SizedBox(height: 20),
                    Text(title, style: kTitle),
                    const SizedBox(height: 6),
                    Text(message, textAlign: TextAlign.center, style: kBody12Hint),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
