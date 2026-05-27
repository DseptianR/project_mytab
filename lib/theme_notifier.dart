import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

// ============================================================
//  GLOBAL THEME NOTIFIER - TABUNGANKU
//  Pilihan tema disimpan ke SharedPreferences agar permanen.
//
//  Setup di main.dart:
//    void main() async {
//      WidgetsFlutterBinding.ensureInitialized();
//      await Firebase.initializeApp(...); // jika pakai Firebase
//      await loadThemePreference();       // ← tambahkan ini
//      runApp(const MyApp());
//    }
// ============================================================

const String _kThemeKey = 'isDarkMode';

/// Global notifier — didengarkan oleh seluruh app
final ValueNotifier<ThemeMode> themeNotifier =
    ValueNotifier(ThemeMode.light);

/// Dipanggil sekali saat app pertama kali buka (di main.dart)
Future<void> loadThemePreference() async {
  final SharedPreferences prefs = await SharedPreferences.getInstance();
  final bool isDark = prefs.getBool(_kThemeKey) ?? false;
  themeNotifier.value = isDark ? ThemeMode.dark : ThemeMode.light;
}

/// Dipanggil setiap kali user ganti tema (di settings_screen.dart)
Future<void> saveThemePreference(ThemeMode mode) async {
  final SharedPreferences prefs = await SharedPreferences.getInstance();
  await prefs.setBool(_kThemeKey, mode == ThemeMode.dark);
}