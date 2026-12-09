import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../l10n/l10n.dart';
import '../services/item_service.dart';
import '../services/notification_service.dart';
import '../theme.dart';
import 'kit.dart';
import 'ui.dart';

// Các khối giao diện khớp từng chi tiết 4 bảng mockup RentMate (Automotive E-commerce / Carvo).

/// Thanh điều hướng dưới phong cách Selmate tối giản:
/// nền trắng sạch, viền trên mảnh #EAECEB, icon line gọn, active xanh rừng đậm #164234, nút tròn + ở giữa.
class UbiNavBar extends StatelessWidget {
  final int index;
  final ValueChanged<int> onTap;
  final List<(IconData, IconData, String)> items;
  final Widget? center;
  final Set<int> dots;
  const UbiNavBar({
    super.key,
    required this.index,
    required this.onTap,
    required this.items,
    this.center,
    this.dots = const {},
  });

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).padding.bottom;
    final half = items.length ~/ 2;
    Widget item(int i) => Expanded(
      child: Semantics(
        button: true,
        selected: i == index,
        label: items[i].$3,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => onTap(i),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Icon(
                    i == index ? items[i].$2 : items[i].$1,
                    size: 22,
                    color: i == index ? AppColors.primary : AppColors.muted,
                  ),
                  if (dots.contains(i))
                    Positioned(
                      top: -1,
                      right: -2,
                      child: Container(
                        width: 7.5,
                        height: 7.5,
                        decoration: BoxDecoration(
                          color: AppColors.error,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 1.2),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                items[i].$3,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: kText(
                  11,
                  i == index ? FontWeight.w600 : FontWeight.w400,
                  color: i == index ? AppColors.primary : AppColors.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: AppColors.border, width: 1)),
        boxShadow: [BoxShadow(color: Color(0x08000000), blurRadius: 12, offset: Offset(0, -2))],
      ),
      padding: EdgeInsets.fromLTRB(6, 8, 6, bottom > 0 ? bottom : 10),
      child: SizedBox(
        height: 52,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            for (var i = 0; i < half; i++) item(i),
            if (center != null) SizedBox(width: 64, child: Center(child: center)),
            for (var i = half; i < items.length; i++) item(i),
          ],
        ),
      ),
    );
  }
}

/// Nút tròn + ở giữa thanh điều hướng: xanh rừng đậm #164234 nổi nhẹ, tối giản.
class UbiCenterButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final String tooltip;
  const UbiCenterButton({super.key, required this.icon, required this.onTap, required this.tooltip});

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: AppColors.primary,
        shape: const CircleBorder(),
        elevation: 2,
        shadowColor: AppColors.primary.withValues(alpha: 0.3),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 46,
            height: 46,
            child: Icon(icon, size: 25, color: Colors.white),
          ),
        ),
      ),
    );
  }
}

class UbiBadge extends StatelessWidget {
  final int count;
  const UbiBadge(this.count, {super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minWidth: 16),
      height: 16,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: AppColors.error,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white, width: 1.5),
      ),
      alignment: Alignment.center,
      child: Text(
        count > 99 ? '99+' : '$count',
        style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.w700, height: 1),
      ),
    );
  }
}

/// Nút tròn nền trắng viền mảnh phong cách Selmate (Yêu thích, Thông báo).
class UbiIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  final int badge;
  final String? tooltip;
  const UbiIconButton({super.key, required this.icon, this.onTap, this.badge = 0, this.tooltip});

  @override
  Widget build(BuildContext context) {
    final button = Material(
      color: Colors.white,
      shape: const CircleBorder(side: BorderSide(color: AppColors.border)),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 40,
          height: 40,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Icon(icon, size: 20, color: AppColors.ink),
              if (badge > 0)
                Positioned(
                  top: 8,
                  right: 9,
                  child: Container(
                    width: 7.5,
                    height: 7.5,
                    decoration: BoxDecoration(
                      color: AppColors.error,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 1.2),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(left: 8),
      child: tooltip == null ? button : Tooltip(message: tooltip!, child: button),
    );
  }
}

/// Đầu Trang chủ tối giản: icon vị trí + tên tỉnh/thành (Toàn quốc ▾) bên trái, các nút tròn viền mảnh bên phải.
class UbiLocationHeader extends StatelessWidget {
  final String place;
  final VoidCallback? onPlaceTap;
  final List<Widget> actions;
  const UbiLocationHeader({super.key, required this.place, this.onPlaceTap, this.actions = const []});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: GestureDetector(
            onTap: onPlaceTap,
            behavior: HitTestBehavior.opaque,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: AppColors.tint,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.location_on_outlined, size: 18, color: AppColors.primary),
                ),
                const SizedBox(width: 9),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(tr('Khu vực nhận đồ'), style: kText(11, FontWeight.w400, color: AppColors.muted)),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              place,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: kHead(14.5, weight: FontWeight.w600, lh: 19),
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: AppColors.muted),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        ...actions,
      ],
    );
  }
}

