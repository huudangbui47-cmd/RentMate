import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

// Giao diện Selmate sáng sạch, tối giản:
// - Nền trang #F7F8F7, thẻ trắng tinh #FFFFFF bo góc mềm, viền mảnh #EAECEB
// - Màu chủ đạo xanh rừng đậm #164234 cho nút chính, tab active, nút + giữa BottomNav
// - Chữ chính #111815 sắc nét, chữ phụ #6B7280, nền khung ảnh nhẹ #F4F5F4
class AppColors {
  static const primary = Color(0xFF164234); // xanh rừng đậm Selmate
  static const primaryDark = Color(0xFF0F2E24);
  static const link = Color(0xFF2D6A4F); // xanh lá vừa cho link "Xem tất cả" & gạch chân tab
  static const accent = Color(0xFF8AC926); // xanh lá mạ điểm nhấn tiến trình & tích hoàn thành
  static const accentSoft = Color(0xFFECF7D6); // nền xanh lá mạ rất nhạt cho badge bảo vệ cọc
  static const tint = Color(0xFFEAF2EE); // xanh lá pastel dịu cho vòng tròn icon
  static const lilac = Color(0xFFCDE0D7);
  static const pink = Color(0xFFE4EFE9);
  static const sale = Color(0xFF164234);
  static const navy = Color(0xFF111815);
  static const background = Color(0xFFF7F8F7);
  static const surface = Colors.white;
  static const card = Colors.white;
  static const imageBg = Color(0xFFF2F4F3);
  static const ink = Color(0xFF111815);
  static const muted = Color(0xFF6B7280);
  static const hint = Color(0xFF9CA3AF);
  static const border = Color(0xFFE8ECEA);
  static const divider = Color(0xFFE8ECEA);
  static const field = Colors.white;
  static const segment = Color(0xFFEAF2EE);
  static const heroTop = Color(0xFFF7F8F7);
  static const heroBottom = Color(0xFFF7F8F7);
  static const error = Color(0xFFDC2626);
  static const errorBg = Color(0xFFFEF2F2);
  static const success = Color(0xFF16A34A);
  static const warning = Color(0xFFD97706);
  static const info = Color(0xFF2563EB);
  static const star = Color(0xFFF59E0B);
}

const String appName = 'RentMate';
const double pagePadding = 16;
const double cardRadius = 16;

FontWeight uiWeight(FontWeight w) => w.value <= 300 ? FontWeight.w400 : w;

TextStyle _font({double? size, FontWeight? weight, Color? color}) =>
    GoogleFonts.lexend(fontSize: size, fontWeight: weight == null ? null : uiWeight(weight), color: color);

/// Tiêu đề hiện đại sắc nét đúng mẫu Carvo ("Tìm đồ bạn cần thuê", "Danh mục", "Chi tiết đồ").
TextStyle kHead(double size, {FontWeight weight = FontWeight.w600, Color color = AppColors.ink, double? lh}) =>
    GoogleFonts.lexend(fontSize: size, fontWeight: weight, color: color, height: lh == null ? null : lh / size);

