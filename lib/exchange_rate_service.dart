import 'dart:convert';
import 'package:http/http.dart' as http;

// ============================================================
//  EXCHANGE RATE SERVICE
//  Menggunakan API gratis: https://open.er-api.com
//  Tidak butuh API key untuk basic usage (1500 req/bulan gratis)
//
//  Cara pakai:
//    final rates = await ExchangeRateService.fetchRates();
// ============================================================

class ExchangeRate {
  final String currency; // e.g. "USD"
  final double rate;     // kurs terhadap IDR
  final String flag;     // emoji bendera

  const ExchangeRate({
    required this.currency,
    required this.rate,
    required this.flag,
  });
}

class ExchangeRateService {
  static const String _baseUrl =
      'https://open.er-api.com/v6/latest/IDR';

  // Mata uang yang ingin ditampilkan
  static const List<String> _targetCurrencies = [
    'USD', 'EUR', 'SGD', 'JPY', 'MYR', 'GBP', 'SAR',
  ];

  static const Map<String, String> _flags = {
    'USD': '🇺🇸',
    'EUR': '🇪🇺',
    'SGD': '🇸🇬',
    'JPY': '🇯🇵',
    'MYR': '🇲🇾',
    'GBP': '🇬🇧',
    'SAR': '🇸🇦',
  };

  /// Fetch kurs terbaru. Return list ExchangeRate (nilai = 1 IDR → currency).
  /// Untuk tampilkan "1 USD = Rp X", balik: 1 / rate.
  static Future<List<ExchangeRate>> fetchRates() async {
    try {
      final response = await http
          .get(Uri.parse(_baseUrl))
          .timeout(const Duration(seconds: 10));

      if (response.statusCode != 200) {
        throw Exception('HTTP ${response.statusCode}');
      }

      final Map<String, dynamic> json = jsonDecode(response.body);
      if (json['result'] != 'success') {
        throw Exception('API error: ${json['error-type']}');
      }

      final Map<String, dynamic> rates = json['rates'];
      final List<ExchangeRate> result = [];

      for (final currency in _targetCurrencies) {
        final rawRate = rates[currency];
        if (rawRate != null) {
          result.add(ExchangeRate(
            currency: currency,
            rate: (rawRate as num).toDouble(),
            flag: _flags[currency] ?? '🏳️',
          ));
        }
      }

      return result;
    } catch (e) {
      throw Exception('Gagal mengambil kurs: $e');
    }
  }

  /// Format: "1 USD = Rp 16.250"
  static String formatToIDR(ExchangeRate rate) {
    // rate = 1 IDR → currency, jadi 1 currency = 1/rate IDR
    final double idrPerUnit = 1.0 / rate.rate;
    return 'Rp ${_formatNumber(idrPerUnit)}';
  }

  static String _formatNumber(double value) {
    if (value >= 1000) {
      return value
          .toStringAsFixed(0)
          .replaceAllMapped(
            RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'),
            (m) => '${m[1]}.',
          );
    } else if (value >= 1) {
      return value.toStringAsFixed(2);
    } else {
      return value.toStringAsFixed(4);
    }
  }
}