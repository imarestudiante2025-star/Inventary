import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Tasa del dólar paralelo (Bs por 1 USD). Editable y persistente.
class ExchangeRate {
  static const double defaultRate = 12.32;
  static const String _key = 'usd_paralelo_rate';

  static final ValueNotifier<double> notifier = ValueNotifier(defaultRate);

  static double get value => notifier.value;

  static Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      notifier.value = prefs.getDouble(_key) ?? defaultRate;
    } catch (_) {
      notifier.value = defaultRate;
    }
  }

  static Future<void> set(double rate) async {
    if (rate <= 0) return;
    notifier.value = rate;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_key, rate);
    } catch (_) {}
  }
}

String _group(double v) {
  final fixed = v.abs().toStringAsFixed(2);
  final parts = fixed.split('.');
  final intPart = parts[0];
  final buf = StringBuffer();
  for (int i = 0; i < intPart.length; i++) {
    final fromEnd = intPart.length - i;
    buf.write(intPart[i]);
    if (fromEnd > 1 && fromEnd % 3 == 1) buf.write('.');
  }
  return '${v < 0 ? '-' : ''}${buf.toString()},${parts[1]}';
}

/// 110.88 -> "Bs 110,88"
String formatBs(double v) => 'Bs ${_group(v)}';

/// Convierte USD a Bs con la tasa actual y lo formatea.
String formatBsFromUsd(double usd, [double? rate]) =>
    formatBs(usd * (rate ?? ExchangeRate.value));

/// 9 -> "\$ 9,00"
String formatUsd(double v) => '\$ ${_group(v)}';