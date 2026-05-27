import 'package:flutter/material.dart';
import 'exchange_rate_service.dart';

// ============================================================
//  EXCHANGE RATE WIDGET
//  Tempel widget ini di HomeScreen._buildHeader() atau
//  di mana pun kamu mau tampilkan kurs.
//
//  Contoh pemakaian di dalam Column / Stack:
//    const ExchangeRateWidget(),
// ============================================================

class ExchangeRateWidget extends StatefulWidget {
  const ExchangeRateWidget({super.key});

  @override
  State<ExchangeRateWidget> createState() => _ExchangeRateWidgetState();
}

class _ExchangeRateWidgetState extends State<ExchangeRateWidget> {
  List<ExchangeRate> _rates = [];
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() { _isLoading = true; _error = null; });
    try {
      final rates = await ExchangeRateService.fetchRates();
      if (mounted) setState(() { _rates = rates; _isLoading = false; });
    } catch (e) {
      if (mounted) setState(() { _error = e.toString(); _isLoading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const SizedBox(
        height: 48,
        child: Center(
          child: SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: Colors.white70,
            ),
          ),
        ),
      );
    }

    if (_error != null) {
      return GestureDetector(
        onTap: _load,
        child: const Padding(
          padding: EdgeInsets.symmetric(vertical: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.refresh, size: 14, color: Colors.white70),
              SizedBox(width: 4),
              Text(
                'Gagal memuat kurs. Tap untuk coba lagi.',
                style: TextStyle(fontSize: 11, color: Colors.white70),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Label
        Row(
          children: [
            const Icon(Icons.currency_exchange, size: 12, color: Colors.black54),
            const SizedBox(width: 4),
            const Text(
              'Kurs Hari Ini',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: Colors.black54,
                letterSpacing: 0.5,
              ),
            ),
            const Spacer(),
            GestureDetector(
              onTap: _load,
              child: const Icon(Icons.refresh, size: 14, color: Colors.black45),
            ),
          ],
        ),
        const SizedBox(height: 8),

        // Scrollable horizontal kurs cards
        SizedBox(
          height: 56,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _rates.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (context, i) {
              final rate = _rates[i];
              return _RateCard(rate: rate);
            },
          ),
        ),
      ],
    );
  }
}

class _RateCard extends StatelessWidget {
  final ExchangeRate rate;
  const _RateCard({required this.rate});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white24, width: 0.5),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(rate.flag, style: const TextStyle(fontSize: 13)),
              const SizedBox(width: 4),
              Text(
                rate.currency,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: Colors.black87,
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            ExchangeRateService.formatToIDR(rate),
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: Colors.black54,
            ),
          ),
        ],
      ),
    );
  }
}