ThemeData buildAppTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.primary,
    primary: AppColors.primary,
    onPrimary: Colors.white,
    primaryContainer: AppColors.tint,
    onPrimaryContainer: AppColors.ink,
    secondary: AppColors.ink,
    secondaryContainer: AppColors.tint,
    onSecondaryContainer: AppColors.ink,
    surface: Colors.white,
    onSurface: AppColors.ink,
    onSurfaceVariant: AppColors.muted,
    outline: AppColors.border,
    outlineVariant: AppColors.divider,
    error: AppColors.error,
  );

  final base = GoogleFonts.lexendTextTheme().apply(bodyColor: AppColors.ink, displayColor: AppColors.ink);
  final text = base.copyWith(
    headlineMedium: kHead(26, weight: FontWeight.w700),
    headlineSmall: kHead(22, weight: FontWeight.w700),
    titleLarge: kHead(18, weight: FontWeight.w700),
    titleMedium: base.titleMedium?.copyWith(fontSize: 16, fontWeight: FontWeight.w600),
    titleSmall: base.titleSmall?.copyWith(fontSize: 14, fontWeight: FontWeight.w600),
    bodyLarge: base.bodyLarge?.copyWith(fontSize: 15, fontWeight: FontWeight.w400),
    bodyMedium: base.bodyMedium?.copyWith(fontSize: 14, fontWeight: FontWeight.w400),
    bodySmall: base.bodySmall?.copyWith(fontSize: 12, fontWeight: FontWeight.w400, color: AppColors.muted),
    labelLarge: base.labelLarge?.copyWith(fontSize: 15, fontWeight: FontWeight.w600),
  );

  // Bo góc mềm chuẩn Selmate: nút chính pill bo 28, ô nhập bo 14, thẻ bo 16–20
  final btnRadius = BorderRadius.circular(28);
  final fieldRadius = BorderRadius.circular(14);
  OutlineInputBorder border(Color color, [double width = 1]) => OutlineInputBorder(
    borderRadius: fieldRadius,
    borderSide: BorderSide(color: color, width: width),
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.background,
    textTheme: text,
    dividerTheme: const DividerThemeData(color: AppColors.divider, thickness: 1, space: 1),
    appBarTheme: AppBarTheme(
      backgroundColor: AppColors.background,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: true,
      foregroundColor: AppColors.ink,
      titleTextStyle: kHead(18, weight: FontWeight.w600),
    ),
    cardTheme: CardThemeData(
      color: AppColors.card,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(cardRadius),
        side: const BorderSide(color: AppColors.border),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      hintStyle: _font(color: AppColors.hint, size: 14, weight: FontWeight.w400),
      labelStyle: _font(color: AppColors.muted, weight: FontWeight.w400),
      helperStyle: _font(color: AppColors.muted, size: 12, weight: FontWeight.w400),
      errorStyle: _font(color: AppColors.error, size: 12, weight: FontWeight.w400),
      prefixIconColor: AppColors.muted,
      suffixIconColor: AppColors.muted,
      border: border(AppColors.border),
      enabledBorder: border(AppColors.border),
      disabledBorder: border(AppColors.divider),
      focusedBorder: border(AppColors.primary, 1.4),
      errorBorder: border(AppColors.error),
      focusedErrorBorder: border(AppColors.error, 1.4),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(horizontal: 24),
        shape: RoundedRectangleBorder(borderRadius: btnRadius),
        textStyle: _font(size: 15, weight: FontWeight.w500),
        elevation: 0,
        disabledBackgroundColor: AppColors.primary.withValues(alpha: 0.35),
        disabledForegroundColor: Colors.white,
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 48),
        shape: RoundedRectangleBorder(borderRadius: btnRadius),
        textStyle: _font(size: 15, weight: FontWeight.w500),
        elevation: 0,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 48),
        padding: const EdgeInsets.symmetric(horizontal: 24),
        shape: RoundedRectangleBorder(borderRadius: btnRadius),
        backgroundColor: Colors.white,
        side: const BorderSide(color: AppColors.primary, width: 1.2),
        foregroundColor: AppColors.primary,
        textStyle: _font(size: 15, weight: FontWeight.w500),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: AppColors.primary,
        textStyle: _font(size: 14, weight: FontWeight.w500),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(style: IconButton.styleFrom(foregroundColor: AppColors.ink)),
    checkboxTheme: CheckboxThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
      side: const BorderSide(color: AppColors.hint, width: 1.5),
    ),
    radioTheme: const RadioThemeData(fillColor: WidgetStatePropertyAll(AppColors.primary)),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.white : null),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? AppColors.primary : null),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    // Tab bo 12 chuẩn màn "Payment" ("Card" cam / "Scan" xám)
    tabBarTheme: TabBarThemeData(
      indicator: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(10)),
      indicatorSize: TabBarIndicatorSize.tab,
      labelColor: Colors.white,
      unselectedLabelColor: AppColors.ink,
      labelStyle: _font(size: 14, weight: FontWeight.w500),
      unselectedLabelStyle: _font(size: 14, weight: FontWeight.w400),
      dividerColor: Colors.transparent,
      splashFactory: NoSplash.splashFactory,
      overlayColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        selectedBackgroundColor: AppColors.primary,
        selectedForegroundColor: Colors.white,
        backgroundColor: AppColors.card,
        foregroundColor: AppColors.ink,
        side: BorderSide.none,
        shape: RoundedRectangleBorder(borderRadius: btnRadius),
      ),
    ),
    chipTheme: ChipThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      side: const BorderSide(color: AppColors.border),
      backgroundColor: Colors.white,
      selectedColor: AppColors.primary,
      checkmarkColor: Colors.white,
      showCheckmark: false,
      labelStyle: _font(size: 13, weight: FontWeight.w400, color: AppColors.ink),
      secondaryLabelStyle: _font(size: 13, weight: FontWeight.w500, color: Colors.white),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: Color(0xFFE1E1E1),
      dragHandleSize: Size(40, 4),
      modalBarrierColor: Color(0x40000000),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    datePickerTheme: const DatePickerThemeData(backgroundColor: Colors.white, surfaceTintColor: Colors.transparent),
    listTileTheme: const ListTileThemeData(iconColor: AppColors.ink),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: AppColors.primary),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: AppColors.primary,
      foregroundColor: Colors.white,
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: btnRadius),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: AppColors.ink,
      behavior: SnackBarBehavior.floating,
      contentTextStyle: _font(color: Colors.white, size: 14, weight: FontWeight.w400),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
  );
}
