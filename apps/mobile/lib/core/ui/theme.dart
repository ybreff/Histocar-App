import 'package:material_ui/material_ui.dart';

import '../../domain/work_order_status.dart';

/// Paleta tomada del logo de HistoCar: azul marino + naranja, sobre fondo blanco con fichas gris claro.
abstract final class AppColors {
  static const primary = Color(0xFF0B2A4F);
  static const primaryDark = Color(0xFF061B36);
  static const primaryLight = Color(0xFF1E4A85);
  static const accent = Color(0xFFEF7B33);
  static const accentDark = Color(0xFFC95F1B);
  static const background = Colors.white;

  /// Fondo de las fichas (tarjetas planas sobre el fondo blanco).
  static const tile = Color(0xFFF3F5F8);
  static const outline = Color(0xFFE3E8EF);
  static const foreground = Color(0xFF111A2B);
  static const muted = Color(0xFF7A8499);
  static const destructive = Color(0xFFB42318);
  static const success = Color(0xFF1B7F4B);

  /// Degradado de la tarjeta destacada.
  static const heroGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [primary, primaryDark],
  );
}

/// Alto mínimo táctil (guía del panel: objetivos ≥ 44 px).
const double kMinTouchTarget = 44;

/// Radio común de fichas y paneles.
const double kCardRadius = 18;

/// Espacio lateral estándar de las pantallas.
const double kPageGutter = 20;

ThemeData buildLightTheme() {
  final scheme =
      ColorScheme.fromSeed(
        seedColor: AppColors.primary,
        primary: AppColors.primary,
        secondary: AppColors.accent,
        tertiary: AppColors.accent,
        error: AppColors.destructive,
        surface: Colors.white,
      ).copyWith(
        onSecondary: Colors.white,
        secondaryContainer: const Color(0xFFFFE6D3),
        onSecondaryContainer: AppColors.accentDark,
        primaryContainer: const Color(0xFFDCE6F5),
        onPrimaryContainer: AppColors.primary,
        surfaceContainerHighest: AppColors.tile,
      );
  const radius = BorderRadius.all(Radius.circular(14));
  const border = OutlineInputBorder(
    borderRadius: radius,
    borderSide: BorderSide(color: AppColors.outline),
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.background,
    visualDensity: VisualDensity.standard,
    materialTapTargetSize: MaterialTapTargetSize.padded,
    textTheme: Typography.material2021().black.apply(
      bodyColor: AppColors.foreground,
      displayColor: AppColors.foreground,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.white,
      foregroundColor: AppColors.primary,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: TextStyle(
        color: AppColors.primary,
        fontSize: 22,
        fontWeight: FontWeight.w800,
      ),
    ),
    cardTheme: CardThemeData(
      color: AppColors.tile,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(kCardRadius),
      ),
    ),
    listTileTheme: const ListTileThemeData(
      iconColor: AppColors.primary,
      contentPadding: EdgeInsets.symmetric(horizontal: 16),
    ),
    dividerTheme: const DividerThemeData(color: AppColors.outline, space: 1),
    dialogTheme: DialogThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    bottomAppBarTheme: const BottomAppBarThemeData(
      color: AppColors.primary,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: AppColors.accent,
      foregroundColor: Colors.white,
      elevation: 3,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(kMinTouchTarget + 4),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, kMinTouchTarget),
        foregroundColor: AppColors.primary,
        backgroundColor: Colors.white,
        side: const BorderSide(color: AppColors.outline, width: 1.4),
        textStyle: const TextStyle(fontWeight: FontWeight.w600),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: AppColors.accentDark,
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
      ),
    ),
    chipTheme: ChipThemeData(
      // Blanco con borde y sombra suave: las fichas (Card) son `tile`, así el
      // chip sin seleccionar no se confunde con el fondo.
      backgroundColor: Colors.white,
      selectedColor: AppColors.primary,
      checkmarkColor: Colors.white,
      elevation: 2,
      pressElevation: 0,
      shadowColor: Colors.black.withValues(alpha: 0.35),
      surfaceTintColor: Colors.transparent,
      side: const BorderSide(color: Color(0xFFC9D1DE)),
      // El color debe ir como WidgetStateColor: el chip resuelve `style.color`,
      // no el TextStyle completo, y si queda null cae a un blanco por defecto.
      labelStyle: TextStyle(
        color: WidgetStateColor.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? Colors.white
              : AppColors.primary,
        ),
        fontWeight: FontWeight.w600,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.tile,
      border: border.copyWith(borderSide: BorderSide.none),
      enabledBorder: border.copyWith(borderSide: BorderSide.none),
      focusedBorder: const OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: AppColors.primary, width: 1.6),
      ),
      errorBorder: const OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: AppColors.destructive),
      ),
      focusedErrorBorder: const OutlineInputBorder(
        borderRadius: radius,
        borderSide: BorderSide(color: AppColors.destructive, width: 1.6),
      ),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: AppColors.accent,
    ),
    tabBarTheme: const TabBarThemeData(
      labelColor: Colors.white,
      unselectedLabelColor: AppColors.muted,
      dividerColor: Colors.transparent,
    ),
  );
}

/// Par fondo/texto por estado de orden (tokens `--status-*` del panel web).
({Color background, Color foreground}) statusColors(WorkOrderStatus status) =>
    switch (status) {
      WorkOrderStatus.received => (
        background: const Color(0xFFE2E8F0),
        foreground: const Color(0xFF1E293B),
      ),
      WorkOrderStatus.diagnosing => (
        background: const Color(0xFFDBEAFE),
        foreground: const Color(0xFF1E3A8A),
      ),
      WorkOrderStatus.awaitingApproval => (
        background: const Color(0xFFFEF3C7),
        foreground: const Color(0xFF78350F),
      ),
      WorkOrderStatus.inRepair => (
        background: const Color(0xFFE0E7FF),
        foreground: const Color(0xFF312E81),
      ),
      WorkOrderStatus.waitingParts => (
        background: const Color(0xFFFFEDD5),
        foreground: const Color(0xFF7C2D12),
      ),
      WorkOrderStatus.readyForPickup => (
        background: const Color(0xFFDCFCE7),
        foreground: const Color(0xFF14532D),
      ),
      WorkOrderStatus.delivered => (
        background: const Color(0xFFCCFBF1),
        foreground: const Color(0xFF134E4A),
      ),
      WorkOrderStatus.cancelled => (
        background: const Color(0xFFFEE2E2),
        foreground: const Color(0xFF7F1D1D),
      ),
    };

/// Ícono representativo de cada estado (círculo de las tarjetas del resumen).
IconData statusIcon(WorkOrderStatus status) => switch (status) {
  WorkOrderStatus.received => Icons.move_to_inbox,
  WorkOrderStatus.diagnosing => Icons.search,
  WorkOrderStatus.awaitingApproval => Icons.hourglass_top,
  WorkOrderStatus.inRepair => Icons.build,
  WorkOrderStatus.waitingParts => Icons.inventory_2,
  WorkOrderStatus.readyForPickup => Icons.check_circle,
  WorkOrderStatus.delivered => Icons.local_shipping,
  WorkOrderStatus.cancelled => Icons.cancel,
};
