import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../theme.dart';
import 'ui.dart';
import '../services/config_service.dart';
import '../services/item_service.dart';
import '../services/auth_service.dart';
import '../services/favorite_service.dart';
import '../screens/guest_screen.dart';
import '../l10n/l10n.dart';

// Các khối dùng chung theo mẫu Behance "Automotive E-commerce App" (Carvo).

TextStyle kText(
  double size,
  FontWeight weight, {
  double? lh,
  Color color = AppColors.ink,
  double tracking = 0,
  TextDecoration? decoration,
}) => TextStyle(
  fontSize: size,
  fontWeight: uiWeight(weight),
  height: lh == null ? null : lh / size,
  letterSpacing: size * tracking,
  color: color,
  decoration: decoration,
);

final kTitle = kText(19, FontWeight.w500, lh: 24);
final kTitle15 = kText(16, FontWeight.w500, lh: 22);
final kViewAll = kText(13.5, FontWeight.w500, color: AppColors.primary);
final kBody12Hint = kText(13.5, FontWeight.w400, lh: 19, color: AppColors.muted);
final kSub12 = kText(12.5, FontWeight.w400, lh: 17, color: AppColors.muted);

class KitIcon extends StatelessWidget {
  final String name;
  final double size;
  final Color? color;
  const KitIcon(this.name, {super.key, this.size = 24, this.color});

  @override
  Widget build(BuildContext context) {
    return SvgPicture.asset(
      'assets/icons/$name.svg',
      width: size,
      height: size,
      colorFilter: ColorFilter.mode(color ?? AppColors.ink, BlendMode.srcIn),
    );
  }
}

class KitButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool small;
  final bool busy;
  final bool light;
  const KitButton(this.label, {super.key, this.onPressed, this.small = false, this.busy = false, this.light = false});

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !busy;
    final bg = light ? Colors.white : AppColors.primary;
    final fg = light ? AppColors.ink : Colors.white;
    return Material(
      color: enabled ? bg : AppColors.primary.withValues(alpha: 0.35),
      borderRadius: BorderRadius.circular(28),
      child: InkWell(
        borderRadius: BorderRadius.circular(28),
        onTap: enabled ? onPressed : null,
        child: Padding(
          padding: small
              ? const EdgeInsets.symmetric(horizontal: 14, vertical: 8)
              : const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: busy
                ? SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.2, color: fg))
                : Text(
                    label,
                    style: small
                        ? kText(12.5, FontWeight.w500, lh: 16, color: enabled ? fg : Colors.white)
                        : kText(15, FontWeight.w500, lh: 22, color: enabled ? fg : Colors.white),
                  ),
          ),
        ),
      ),
    );
  }
}

/// Nút "<" trong vòng tròn xám nhạt #F6F6F6 (đúng mọi màn phụ của mẫu Carvo).
class KitBackButton extends StatelessWidget {
  final VoidCallback? onTap;
  final String? tooltip;
  final IconData icon;
  const KitBackButton({super.key, this.onTap, this.tooltip, this.icon = Icons.chevron_left_rounded});

  @override
  Widget build(BuildContext context) {
    final button = Material(
      color: Colors.white,
      shape: const CircleBorder(side: BorderSide(color: AppColors.border)),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(width: 40, height: 40, child: Icon(icon, size: 22, color: AppColors.ink)),
      ),
    );
    return tooltip == null ? button : Tooltip(message: tooltip!, child: button);
  }
}

class RcHero extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final List<String>? images;
  const RcHero({super.key, required this.child, this.padding = const EdgeInsets.fromLTRB(16, 8, 16, 14), this.images});

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.dark,
      child: ColoredBox(
        color: AppColors.background,
        child: Padding(
          padding: padding.copyWith(top: padding.top + top),
          child: DefaultTextStyle.merge(
            style: const TextStyle(color: AppColors.ink),
            child: IconTheme.merge(
              data: const IconThemeData(color: AppColors.ink),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

/// Thanh trên của màn phụ theo mẫu Carvo: nút "<" tròn #F6F6F6 trái · tiêu đề giữa · nút phải.
class RcHeroBar extends StatelessWidget {
  final String title;
  final Widget? trailing;
  final Widget? leading;
  final Widget? bottom;
  final bool showBack;
  final double extra;
  const RcHeroBar({
    super.key,
    required this.title,
    this.trailing,
    this.leading,
    this.bottom,
    this.showBack = true,
    this.extra = 6,
  });

  static double heightFor({PreferredSizeWidget? bottom, double extra = 6}) =>
      4 + 48 + extra + (bottom == null ? 0 : bottom.preferredSize.height + 4);

  @override
  Widget build(BuildContext context) {
    final canPop = showBack && (ModalRoute.of(context)?.canPop ?? false);
    return RcHero(
      padding: EdgeInsets.fromLTRB(8, 4, 12, extra),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            height: 48,
            child: Row(
              children: [
                SizedBox(
                  width: 52,
                  child:
                      leading ??
                      (canPop
                          ? Center(
                              child: KitBackButton(
                                tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                                onTap: () => Navigator.maybePop(context),
                              ),
                            )
                          : null),
                ),
                Expanded(
                  child: Text(
                    title,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: kHead(19, weight: FontWeight.w500),
                  ),
                ),
                ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 52),
                  child: Align(alignment: Alignment.centerRight, widthFactor: 1, child: trailing),
                ),
              ],
            ),
          ),
          if (bottom != null) ...[const SizedBox(height: 4), bottom!],
        ],
      ),
    );
  }
}