class UbiBell extends StatelessWidget {
  final VoidCallback onTap;
  const UbiBell({super.key, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: NotificationCenter.instance.unread,
      builder: (_, unread, _) =>
          UbiIconButton(icon: Icons.notifications_none_rounded, badge: unread, onTap: onTap, tooltip: tr('Thông báo')),
    );
  }
}

class UbiSearchBar extends StatelessWidget {
  final TextEditingController? controller;
  final String? hint;
  final bool readOnly;
  final bool autofocus;
  final VoidCallback? onTap;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onBack;
  final VoidCallback? onClear;
  final IconData trailingIcon;
  final VoidCallback? onTrailing;
  final bool trailingActive;
  const UbiSearchBar({
    super.key,
    this.controller,
    this.hint,
    this.readOnly = false,
    this.autofocus = false,
    this.onTap,
    this.onChanged,
    this.onSubmitted,
    this.onBack,
    this.onClear,
    this.trailingIcon = Icons.tune_rounded,
    this.onTrailing,
    this.trailingActive = false,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        if (onBack != null) ...[KitBackButton(onTap: onBack), const SizedBox(width: 10)],
        Expanded(
          child: Container(
            height: 46,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: AppColors.border),
            ),
            padding: const EdgeInsets.only(left: 16, right: 6),
            child: Row(
              children: [
                const Icon(Icons.search_rounded, size: 20, color: AppColors.muted),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: controller,
                    readOnly: readOnly,
                    autofocus: autofocus,
                    onTap: onTap,
                    onChanged: onChanged,
                    onSubmitted: onSubmitted,
                    textInputAction: TextInputAction.search,
                    style: kText(14, FontWeight.w400),
                    decoration: InputDecoration(
                      isCollapsed: true,
                      filled: false,
                      contentPadding: EdgeInsets.zero,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                      hintText: hint ?? tr('Tìm đồ cần thuê'),
                      hintStyle: kText(14, FontWeight.w400, color: AppColors.hint),
                    ),
                  ),
                ),
                if (onClear != null)
                  GestureDetector(
                    onTap: onClear,
                    child: const Padding(
                      padding: EdgeInsets.all(8),
                      child: Icon(Icons.close_rounded, size: 18, color: AppColors.muted),
                    ),
                  ),
              ],
            ),
          ),
        ),
        if (onTrailing != null) ...[
          const SizedBox(width: 10),
          Material(
            color: trailingActive ? AppColors.primary : Colors.white,
            shape: CircleBorder(
              side: BorderSide(color: trailingActive ? AppColors.primary : AppColors.border),
            ),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onTrailing,
              child: SizedBox(
                width: 46,
                height: 46,
                child: Icon(trailingIcon, size: 20, color: trailingActive ? Colors.white : AppColors.ink),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class UbiSectionTitle extends StatelessWidget {
  final String title;
  final String? action;
  final VoidCallback? onAction;
  final EdgeInsets padding;
  final double size;
  const UbiSectionTitle(
    this.title, {
    super.key,
    this.action,
    this.onAction,
    this.padding = const EdgeInsets.symmetric(horizontal: pagePadding),
    this.size = 19,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Row(
        children: [
          Expanded(
            child: Text(title, style: kHead(size, weight: FontWeight.w500)),
          ),
          if (action != null)
            GestureDetector(
              onTap: onAction,
              child: Text(action!, style: kText(13.5, FontWeight.w500, color: AppColors.link)),
            ),
        ],
      ),
    );
  }
}

class UbiChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final VoidCallback? onRemove;
  final Color? background;
  const UbiChip({super.key, required this.label, this.selected = false, this.onTap, this.onRemove, this.background});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: EdgeInsets.fromLTRB(14, 8, onRemove == null ? 14 : 9, 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : (background ?? Colors.white),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? AppColors.primary : AppColors.border,
            width: 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: kText(
                13,
                selected ? FontWeight.w600 : FontWeight.w400,
                color: selected ? Colors.white : AppColors.ink,
              ),
            ),
            if (onRemove != null)
              GestureDetector(
                onTap: onRemove,
                child: Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: Icon(
                    Icons.close_rounded,
                    size: 14,
                    color: selected ? Colors.white : AppColors.muted,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class UbiPillButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  final int badge;
  final IconData? trailing;
  final IconData? leading;
  const UbiPillButton({
    super.key,
    required this.label,
    required this.onTap,
    this.badge = 0,
    this.trailing,
    this.leading,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: badge > 0 ? AppColors.primary : AppColors.border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: SizedBox(
          height: 42,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (leading != null) ...[Icon(leading, size: 18, color: AppColors.ink), const SizedBox(width: 6)],
              Flexible(
                child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: kText(13, FontWeight.w500)),
              ),
              if (badge > 0) ...[
                const SizedBox(width: 6),
                Container(
                  width: 18,
                  height: 18,
                  decoration: const BoxDecoration(color: AppColors.primary, shape: BoxShape.circle),
                  alignment: Alignment.center,
                  child: Text(
                    '$badge',
                    style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
              if (trailing != null) ...[const SizedBox(width: 2), Icon(trailing, size: 20, color: AppColors.muted)],
            ],
          ),
        ),
      ),
    );
  }
}

/// Thẻ sản phẩm lưới 2 cột chuẩn Selmate:
/// nền trắng bo góc 16 + viền mảnh #E8ECEA, ảnh tràn kín khung 100% (BoxFit.cover, bo 14),
/// pill góc trên trái (#164234), tim tròn trắng góc trên phải, tên 1 dòng + giá đậm + nhãn /ngày.
class UbiProductCard extends StatelessWidget {
  final Item item;
  final VoidCallback onTap;
  const UbiProductCard({super.key, required this.item, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final isNew = DateTime.now().difference(item.createdAt).inDays <= 7;
    final badgeText = item.hasDeal
        ? '-${item.discountPercent}%'
        : isNew
        ? tr('Mới đăng')
        : (conditionLabels[item.condition] ?? item.condition);
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AspectRatio(
                aspectRatio: 1.04,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: ColoredBox(
                    color: AppColors.imageBg,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        LayoutBuilder(
                          builder: (_, c) {
                            final fallback = ItemThumb(
                              categoryName: item.categoryName,
                              size: c.maxWidth,
                              height: c.maxHeight,
                              radius: 0,
                            );
                            if (item.imageUrl == null) return fallback;
                            return CutoutImage(item.imageUrl!, background: AppColors.imageBg, fallback: fallback);
                          },
                        ),
                        Positioned(
                          top: 8,
                          left: 8,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: AppColors.primary,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              badgeText,
                              style: kText(10.5, FontWeight.w600, color: Colors.white),
                            ),
                          ),
                        ),
                        Positioned(
                          top: 6,
                          right: 6,
                          child: FavoriteHeart(itemId: item.id),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  item.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: kHead(14, weight: FontWeight.w500, lh: 19),
                ),
              ),
              const SizedBox(height: 4),
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 2),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: Text(
                        formatVnd(item.pricePerDay),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: kHead(14.5, weight: FontWeight.w700, color: AppColors.ink),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: AppColors.imageBg,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        tr('/ngày'),
                        style: kText(10.5, FontWeight.w500, color: AppColors.muted),
                      ),
                    ),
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

/// Thẻ sản phẩm nổi bật 1 cột chuẩn Selmate: ảnh tràn khung 100% (BoxFit.cover).
class UbiFeaturedProductCard extends StatelessWidget {
  final Item item;
  final VoidCallback onTap;
  final double height;
  const UbiFeaturedProductCard({super.key, required this.item, required this.onTap, this.height = 196});

  @override
  Widget build(BuildContext context) {
    final isNew = DateTime.now().difference(item.createdAt).inDays <= 7;
    final badgeText = item.hasDeal
        ? '-${item.discountPercent}%'
        : isNew
        ? tr('Mới đăng')
        : (conditionLabels[item.condition] ?? item.condition);
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  height: height,
                  width: double.infinity,
                  color: AppColors.imageBg,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      item.imageUrl == null
                          ? Center(
                              child: Icon(ItemThumb.iconFor(item.categoryName), size: 64, color: AppColors.muted),
                            )
                          : CutoutImage(
                              item.imageUrl!,
                              background: AppColors.imageBg,
                              fallback: Center(
                                child: Icon(ItemThumb.iconFor(item.categoryName), size: 64, color: AppColors.muted),
                              ),
                            ),
                      Positioned(
                        top: 10,
                        left: 10,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(20)),
                          child: Text(badgeText, style: kText(11.5, FontWeight.w600, color: Colors.white)),
                        ),
                      ),
                      Positioned(
                        top: 8,
                        right: 8,
                        child: FavoriteHeart(itemId: item.id),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  item.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: kHead(15.5, weight: FontWeight.w600, lh: 21),
                ),
              ),
              const SizedBox(height: 4),
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 2),
                child: Row(
                  children: [
                    Text(formatVnd(item.pricePerDay), style: kHead(15, weight: FontWeight.w700, color: AppColors.ink)),
                    const SizedBox(width: 4),
                    Text(tr('/ngày'), style: kText(13, FontWeight.w400, color: AppColors.muted)),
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

class UbiProductGrid extends StatelessWidget {
  final List<Item> items;
  final ValueChanged<Item> onTap;
  final EdgeInsets padding;
  const UbiProductGrid({
    super.key,
    required this.items,
    required this.onTap,
    this.padding = const EdgeInsets.symmetric(horizontal: pagePadding),
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Column(
        children: [
          for (var i = 0; i < items.length; i += 2) ...[
            if (i > 0) const SizedBox(height: 18),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: UbiProductCard(item: items[i], onTap: () => onTap(items[i])),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: i + 1 < items.length
                      ? UbiProductCard(item: items[i + 1], onTap: () => onTap(items[i + 1]))
                      : const SizedBox(),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

/// Ô danh mục chuẩn ảnh mẫu Behance ("Engine Oil & Fluids (106)" / "Transmission Oil (45 Items)"):
/// khung #F5F5F7 bo 12, ảnh sản phẩm ở giữa, tên bên trái dưới (tối đa 2 dòng), số món bên phải dưới.
class UbiCategoryTile extends StatelessWidget {
  final String name;
  final int count;
  final String? imageUrl;
  final VoidCallback onTap;
  final bool stacked; // true (Trang chủ): chỉ hiện "(106)" gọn như mẫu; false (Tab Danh mục): "(45 món)"
  const UbiCategoryTile({
    super.key,
    required this.name,
    required this.count,
    this.imageUrl,
    required this.onTap,
    this.stacked = false,
  });

  @override
  Widget build(BuildContext context) {
    final icon = Icon(ItemThumb.iconFor(name), size: 42, color: AppColors.primary);
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 11),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Container(
                  height: stacked ? 96 : 104,
                  width: double.infinity,
                  color: AppColors.imageBg,
                  child: imageUrl == null
                      ? Center(child: icon)
                      : CutoutImage(
                          imageUrl!,
                          background: AppColors.imageBg,
                          cacheWidth: 400,
                          fallback: Center(child: icon),
                        ),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Text(
                      name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: kText(13.5, FontWeight.w500, lh: 18, color: AppColors.ink),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    stacked ? '($count)' : '(${tr('{0} món', [count])})',
                    style: kText(13, FontWeight.w400, color: const Color(0xFF3A3A3C)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Ảnh nền/banner động đầu Trang chủ do quản trị viên thay tùy ý qua AdminSite → Banner trang chủ.
class UbiHeroImages extends StatefulWidget {
  final List<String> urls;
  final Color background;
  final bool fullBleed;
  const UbiHeroImages({
    super.key,
    required this.urls,
    required this.background,
    this.fullBleed = false,
  });

  @override
  State<UbiHeroImages> createState() => _UbiHeroImagesState();
}

class _UbiHeroImagesState extends State<UbiHeroImages> {
  Timer? _timer;
  int _index = 0;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted || widget.urls.length < 2) return;
      setState(() {
        _index = (_index + 1) % widget.urls.length;
      });
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.urls.isEmpty) return const SizedBox();
    final url = widget.urls[_index % widget.urls.length];
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 600),
      child: widget.fullBleed
          ? SizedBox.expand(
              key: ValueKey(url),
              child: CachedNetworkImage(
                imageUrl: url,
                fit: BoxFit.cover,
                memCacheWidth: 900,
                fadeInDuration: const Duration(milliseconds: 200),
                errorWidget: (_, _, _) => const SizedBox(),
              ),
            )
          : CutoutImage(url, key: ValueKey(url), background: widget.background, alignment: Alignment.bottomRight),
    );
  }
}

class CutoutImage extends StatelessWidget {
  final String url;
  final Color background;
  final Widget? fallback;
  final Alignment alignment;
  final int? cacheWidth;
  final BoxFit fit;
  const CutoutImage(
    this.url, {
    super.key,
    required this.background,
    this.fallback,
    this.alignment = Alignment.center,
    this.cacheWidth = 480,
    this.fit = BoxFit.cover,
  });

  @override
  Widget build(BuildContext context) => CachedNetworkImage(
    imageUrl: url,
    width: double.infinity,
    height: double.infinity,
    fit: fit,
    alignment: alignment,
    memCacheWidth: cacheWidth,
    fadeInDuration: const Duration(milliseconds: 160),
    placeholder: (_, _) => ColoredBox(color: background),
    errorWidget: (_, _, _) => fallback ?? const SizedBox(),
  );
}

const ubiStatusBarSpace = PreferredSize(preferredSize: Size.zero, child: SizedBox.expand());
