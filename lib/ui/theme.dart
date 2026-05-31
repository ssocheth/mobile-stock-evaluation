import 'package:flutter/material.dart';

import '../models/stock_signal.dart';

/// Centralized colors for signal chips. Reused across screens.
class SignalColors {
  static Color forSignal(SignalLevel s, BuildContext context) {
    switch (s) {
      case SignalLevel.strongBuy:
        return const Color(0xFF1B873F);
      case SignalLevel.buy:
        return const Color(0xFF3DB163);
      case SignalLevel.hold:
        return const Color(0xFF6B7280);
      case SignalLevel.sell:
        return const Color(0xFFE0763A);
      case SignalLevel.strongSell:
        return const Color(0xFFD23B3B);
      case SignalLevel.unknown:
        return Theme.of(context).disabledColor;
    }
  }
}

ThemeData buildAppTheme(Brightness brightness) {
  final base = ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorSchemeSeed: const Color(0xFF1F6FEB),
  );
  return base.copyWith(
    appBarTheme: const AppBarTheme(centerTitle: false),
    cardTheme: CardTheme(
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
    ),
  );
}