class RcAppBar extends StatelessWidget implements PreferredSizeWidget {
  final Widget? title;
  final List<Widget>? actions;
  final bool automaticallyImplyLeading;
  final Widget? leading;
  final PreferredSizeWidget? bottom;
  const RcAppBar({
    super.key,
    this.title,
    this.actions,
    this.automaticallyImplyLeading = true,
    this.leading,
    this.bottom,
  });

  @override
  Size get preferredSize => Size.fromHeight(RcHeroBar.heightFor(bottom: bottom));

  @override
  Widget build(BuildContext context) {
    final t = title;
    return RcHeroBar(
      title: t is Text ? (t.data ?? '') : '',
      leading: leading,
      showBack: automaticallyImplyLeading,
      trailing: actions == null || actions!.isEmpty ? null : Row(mainAxisSize: MainAxisSize.min, children: actions!),
      bottom: bottom,
    );
  }
}

class RcFlag extends StatelessWidget {
  final String code;
  final double size;
  const RcFlag(this.code, {super.key, this.size = 34});

  @override
  Widget build(BuildContext context) {
    return ClipOval(
      child: SvgPicture.asset(
        'assets/icons/flag_${code == 'vi' ? 'vi' : 'en'}.svg',
        width: size,
        height: size,
        fit: BoxFit.cover,
      ),
    );
  }
}

class RcGlassSearch extends StatelessWidget {
  final Widget child;
  final VoidCallback? onFilter;
  final bool filterActive;
  const RcGlassSearch({super.key, required this.child, this.onFilter, this.filterActive = false});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
        child: Container(
          height: 52,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.border),
          ),
          padding: const EdgeInsets.only(left: 16, right: 6),
          child: Row(
            children: [
              const Icon(Icons.search_rounded, color: AppColors.muted, size: 22),
              const SizedBox(width: 10),
              Expanded(child: child),
              if (onFilter != null)
                GestureDetector(
                  onTap: onFilter,
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(8)),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        const Icon(Icons.tune_rounded, color: Colors.white, size: 20),
                        if (filterActive)
                          const Positioned(
                            top: 8,
                            right: 8,
                            child: CircleAvatar(radius: 3.5, backgroundColor: Colors.white),
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class RcSection extends StatelessWidget {
  final String title;
  final String? subtitle;
  final String? action;
  final VoidCallback? onAction;
  final EdgeInsets padding;
  const RcSection(
    this.title, {
    super.key,
    this.subtitle,
    this.action,
    this.onAction,
    this.padding = const EdgeInsets.symmetric(horizontal: pagePadding),
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: kTitle),
                if (subtitle != null) Text(subtitle!, style: kSub12),
              ],
            ),
          ),
          if (action != null)
            GestureDetector(
              onTap: onAction,
              child: Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(action!, style: kViewAll),
              ),
            ),
        ],
      ),
    );
  }
}

class RcCard extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final EdgeInsets margin;
  final VoidCallback? onTap;
  final Color color;
  const RcCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.margin = EdgeInsets.zero,
    this.onTap,
    this.color = AppColors.card,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: margin,
      child: Material(
        color: color,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: AppColors.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

class RcCircleButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  final bool glass;
  final double size;
  final Color? color;
  const RcCircleButton({super.key, required this.icon, this.onTap, this.glass = false, this.size = 42, this.color});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: glass ? AppColors.card : Colors.white,
          boxShadow: glass ? null : const [BoxShadow(color: Color(0x14000000), blurRadius: 12, offset: Offset(0, 4))],
        ),
        alignment: Alignment.center,
        child: Icon(icon, size: size * 0.45, color: color ?? AppColors.ink),
      ),
    );
  }
}

