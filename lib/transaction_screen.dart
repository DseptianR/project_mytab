import 'package:flutter/material.dart';
import 'transaction_data.dart'; // ✅ Global state transaksi

// ============================================================
//  TRANSACTION SCREEN - TABUNGANKU (Dark Mode Ready)
//  Menggunakan globalTransactions agar otomatis update
//  Pemasukan = type 'income', Pengeluaran = type 'expense'
// ============================================================

class TransactionScreen extends StatefulWidget {
  const TransactionScreen({super.key});

  @override
  State<TransactionScreen> createState() => _TransactionScreenState();
}

class _TransactionScreenState extends State<TransactionScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging) setState(() {});
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        // Ikon + / - di AppBar sesuai tab aktif (hanya tampilan)
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: AnimatedBuilder(
              animation: _tabController,
              builder: (context, _) {
                return Icon(
                  _tabController.index == 0
                      ? Icons.add_circle_outline
                      : Icons.remove_circle_outline,
                  size: 26,
                  color: _tabController.index == 0
                      ? const Color(0xFF4CAF72)
                      : const Color(0xFFE53935),
                );
              },
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          _buildMotivationBanner(),
          const SizedBox(height: 16),
          _buildTabBar(isDark),

          // ✅ ValueListenableBuilder: rebuild otomatis saat globalTransactions berubah
          Expanded(
            child: ValueListenableBuilder<List<AppTransaction>>(
              valueListenable: globalTransactions,
              builder: (context, transactions, _) {
                // Filter berdasarkan tipe
                final List<AppTransaction> incomeList =
                    transactions.where((t) => t.type == 'income').toList();
                final List<AppTransaction> expenseList =
                    transactions.where((t) => t.type == 'expense').toList();

                return TabBarView(
                  controller: _tabController,
                  children: [
                    // Tab 0: Pemasukan (Menambah)
                    _buildTransactionList(
                      items: incomeList,
                      type: 'income',
                      isDark: isDark,
                    ),
                    // Tab 1: Pengeluaran (Mengurangi)
                    _buildTransactionList(
                      items: expenseList,
                      type: 'expense',
                      isDark: isDark,
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  // ── MOTIVATION BANNER ─────────────────────────────────────────
  Widget _buildMotivationBanner() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: const Color(0xFF1A2333),
        ),
        padding:
            const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
        child: RichText(
          textAlign: TextAlign.center,
          text: const TextSpan(
            children: [
              TextSpan(
                text: 'NABUNG\nLEBIH\nPENTING\n',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                  height: 1.3,
                  letterSpacing: 1.5,
                ),
              ),
              TextSpan(
                text: 'DARIPADA\nNONGKI',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFFE53935),
                  height: 1.3,
                  letterSpacing: 1.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── TAB BAR ───────────────────────────────────────────────────
  Widget _buildTabBar(bool isDark) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: TabBar(
        controller: _tabController,
        indicatorColor: const Color(0xFF4CAF72),
        indicatorWeight: 2.5,
        labelPadding: EdgeInsets.zero,
        dividerColor: Colors.transparent,
        tabs: [
          _buildTab('Pemasukan', 0),
          _buildTab('Pengeluaran', 1),
        ],
        onTap: (_) => setState(() {}),
      ),
    );
  }

  Widget _buildTab(String label, int index) {
    final Color activeColor =
        index == 0 ? const Color(0xFF4CAF72) : const Color(0xFFE53935);
    return Tab(
      child: AnimatedBuilder(
        animation: _tabController,
        builder: (context, _) {
          final bool isDark =
              Theme.of(context).brightness == Brightness.dark;
          final bool selected = _tabController.index == index;
          return Text(
            label,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: selected
                  ? activeColor
                  : (isDark ? Colors.white38 : Colors.black45),
            ),
          );
        },
      ),
    );
  }

  // ── TRANSACTION LIST ──────────────────────────────────────────
  Widget _buildTransactionList({
    required List<AppTransaction> items,
    required String type,
    required bool isDark,
  }) {
    final bool isIncome = type == 'income';

    // Hitung total dari semua item (gunakan nilai absolut)
    final double total =
        items.fold(0.0, (sum, item) => sum + item.amount.abs());

    final String totalLabel =
        isIncome ? 'Total Pemasukan' : 'Total Pengeluaran';
    final String totalFormatted = isIncome
        ? 'Rp. ${_formatCurrency(total)}'
        : 'Rp. -${_formatCurrency(total)}';
    final Color totalColor =
        isIncome ? const Color(0xFF4CAF72) : const Color(0xFFE53935);

    if (items.isEmpty) {
      return Center(
        child: Text(
          isIncome ? 'Belum ada pemasukan.' : 'Belum ada pengeluaran.',
          style: TextStyle(
            fontSize: 14,
            color: isDark ? Colors.white38 : Colors.black38,
          ),
        ),
      );
    }

    return Column(
      children: [
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            itemCount: items.length,
            separatorBuilder: (_, __) => Divider(
              height: 1,
              color: isDark
                  ? Colors.white12
                  : const Color(0xFFEEEEEE),
            ),
            itemBuilder: (context, index) =>
                _buildTransactionItem(items[index], isDark),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
          child: Column(
            children: [
              Divider(
                  color: isDark ? Colors.white12 : Colors.black12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    totalLabel,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white : Colors.black87,
                    ),
                  ),
                  Text(
                    totalFormatted,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: totalColor,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ── TRANSACTION ITEM ──────────────────────────────────────────
  // title   = nama unit tabungan (misal: iPhone 17 Pro Max)
  // subtitle = catatan deskripsi (misal: nabung dari sisa uang jajan)
  // amount.abs() = nominal rupiah
  Widget _buildTransactionItem(AppTransaction item, bool isDark) {
    final bool isIncome = item.type == 'income';
    final Color iconColor =
        isIncome ? const Color(0xFF4CAF72) : const Color(0xFFE53935);
    final IconData iconData = isIncome ? Icons.check : Icons.remove;

    // Selalu pakai nilai absolut karena expense disimpan negatif
    final double displayAmount = item.amount.abs();
    final String amountText = isIncome
        ? 'Rp. ${_formatCurrency(displayAmount)}'
        : 'Rp. -${_formatCurrency(displayAmount)}';

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Icon(iconData, color: iconColor, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Nominal + warna sesuai tipe
                Text(
                  amountText,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
                const SizedBox(height: 2),
                // Catatan deskripsi dari TabunganManualScreen
                Text(
                  item.subtitle,
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark ? Colors.white54 : Colors.black45,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(),
            icon: Icon(Icons.more_vert,
                color: isDark ? Colors.white38 : Colors.black45,
                size: 20),
            onPressed: () {},
          ),
        ],
      ),
    );
  }

  // ── FORMAT CURRENCY ───────────────────────────────────────────
  String _formatCurrency(double amount) {
    final String raw = amount.toStringAsFixed(0);
    final StringBuffer result = StringBuffer();
    int count = 0;
    for (int i = raw.length - 1; i >= 0; i--) {
      if (count > 0 && count % 3 == 0) result.write('.');
      result.write(raw[i]);
      count++;
    }
    return result.toString().split('').reversed.join('');
  }
}