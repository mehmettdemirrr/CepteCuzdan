import 'package:flutter/material.dart';

/// Gelir ve gider tutarlarının renkleri; iki temada da tanımlıdır.
@immutable
class MoneyColors extends ThemeExtension<MoneyColors> {
  const MoneyColors({required this.income, required this.expense});

  final Color income;
  final Color expense;

  static const light = MoneyColors(
    income: Color(0xFF2E7D32),
    expense: Color(0xFFC62828),
  );
  static const dark = MoneyColors(
    income: Color(0xFF81C784),
    expense: Color(0xFFEF9A9A),
  );

  static MoneyColors of(BuildContext context) =>
      Theme.of(context).extension<MoneyColors>() ?? light;

  @override
  MoneyColors copyWith({Color? income, Color? expense}) => MoneyColors(
    income: income ?? this.income,
    expense: expense ?? this.expense,
  );

  @override
  MoneyColors lerp(MoneyColors? other, double t) {
    if (other == null) return this;
    return MoneyColors(
      income: Color.lerp(income, other.income, t)!,
      expense: Color.lerp(expense, other.expense, t)!,
    );
  }
}

/// Marka renkleri: kahraman kartların gradyanı, kart gölgesi ve gelir/gider
/// rozetlerinin açık zeminleri. Gradyan uçları beyaz metinle en az 4,5:1.
@immutable
class BrandColors extends ThemeExtension<BrandColors> {
  const BrandColors({
    required this.heroGradient,
    required this.shadow,
    required this.incomeTint,
    required this.expenseTint,
  });

  final LinearGradient heroGradient;
  final Color shadow;
  final Color incomeTint;
  final Color expenseTint;

  static const light = BrandColors(
    heroGradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFF0B7A70), Color(0xFF3B5BDB)],
    ),
    shadow: Color(0x383B5BDB), // birincil %22
    incomeTint: Color(0x262E7D32), // gelir %15
    expenseTint: Color(0x26C62828), // gider %15
  );
  static const dark = BrandColors(
    heroGradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xFF0A5F57), Color(0xFF2F4AC0)],
    ),
    shadow: Color(0x66000000), // siyah %40
    incomeTint: Color(0x2681C784),
    expenseTint: Color(0x26EF9A9A),
  );

  static BrandColors of(BuildContext context) =>
      Theme.of(context).extension<BrandColors>() ?? light;

  @override
  BrandColors copyWith({
    LinearGradient? heroGradient,
    Color? shadow,
    Color? incomeTint,
    Color? expenseTint,
  }) => BrandColors(
    heroGradient: heroGradient ?? this.heroGradient,
    shadow: shadow ?? this.shadow,
    incomeTint: incomeTint ?? this.incomeTint,
    expenseTint: expenseTint ?? this.expenseTint,
  );

  @override
  BrandColors lerp(BrandColors? other, double t) {
    if (other == null) return this;
    return BrandColors(
      heroGradient: LinearGradient.lerp(heroGradient, other.heroGradient, t)!,
      shadow: Color.lerp(shadow, other.shadow, t)!,
      incomeTint: Color.lerp(incomeTint, other.incomeTint, t)!,
      expenseTint: Color.lerp(expenseTint, other.expenseTint, t)!,
    );
  }
}

class AppTheme {
  AppTheme._();

  /// Uygulamaya gömülü yazı tipi (pubspec.yaml › fonts).
  static const fontFamily = 'PlusJakartaSans';

  static ThemeData light() => _build(
    Brightness.light,
    MoneyColors.light,
    BrandColors.light,
    const _Palette(
      surface: Color(0xFFF4F6FB),
      card: Color(0xFFFFFFFF),
      primary: Color(0xFF3B5BDB),
      secondary: Color(0xFF0B7A70),
      outlineVariant: Color(0xFFE8EAF2),
    ),
  );

  static ThemeData dark() => _build(
    Brightness.dark,
    MoneyColors.dark,
    BrandColors.dark,
    const _Palette(
      surface: Color(0xFF0F1220),
      card: Color(0xFF181C2B),
      primary: Color(0xFF91A7FF),
      secondary: Color(0xFF63E6BE),
      outlineVariant: Color(0xFF2A2F42),
    ),
  );

  static ThemeData _build(
    Brightness brightness,
    MoneyColors money,
    BrandColors brand,
    _Palette p,
  ) {
    final scheme =
        ColorScheme.fromSeed(
          seedColor: p.primary,
          brightness: brightness,
        ).copyWith(
          primary: p.primary,
          secondary: p.secondary,
          surface: p.surface,
          surfaceContainerLowest: p.card,
          surfaceContainerLow: p.card,
          outlineVariant: p.outlineVariant,
        );
    final base = ThemeData(
      useMaterial3: true,
      brightness: brightness,
      fontFamily: fontFamily,
    );
    final text = base.textTheme;
    const radius16 = BorderRadius.all(Radius.circular(16));
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      fontFamily: fontFamily,
      scaffoldBackgroundColor: p.surface,
      extensions: [money, brand],
      appBarTheme: AppBarTheme(
        centerTitle: false,
        backgroundColor: p.surface,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 2,
        titleTextStyle: text.titleLarge?.copyWith(
          fontWeight: FontWeight.w800,
          color: scheme.onSurface,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.card,
        border: const OutlineInputBorder(
          borderRadius: radius16,
          borderSide: BorderSide.none,
        ),
        // Alan sınırı dolguya karşı ≥ 3:1 (outlineVariant çok soluk).
        enabledBorder: OutlineInputBorder(
          borderRadius: radius16,
          borderSide: BorderSide(color: scheme.outline),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: radius16,
          borderSide: BorderSide(color: scheme.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: radius16,
          borderSide: BorderSide(color: scheme.error, width: 2),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: radius16,
          borderSide: BorderSide(color: p.primary, width: 2),
        ),
      ),
      cardTheme: CardThemeData(
        margin: EdgeInsets.zero,
        elevation: 0,
        color: p.card,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: const StadiumBorder(),
          minimumSize: const Size(64, 52),
          textStyle: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      segmentedButtonTheme: const SegmentedButtonThemeData(
        style: ButtonStyle(shape: WidgetStatePropertyAll(StadiumBorder())),
      ),
      chipTheme: const ChipThemeData(shape: StadiumBorder()),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: p.card,
        surfaceTintColor: Colors.transparent,
        indicatorColor: p.primary.withValues(alpha: 0.15),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: p.card,
        indicatorColor: p.primary.withValues(alpha: 0.15),
      ),
    );
  }
}

class _Palette {
  const _Palette({
    required this.surface,
    required this.card,
    required this.primary,
    required this.secondary,
    required this.outlineVariant,
  });

  final Color surface;
  final Color card;
  final Color primary;
  final Color secondary;
  final Color outlineVariant;
}