class RcIconCircle extends StatelessWidget {
  final IconData icon;
  final double size;
  final Color color;
  final Color background;
  const RcIconCircle(
    this.icon, {
    super.key,
    this.size = 38,
    this.color = AppColors.primary,
    this.background = AppColors.tint,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: background, shape: BoxShape.circle),
      alignment: Alignment.center,
      child: Icon(icon, size: size * 0.5, color: color),
    );
  }
}

/// Nhóm dòng menu theo bản thiết kế Tài khoản Carvo: khung #F6F6F6 bo 14, đường kẻ ngăn mảnh gọn.
class RcMenuGroup extends StatelessWidget {
  final String? label;
  final List<Widget> children;
  const RcMenuGroup({super.key, this.label, required this.children});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (label != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
            child: Text(label!, style: kText(13, FontWeight.w500, color: AppColors.muted)),
          ),
        RcCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < children.length; i++) ...[
                if (i > 0) const Divider(height: 1, color: AppColors.divider),
                children[i],
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Một dòng menu Carvo: vòng tròn nền cam nhạt #FFF1E8 + icon cam #FF5C00 · chữ · mũi tên phải.
class RcMenuItem extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool danger;
  const RcMenuItem({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
    this.danger = false,
  });

  @override
  Widget build(BuildContext context) {
    final color = danger ? AppColors.error : AppColors.ink;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 11),
        child: Row(
          children: [
            RcIconCircle(
              icon,
              size: 38,
              color: danger ? AppColors.error : AppColors.primary,
              background: danger ? AppColors.error.withValues(alpha: 0.1) : AppColors.tint,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: kText(15, FontWeight.w400, color: color)),
                  if (subtitle != null && subtitle!.isNotEmpty)
                    Text(subtitle!, maxLines: 1, overflow: TextOverflow.ellipsis, style: kSub12),
                ],
              ),
            ),
            trailing ?? const Icon(Icons.chevron_right_rounded, color: AppColors.muted, size: 22),
          ],
        ),
      ),
    );
  }
}

class RcChip extends StatelessWidget {
  final String label;
  final Widget? leading;
  final bool selected;
  final VoidCallback? onTap;
  const RcChip({super.key, required this.label, this.leading, this.selected = false, this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        height: 40,
        padding: EdgeInsets.only(left: leading == null ? 14 : 8, right: 14),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : AppColors.card,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (leading != null) ...[
              ClipOval(
                child: SizedBox(
                  width: 26,
                  height: 26,
                  child: Center(
                    child: IconTheme(
                      data: IconThemeData(size: 20, color: selected ? Colors.white : AppColors.ink),
                      child: leading!,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
            ],
            Text(
              label,
              style: kText(13, selected ? FontWeight.w500 : FontWeight.w400, color: selected ? Colors.white : AppColors.ink),
            ),
          ],
        ),
      ),
    );
  }
}

class RcSquareImage extends StatelessWidget {
  final String? url;
  final String categoryName;
  final double radius;
  final double inset;
  final Color background;
  const RcSquareImage({
    super.key,
    this.url,
    required this.categoryName,
    this.radius = 12,
    this.inset = 6,
    this.background = AppColors.card,
  });

  @override
  Widget build(BuildContext context) {
    return AspectRatio(
      aspectRatio: 1,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: ColoredBox(
          color: background,
          child: LayoutBuilder(
            builder: (context, c) {
              final fallback = ItemThumb(categoryName: categoryName, size: c.maxWidth, height: c.maxHeight, radius: 0);
              if (url == null) return fallback;
              return Image.network(
                url!,
                width: double.infinity,
                height: double.infinity,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => fallback,
              );
            },
          ),
        ),
      ),
    );
  }
}

