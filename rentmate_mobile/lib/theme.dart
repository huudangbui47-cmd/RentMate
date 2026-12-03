import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

// Giao diện chuẩn sát từng chi tiết 4 bảng mockup RentMate (Automotive E-commerce / Carvo):
// - Nền trắng tinh #FFFFFF, đầu Trang chủ nền ấm rất nhẹ #EFECE8 (hoặc ảnh động từ AdminSite)
// - Thẻ sản phẩm / ô danh mục / khối menu: #F5F5F7 / #F6F6F6 bo 14–16
// - Cam rực #FF5C00 cho nút chính (bo tròn mềm 24), tab chọn, liên kết, icon nhấn
// - Tiêu đề đậm sắc nét (w600–w700), chữ phụ #777777, viền mảnh #E5E5E7
class AppColors {
  static const primary = Color(0xFFFF5C00); // cam rực "Vivid Orange"
  static const primaryDark = Color(0xFFE04F00);
  static const tint = Color(0xFFFFEDE2); // cam pastel rất dịu cho vòng tròn icon Tài khoản
  static const lilac = Color(0xFFFFD3BA);
  static const pink = Color(0xFFFFE4D6);
  static const sale = Color(0xFFFF5C00);
  static const navy = Color(0xFF121212);
  static const background = Colors.white;
  static const surface = Colors.white;
  static const card = Color(0xFFF7F7F8); // xám sáng mịn sạch như mẫu Behance
  static const ink = Color(0xFF121212);
  static const muted = Color(0xFF76767B);
  static const hint = Color(0xFFA6A6AC);
  static const border = Color(0xFFE4E4E8);
  static const divider = Color(0xFFECECEF);
  static const field = Color(0xFFF7F7F8);
  static const segment = Color(0xFFFFEBE0);
  static const heroTop = Color(0xFFEBEAE6); // nền ấm nhẹ đầu Trang chủ giống Board 1
  static const heroBottom = Color(0xFFF6F5F2);
  static const error = Color(0xFFE53935);
  static const errorBg = Color(0xFFFFF1F1);
  static const success = Color(0xFF2FA36B);
  static const warning = Color(0xFFE08A00);
  static const info = Color(0xFF3A6FD8);
  static const star = Color(0xFFFFB800);
}

const String appName = 'RentMate';
const double pagePadding = 16;
const double cardRadius = 12;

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

  // Bo góc chuẩn mẫu Behance Automotive E-commerce: nút chính & ô nhập bo 10, tab bo 12
  final btnRadius = BorderRadius.circular(10);
  final fieldRadius = BorderRadius.circular(10);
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
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(cardRadius)),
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
        disabledBackgroundColor: const Color(0xFFFFC3A1),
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
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      side: const BorderSide(color: AppColors.border),
      backgroundColor: Colors.white,
      selectedColor: const Color(0xFFFFF5EF),
      checkmarkColor: AppColors.primary,
      showCheckmark: false,
      labelStyle: _font(size: 13, weight: FontWeight.w400, color: AppColors.ink),
      secondaryLabelStyle: _font(size: 13, weight: FontWeight.w500, color: AppColors.primary),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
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
