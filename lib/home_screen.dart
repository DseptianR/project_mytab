import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'transaction_screen.dart';
import 'profile_screen.dart';
import 'settings_screen.dart';
import 'statistik_screen.dart';
import 'transaction_data.dart';    // ✅ globalTransactions + loadTransactions()
import 'notification_screen.dart'; // ✅ globalNotifications + loadNotifications()
import 'exchange_rate_widget.dart';

// ============================================================
//  HOME SCREEN - TABUNGANKU (Dark Mode Ready)
//  - initState memanggil loadTransactions() & loadNotifications()
//    agar data dari Firestore ter-load setiap buka app / balik halaman
//  - Transaksi diambil dari globalTransactions (ValueNotifier)
//  - Ikon lonceng → NotificationScreen + badge jumlah unread
// ============================================================

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int  _selectedIndex = 0;
  bool _isLoading     = true;

  @override
  void initState() {
    super.initState();
    FirebaseAuth.instance.authStateChanges().listen((User? user) {
      if (!mounted) return;
      if (user != null) {
        setState(() => _isLoading = true);
        _loadData();
      } else {
        globalTransactions.value = [];
        globalNotifications.value = [];
        if (mounted) setState(() => _isLoading = false);
      }
    });
  }

  Future<void> _loadData() async {
    try {
      await Future.wait([
        loadTransactions(),
        loadNotifications(),
      ]);
    } catch (e) {
      debugPrint('HomeScreen _loadData error: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _onNavTap(int index) {
    if (index == _selectedIndex) return;
    if (index == 1) {
      Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => const TransactionScreen()))
          .then((_) => setState(() => _selectedIndex = 0));
    } else if (index == 2) {
      Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => const StatistikScreen()))
          .then((_) => setState(() => _selectedIndex = 0));
    } else if (index == 3) {
      Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => const SettingsScreen()))
          .then((_) => setState(() => _selectedIndex = 0));
    } else {
      setState(() => _selectedIndex = index);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: Column(
        children: [
          _buildHeader(context),
          Expanded(
            child: _isLoading
                ? const Center(
                    child: CircularProgressIndicator(color: Color(0xFF4CAF72)),
                  )
                : ValueListenableBuilder<List<AppTransaction>>(
                    valueListenable: globalTransactions,
                    builder: (context, transactions, _) {
                      final Map<String, List<AppTransaction>> grouped = {};
                      for (final t in transactions) {
                        grouped.putIfAbsent(t.date, () => []).add(t);
                      }
                      return Container(
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
                          borderRadius: const BorderRadius.only(
                            topLeft:  Radius.circular(24),
                            topRight: Radius.circular(24),
                          ),
                        ),
                        child: grouped.isEmpty
                            ? Center(
                                child: Text(
                                  'Belum ada transaksi.',
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: isDark ? Colors.white38 : Colors.black38,
                                  ),
                                ),
                              )
                            : ListView(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 20, vertical: 16),
                                children: [
                                  ...grouped.entries.map(
                                    (entry) => Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        _buildDateLabel(entry.key, isDark),
                                        const SizedBox(height: 8),
                                        ...entry.value.map(
                                            (t) => _buildTransactionItem(t, isDark)),
                                        const SizedBox(height: 8),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                      );
                    },
                  ),
          ),
        ],
      ),
      bottomNavigationBar: _buildBottomNavBar(),
    );
  }

  // ── HEADER ────────────────────────────────────────────────────
  Widget _buildHeader(BuildContext context) {
    final double screenHeight = MediaQuery.of(context).size.height;
    return Container(
      // ✅ Sedikit ditinggikan agar muat ExchangeRateWidget
      height: screenHeight * 0.48,
      padding: EdgeInsets.only(
        top:    MediaQuery.of(context).padding.top + 12,
        left:   20,
        right:  20,
        bottom: 16,
      ),
      color: const Color(0xFF4CAF72),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // ── Top bar: notif + profil ──
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              ValueListenableBuilder<List<AppNotification>>(
                valueListenable: globalNotifications,
                builder: (context, notifs, _) {
                  final int unread = notifs.where((n) => !n.isRead).length;
                  return Stack(
                    clipBehavior: Clip.none,
                    children: [
                      IconButton(
                        onPressed: () => Navigator.of(context)
                            .push(MaterialPageRoute(
                                builder: (_) => const NotificationScreen()))
                            .then((_) => setState(() {})),
                        icon: const Icon(
                          Icons.notifications_outlined,
                          color: Colors.black87,
                          size: 26,
                        ),
                      ),
                      if (unread > 0)
                        Positioned(
                          top: 6,
                          right: 6,
                          child: Container(
                            width: 16,
                            height: 16,
                            decoration: const BoxDecoration(
                              color: Color(0xFFE53935),
                              shape: BoxShape.circle,
                            ),
                            child: Center(
                              child: Text(
                                unread > 9 ? '9+' : '$unread',
                                style: const TextStyle(
                                  fontSize: 9,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
              IconButton(
                onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const ProfileScreen())),
                icon: const Icon(
                  Icons.account_circle_outlined,
                  color: Colors.black87,
                  size: 26,
                ),
              ),
            ],
          ),

          // ── Logo tengah ──
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: const [
                  Text(
                    'MYTAB',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 2.0,
                      color: Color(0xFF212121),
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(
                    'TABUNGAN DIGITAL',
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w500,
                      letterSpacing: 3.5,
                      color: Color(0xFF424242),
                    ),
                  ),
                ],
              ),
              Container(
                margin: const EdgeInsets.symmetric(horizontal: 14),
                width: 1.5,
                height: 44,
                color: const Color(0xFF2D2D2D),
              ),
              const Icon(
                Icons.account_balance_wallet_rounded,
                size: 46,
                color: Color(0xFF2D2D2D),
              ),
            ],
          ),

          // ── ✅ Kurs mata uang ──
          const ExchangeRateWidget(),
        ],
      ),
    );
  }

  // ── DATE LABEL ────────────────────────────────────────────────
  Widget _buildDateLabel(String date, bool isDark) => Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 4),
        child: Text(
          date,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: isDark ? Colors.white : Colors.black87,
          ),
        ),
      );

  // ── TRANSACTION ITEM ──────────────────────────────────────────
  Widget _buildTransactionItem(AppTransaction t, bool isDark) {
    final bool   isExpense   = t.type == 'expense';
    final Color  amountColor =
        isExpense ? const Color(0xFFE53935) : const Color(0xFF43A047);
    final String formatted   = _formatCurrency(t.amount.abs());
    final String amountText  = isExpense ? '-$formatted' : '+$formatted';

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          isExpense ? _buildExpenseIcon() : _buildIncomeIcon(),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t.title,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  t.subtitle,
                  style: TextStyle(
                    fontSize: 11,
                    letterSpacing: 0.5,
                    color: isDark ? Colors.white54 : Colors.black45,
                  ),
                ),
              ],
            ),
          ),
          Text(
            amountText,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: amountColor,
            ),
          ),
        ],
      ),
    );
  }

  // ── BOTTOM NAV ────────────────────────────────────────────────
  Widget _buildBottomNavBar() => BottomNavigationBar(
        currentIndex: _selectedIndex,
        onTap: _onNavTap,
        type: BottomNavigationBarType.fixed,
        showSelectedLabels: false,
        showUnselectedLabels: false,
        elevation: 8,
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.home_outlined),
            activeIcon: Icon(Icons.home),
            label: 'Home',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.compare_arrows_outlined),
            activeIcon: Icon(Icons.compare_arrows),
            label: 'Transaksi',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.bar_chart_outlined),
            activeIcon: Icon(Icons.bar_chart),
            label: 'Statistik',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.settings_outlined),
            activeIcon: Icon(Icons.settings),
            label: 'Pengaturan',
          ),
        ],
      );

  // ── ICON WIDGETS ──────────────────────────────────────────────
  Widget _buildExpenseIcon() => Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          border: Border.all(color: const Color(0xFFE53935), width: 2),
          borderRadius: BorderRadius.circular(6),
        ),
        child: const Icon(Icons.remove, color: Color(0xFFE53935), size: 20),
      );

  Widget _buildIncomeIcon() => Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          border: Border.all(color: const Color(0xFF43A047), width: 2),
          borderRadius: BorderRadius.circular(6),
        ),
        child: const Icon(Icons.add, color: Color(0xFF43A047), size: 20),
      );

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