class RcNavPill extends StatelessWidget {
  final int index;
  final ValueChanged<int> onTap;
  final List<IconData> icons;
  final Set<int> dots;
  const RcNavPill({super.key, required this.index, required this.onTap, required this.icons, this.dots = const {}});

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).padding.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: (bottom > 0 ? bottom : 12) + 6),
      child: Center(
        heightFactor: 1,
        child: Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(36),
            boxShadow: const [BoxShadow(color: Color(0x18000000), blurRadius: 20, offset: Offset(0, 6))],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < icons.length; i++) ...[
                if (i > 0) const SizedBox(width: 4),
                GestureDetector(
                  onTap: () => onTap(i),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i == index ? AppColors.primary : Colors.transparent,
                    ),
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        Icon(icons[i], size: 23, color: i == index ? Colors.white : AppColors.muted),
                        if (dots.contains(i))
                          const Positioned(
                            top: 10,
                            right: 10,
                            child: CircleAvatar(radius: 3.5, backgroundColor: AppColors.error),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

void showSupportSheet(BuildContext context) {
  final contacts = <(IconData, String)>[
    if (AppConfig.supportPhone != null) (Icons.call_outlined, AppConfig.supportPhone!),
    if (AppConfig.supportEmail != null) (Icons.mail_outline_rounded, AppConfig.supportEmail!),
  ];
  showAppSheet<void>(
    context,
    title: tr('Hỗ trợ'),
    builder: (ctx) => Padding(
      padding: const EdgeInsets.fromLTRB(pagePadding + 4, 0, pagePadding + 4, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            tr('Cần giúp đỡ? Liên hệ đội ngũ hỗ trợ, chạm để chép thông tin.'),
            style: kText(14, FontWeight.w400, lh: 21, color: AppColors.muted),
          ),
          const SizedBox(height: 12),
          if (contacts.isEmpty)
            Text(tr('Chưa có thông tin liên hệ.'), style: kText(14, FontWeight.w400))
          else
            RcMenuGroup(
              children: [
                for (final c in contacts)
                  RcMenuItem(
                    icon: c.$1,
                    title: c.$2,
                    trailing: const Icon(Icons.copy_rounded, size: 18, color: AppColors.muted),
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: c.$2));
                      Navigator.pop(ctx);
                      showSnack(context, tr('Đã chép {0}', [c.$2]));
                    },
                  ),
              ],
            ),
        ],
      ),
    ),
  );
}

/// Khung màn đăng nhập / đăng ký theo phong cách Carvo: nền trắng sạch, thương hiệu cam #FF5C00,
/// ô nhập viền mảnh bo 10, nút chính cam rực.
class RcAuthLayout extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget child;
  final Widget? trailing;
  final Widget? leading;
  const RcAuthLayout({super.key, required this.title, this.subtitle, required this.child, this.trailing, this.leading});

  @override
  Widget build(BuildContext context) {
    final canPop = ModalRoute.of(context)?.canPop ?? false;
    return Scaffold(
      backgroundColor: Colors.white,
      body: ListView(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom + 24),
        children: [
          RcHero(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  height: 48,
                  child: Row(
                    children: [
                      SizedBox(
                        width: 48,
                        child:
                            leading ??
                            (canPop
                                ? KitBackButton(onTap: () => Navigator.maybePop(context))
                                : null),
                      ),
                      Expanded(
                        child: Text(
                          appName,
                          textAlign: TextAlign.center,
                          style: kHead(22, weight: FontWeight.w700, color: AppColors.primary),
                        ),
                      ),
                      SizedBox(width: 48, child: Center(child: trailing)),
                    ],
                  ),
                ),
                const SizedBox(height: 28),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Text(title, style: kHead(26, weight: FontWeight.w600, lh: 33)),
                ),
                if (subtitle != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(6, 6, 6, 0),
                    child: Text(subtitle!, style: kText(13.5, FontWeight.w400, lh: 20, color: AppColors.muted)),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: pagePadding + 2),
            child: child,
          ),
        ],
      ),
    );
  }
}

void showAboutSheet(BuildContext context) {
  Widget highlight(IconData icon, String title, String subtitle) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: RcCard(
      padding: const EdgeInsets.all(12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          RcIconCircle(icon, size: 38),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: kHead(14.5, weight: FontWeight.w600)),
                const SizedBox(height: 2),
                Text(subtitle, style: kText(13, FontWeight.w400, lh: 19, color: AppColors.muted)),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  showAppSheet<void>(
    context,
    title: tr('Blog của chúng tôi'),
    builder: (_) => SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(pagePadding + 2, 0, pagePadding + 2, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            tr(
              '{0} là nơi cho thuê và thuê đồ giữa mọi người: đăng món đồ bạn ít dùng để kiếm thêm, hoặc thuê đúng thứ bạn cần trong vài ngày thay vì phải mua. Tiền thuê và tiền cọc được giữ an toàn trong ví, có biên bản giao nhận bằng ảnh cho cả hai bên.',
              [appName],
            ),
            style: kText(14, FontWeight.w400, lh: 22),
          ),
          highlight(
            Icons.verified_user_outlined,
            tr('Ví giữ cọc an toàn'),
            tr('Tiền thuê và cọc được bảo vệ cho đến khi hoàn tất giao nhận.'),
          ),
          highlight(
            Icons.photo_camera_outlined,
            tr('Biên bản ảnh minh bạch'),
            tr('Chụp ảnh đối chiếu trước và sau thuê, có AI hỗ trợ kiểm tra.'),
          ),
          highlight(
            Icons.savings_outlined,
            tr('Thuê tiết kiệm, cho thuê sinh lời'),
            tr('Trải nghiệm đồ xịn chỉ trong vài ngày hoặc kiếm thêm từ đồ ít dùng.'),
          ),
        ],
      ),
    ),
  );
}

class LanguageBadge extends StatelessWidget {
  final String code;
  const LanguageBadge({super.key, required this.code});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 36,
      padding: const EdgeInsets.fromLTRB(10, 0, 6, 0),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(code.toUpperCase(), style: kText(13, FontWeight.w500)),
          const SizedBox(width: 6),
          RcFlag(code, size: 22),
        ],
      ),
    );
  }
}

class RcTag extends StatelessWidget {
  final String text;
  final bool dark;
  const RcTag(this.text, {super.key, this.dark = false});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: dark ? AppColors.primary : AppColors.tint,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(text, style: kText(12, FontWeight.w500, color: dark ? Colors.white : AppColors.primary)),
    );
  }
}

class DealBanner extends StatelessWidget {
  final Item item;
  const DealBanner({super.key, required this.item});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 14, 10),
      decoration: BoxDecoration(color: AppColors.tint, borderRadius: BorderRadius.circular(12)),
      child: Row(
        children: [
          RcTag(tr('-{0}%', [item.discountPercent]), dark: true),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              tr('Giảm {0}% tiền thuê khi thuê từ {1} ngày', [item.discountPercent, item.discountMinDays]),
              style: kText(13, FontWeight.w500, lh: 18),
            ),
          ),
        ],
      ),
    );
  }
}

class DealCard extends StatelessWidget {
  final Item item;
  final VoidCallback onTap;
  const DealCard({super.key, required this.item, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Stack(
                children: [
                  Center(
                    child: SizedBox(
                      width: 150,
                      height: 130,
                      child: RcSquareImage(url: item.imageUrl, categoryName: item.categoryName, radius: 12, inset: 0),
                    ),
                  ),
                  Positioned(left: 0, top: 0, child: RcTag(tr('Giảm {0}%', [item.discountPercent]), dark: true)),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                item.name,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: kText(17, FontWeight.w500, lh: 22),
              ),
              const SizedBox(height: 4),
              Text(
                tr('Giảm {0}% tiền thuê khi thuê từ {1} ngày. Giá gốc {2}/ngày.', [
                  item.discountPercent,
                  item.discountMinDays,
                  formatVnd(item.pricePerDay),
                ]),
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: kText(12, FontWeight.w400, lh: 17, color: AppColors.muted),
              ),
              const Spacer(),
              FilledButton(onPressed: onTap, child: Text(tr('Xem chi tiết'))),
            ],
          ),
        ),
      ),
    );
  }
}

class FavoriteHeart extends StatelessWidget {
  final int itemId;
  final bool circle;
  const FavoriteHeart({super.key, required this.itemId, this.circle = false});

  Future<void> _toggle(BuildContext context) async {
    if (await AuthService().getToken() == null) {
      if (context.mounted) requireLogin(context, tr('lưu món đồ yêu thích'));
      return;
    }
    try {
      await FavoriteCenter.toggle(itemId);
    } catch (e) {
      if (context.mounted) showSnack(context, errorText(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<Set<int>>(
      valueListenable: FavoriteCenter.ids,
      builder: (context, ids, _) {
        final saved = ids.contains(itemId);
        final box = circle ? 38.0 : 30.0;
        return GestureDetector(
          onTap: () => _toggle(context),
          behavior: HitTestBehavior.opaque,
          child: Container(
            width: box,
            height: box,
            decoration: const BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              boxShadow: [BoxShadow(color: Color(0x0F000000), blurRadius: 6, offset: Offset(0, 1))],
            ),
            alignment: Alignment.center,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 180),
              transitionBuilder: (child, anim) => ScaleTransition(scale: anim, child: child),
              child: Icon(
                saved ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                key: ValueKey(saved),
                size: circle ? 20 : 16,
                color: saved ? AppColors.primary : AppColors.muted,
              ),
            ),
          ),
        );
      },
    );
  }
}
