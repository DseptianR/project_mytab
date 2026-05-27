import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'saving_goal_service.dart';
import 'settings_screen.dart';
import 'tambah_tabungan_screen.dart';
import 'edit_tabungan_screen.dart';
import 'tabungan_manual_screen.dart';
import 'notification_screen.dart';

// ============================================================
//  STATISTIK MENABUNG SCREEN - TABUNGANKU (Firebase Ready)
//  Semua data disimpan ke Firestore via SavingGoalService.
//  Alur:
//   - initState      → loadAll() dari Firestore
//   - Tambah goal    → addGoal() ke Firestore
//   - Edit goal      → updateGoal() ke Firestore
//   - Hapus goal     → deleteGoal() dari Firestore
//   - Manual (±)     → updateCollectedAmount() ke Firestore
// ============================================================

// ============================================================
//  SAVING GOAL MODEL
// ============================================================
class SavingGoal {
  /// id = Firestore document ID (null sebelum disimpan pertama kali)
  final String? id;
  final String title;
  final DateTime? lastIncrementedDate;
  final String? imageUrl;
  final String? localImagePath;
  final String? imageBase64;
  final double targetAmount;
  final double collectedAmount;
  final int savingPerPeriod;
  final String rencana;
  final String createdDate;
  final String estimasiDate;
  final bool isCompleted;

  const SavingGoal({
    this.id,
    required this.title,
    this.imageUrl,
    this.localImagePath,
    this.imageBase64,
    this.lastIncrementedDate,
    required this.targetAmount,
    required this.collectedAmount,
    required this.savingPerPeriod,
    required this.rencana,
    required this.createdDate,
    required this.estimasiDate,
    this.isCompleted = false,
  });

  double get progressPercent =>
      (collectedAmount / targetAmount).clamp(0.0, 1.0);
  double get remaining => targetAmount - collectedAmount;

  // ── Serialize ke Firestore ─────────────────────────────────────
  Map<String, dynamic> toMap() => {
        'title': title,
        'imageUrl': imageUrl,
        'localImagePath': localImagePath,
        'imageBase64': imageBase64,
        'targetAmount': targetAmount,
        'collectedAmount': collectedAmount,
        'savingPerPeriod': savingPerPeriod,
        'rencana': rencana,
        'createdDate': createdDate,
        'estimasiDate': estimasiDate,
        'isCompleted': isCompleted,
        'lastIncrementedDate': lastIncrementedDate?.toIso8601String(),
      };

  // ── Deserialize dari Firestore ─────────────────────────────────
  factory SavingGoal.fromMap(String id, Map<String, dynamic> map) => SavingGoal(
        id: id,
        title: (map['title'] as String?) ?? '',
        imageUrl: map['imageUrl'] as String?,
        localImagePath: map['localImagePath'] as String?,
        imageBase64: map['imageBase64'] as String?,
        targetAmount: (map['targetAmount'] as num).toDouble(),
        collectedAmount: (map['collectedAmount'] as num).toDouble(),
        savingPerPeriod: (map['savingPerPeriod'] as num).toInt(),
        rencana: (map['rencana'] as String?) ?? 'Mingguan',
        createdDate: (map['createdDate'] as String?) ?? '',
        estimasiDate: (map['estimasiDate'] as String?) ?? '',
        isCompleted: (map['isCompleted'] as bool?) ?? false,
        lastIncrementedDate: map['lastIncrementedDate'] != null
        ? DateTime.tryParse(map['lastIncrementedDate'] as String)
        : null,
      );

  // ── CopyWith untuk update sebagian field ──────────────────────
  SavingGoal copyWith({
    String? id,
    String? title,
    String? imageUrl,
    String? localImagePath,
    String? imageBase64,
    double? targetAmount,
    double? collectedAmount,
    int? savingPerPeriod,
    String? rencana,
    String? createdDate,
    String? estimasiDate,
    bool? isCompleted,
    DateTime? lastIncrementedDate,
  }) =>
      SavingGoal(
        id: id ?? this.id,
        title: title ?? this.title,
        imageUrl: imageUrl ?? this.imageUrl,
        localImagePath: localImagePath ?? this.localImagePath,
        imageBase64: imageBase64 ?? this.imageBase64,
        targetAmount: targetAmount ?? this.targetAmount,
        collectedAmount: collectedAmount ?? this.collectedAmount,
        savingPerPeriod: savingPerPeriod ?? this.savingPerPeriod,
        rencana: rencana ?? this.rencana,
        createdDate: createdDate ?? this.createdDate,
        estimasiDate: estimasiDate ?? this.estimasiDate,
        isCompleted: isCompleted ?? this.isCompleted,
        lastIncrementedDate: lastIncrementedDate ?? this.lastIncrementedDate,
      );
}

// ============================================================
//  WIDGET UTAMA
// ============================================================
class StatistikScreen extends StatefulWidget {
  const StatistikScreen({super.key});

  @override
  State<StatistikScreen> createState() => _StatistikScreenState();
}

class _StatistikScreenState extends State<StatistikScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  List<SavingGoal> _goals = [];
  bool _isLoading = true;
  bool _isLoggedIn = false; // ← track status login user

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(() {
      if (mounted) setState(() {});
    });

    // ✅ Listen ke perubahan status login.
    // Saat login → load data. Saat logout → kosongkan list.
    FirebaseAuth.instance.authStateChanges().listen((User? user) {
      if (!mounted) return;
      if (user != null) {
        setState(() {
          _isLoggedIn = true;
          _isLoading = true;
        });
        _loadGoals();
      } else {
        setState(() {
          _isLoggedIn = false;
          _isLoading = false;
          _goals = [];
        });
      }
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  // ── LOAD DARI FIREBASE ─────────────────────────────────────────
  Future<void> _loadGoals() async {
    try {
      await SavingGoalService.autoIncrementGoals();
      final List<SavingGoal> goals = await SavingGoalService.loadAll();
      if (!mounted) return;
      setState(() {
        _goals = goals;
        _isLoading = false;
      });
      _kirimPengingatHarian();
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      _showSnack('Gagal memuat data tabungan: $e', isError: true);
    }
  }

  // ── PENGINGAT HARIAN ───────────────────────────────────────────
  void _kirimPengingatHarian() {
    final List<SavingGoal> aktif =
        _goals.where((g) => !g.isCompleted).toList();
    for (final goal in aktif) {
      addDailyReminder(
        namaGoal: goal.title,
        progressPersen: goal.progressPercent * 100,
        sisaAmount: goal.remaining,
      );
    }
  }

  // ── BUKA HALAMAN TAMBAH GOAL ───────────────────────────────────
  Future<void> _bukaHalamanTambah() async {
    final SavingGoal? newGoal = await Navigator.of(context).push<SavingGoal>(
      MaterialPageRoute(builder: (_) => const TambahTabunganScreen()),
    );
    if (!mounted || newGoal == null) return;

    try {
      // ✅ Simpan ke Firestore, dapatkan docId
      final String docId = await SavingGoalService.addGoal(newGoal);
      if (!mounted) return;

      // Tambah ke list lokal dengan id dari Firestore
      setState(() => _goals.add(newGoal.copyWith(id: docId)));

      // ✅ Notifikasi goal baru
      addGoalNotification(
        namaGoal: newGoal.title,
        target: newGoal.targetAmount,
      );
    } catch (e) {
      if (!mounted) return;
      _showSnack('Gagal menyimpan tabungan: $e', isError: true);
    }
  }

  // ── BUKA HALAMAN EDIT GOAL ─────────────────────────────────────
  Future<void> _bukaHalamanEdit(SavingGoal goal) async {
    final int idx = _goals.indexOf(goal);
    if (idx == -1) return;

    final result = await Navigator.of(context).push<Map<String, dynamic>>(
      MaterialPageRoute(
        builder: (_) => EditTabunganScreen(goal: goal, goalIndex: idx),
      ),
    );
    if (!mounted || result == null) return;

    final SavingGoal updatedGoal = result['goal'] as SavingGoal;
    final int goalIndex = result['index'] as int;

    // ✅ Pertahankan id Firestore dari goal lama
    final SavingGoal goalWithId = updatedGoal.copyWith(id: goal.id);

    try {
      await SavingGoalService.updateGoal(goalWithId);
      if (!mounted) return;
      setState(() => _goals[goalIndex] = goalWithId);
      _showSnack('Tabungan berhasil diperbarui!');
    } catch (e) {
      if (!mounted) return;
      _showSnack('Gagal memperbarui tabungan: $e', isError: true);
    }
  }

  // ── HAPUS GOAL ─────────────────────────────────────────────────
  void _hapusGoal(SavingGoal goal) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF2A2A2A) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFFE53935).withOpacity(0.12),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.delete_outline,
                  color: Color(0xFFE53935), size: 22),
            ),
            const SizedBox(width: 10),
            Text(
              'Hapus Tabungan',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
          ],
        ),
        content: Text(
          'Yakin ingin menghapus tabungan\n"${goal.title}"?\n\nData yang dihapus tidak bisa dikembalikan.',
          style: TextStyle(
            fontSize: 13,
            height: 1.5,
            color: isDark ? Colors.white60 : Colors.black54,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              'Batal',
              style: TextStyle(
                  color: isDark ? Colors.white54 : Colors.black45),
            ),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              try {
                // ✅ Hapus dari Firestore
                if (goal.id != null) {
                  await SavingGoalService.deleteGoal(goal.id!);
                }
                if (!mounted) return;
                setState(() => _goals.remove(goal));
                _showSnack('"${goal.title}" berhasil dihapus', isError: true);
              } catch (e) {
                if (!mounted) return;
                _showSnack('Gagal menghapus tabungan: $e', isError: true);
              }
            },
            child: const Text(
              'Hapus',
              style: TextStyle(
                color: Color(0xFFE53935),
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── BUKA HALAMAN MANUAL TABUNGAN ──────────────────────────────
  Future<void> _bukaHalamanManual() async {
    final List<MapEntry<int, SavingGoal>> activeGoals = [];
    for (int i = 0; i < _goals.length; i++) {
      if (!_goals[i].isCompleted) activeGoals.add(MapEntry(i, _goals[i]));
    }

    final ManualResult? result =
        await Navigator.of(context).push<ManualResult>(
      MaterialPageRoute(
        builder: (_) => TabunganManualScreen(activeGoals: activeGoals),
      ),
    );
    if (!mounted || result == null) return;

    final SavingGoal oldGoal = _goals[result.goalIndex];
    final double newCollected =
        (oldGoal.collectedAmount + result.deltaAmount)
            .clamp(0.0, oldGoal.targetAmount);
    final bool nowCompleted = newCollected >= oldGoal.targetAmount;

    try {
      // ✅ Update collectedAmount di Firestore
      if (oldGoal.id != null) {
        await SavingGoalService.updateCollectedAmount(
          oldGoal.id!,
          newCollected,
          nowCompleted,
          oldGoal.lastIncrementedDate,
        );
      }
      if (!mounted) return;

      setState(() {
        _goals[result.goalIndex] = oldGoal.copyWith(
          collectedAmount: newCollected,
          isCompleted: nowCompleted,
        );
      });

      _showSnack(
        result.deltaAmount >= 0
            ? 'Tabungan bertambah Rp. ${_fmt(result.deltaAmount)}!'
            : 'Tabungan berkurang Rp. ${_fmt(result.deltaAmount.abs())}!',
        isError: result.deltaAmount < 0,
      );
    } catch (e) {
      if (!mounted) return;
      _showSnack('Gagal update tabungan: $e', isError: true);
    }
  }

  // ── SNACKBAR HELPER ───────────────────────────────────────────
  void _showSnack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor:
          isError ? const Color(0xFFE53935) : const Color(0xFF2E7D32),
      behavior: SnackBarBehavior.floating,
      shape:
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      duration: const Duration(seconds: 2),
    ));
  }

  // ── BUILD ──────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;

    final List<SavingGoal> inProgress =
        _goals.where((g) => !g.isCompleted).toList();
    final List<SavingGoal> completed =
        _goals.where((g) => g.isCompleted).toList();

    return Scaffold(
      backgroundColor: const Color(0xFF4CAF72),
      appBar: AppBar(
        backgroundColor: const Color(0xFF4CAF72),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.black87),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: const Text(
          'Statistik Menabung',
          style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: Colors.black87),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings_outlined, color: Colors.black87),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const SettingsScreen()),
            ),
          ),
        ],
      ),
      // ✅ Belum login: tampilkan pesan kosong, tombol dinonaktifkan
      body: !_isLoggedIn
          ? _buildNotLoggedInState()
          : _isLoading
          ? const Center(
              child: CircularProgressIndicator(color: Colors.white))
          : Column(
              children: [
                _buildTabBar(),
                Expanded(
                  child: TabBarView(
                    controller: _tabController,
                    children: [
                      _buildGoalList(inProgress, isDark,
                          isCompleted: false),
                      _buildGoalList(completed, isDark,
                          isCompleted: true),
                    ],
                  ),
                ),
                _buildBottomButtons(isDark),
              ],
            ),
    );
  }

  // ── EMPTY STATE: BELUM LOGIN ──────────────────────────────────
  /// Tampil saat user belum login. Beri tahu user untuk login dulu
  /// di tab Profil agar data tabungan bisa dimuat.
  Widget _buildNotLoggedInState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.2),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.lock_outline_rounded,
                size: 56,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 24),
            const Text(
              'Belum Login',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Login dengan akun Google di tab Profil\nuntuk melihat dan mengelola tabunganmu.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                height: 1.6,
                color: Colors.white70,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── TAB BAR ───────────────────────────────────────────────────
  Widget _buildTabBar() {
    return TabBar(
      controller: _tabController,
      indicatorColor: Colors.black87,
      indicatorWeight: 2.5,
      dividerColor: Colors.transparent,
      labelPadding: EdgeInsets.zero,
      tabs: [_buildTab('In progress', 0), _buildTab('Complete', 1)],
    );
  }

  Widget _buildTab(String label, int index) {
    return AnimatedBuilder(
      animation: _tabController,
      builder: (context, _) {
        final bool selected = _tabController.index == index;
        return Tab(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: selected ? Colors.black87 : Colors.black45,
            ),
          ),
        );
      },
    );
  }

  // ── DAFTAR GOAL ───────────────────────────────────────────────
  Widget _buildGoalList(List<SavingGoal> goals, bool isDark,
      {required bool isCompleted}) {
    if (goals.isEmpty) {
      return Center(
        child: Text(
          isCompleted
              ? 'Belum ada tabungan selesai'
              : 'Belum ada tabungan aktif',
          style: const TextStyle(color: Colors.black54, fontSize: 14),
        ),
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      itemCount: goals.length,
      itemBuilder: (context, i) =>
          _buildGoalCard(goals[i], isDark, isCompleted, i),
    );
  }

  // ── KARTU GOAL ────────────────────────────────────────────────
  Widget _buildGoalCard(
      SavingGoal goal, bool isDark, bool isCompleted, int listIndex) {
    final Color cardBg = isDark ? const Color(0xFF2A2A2A) : Colors.white;
    final Color textMain = isDark ? Colors.white : Colors.black87;
    final Color textSub = isDark ? Colors.white60 : Colors.black54;
    final int pct = (goal.progressPercent * 100).round();

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.08),
              blurRadius: 10,
              offset: const Offset(0, 4))
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header: judul + tombol edit / ikon selesai
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(goal.title,
                      style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: textMain)),
                ),
                if (!isCompleted)
                  _buildEditButton(goal)
                else
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.check_circle_rounded,
                          color: Color(0xFF4CAF72), size: 22),
                      const SizedBox(width: 8),
                      GestureDetector(
                        onTap: () => _hapusGoal(goal),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color:
                                const Color(0xFFE53935).withOpacity(0.10),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                                color: const Color(0xFFE53935), width: 1),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: const [
                              Icon(Icons.delete_outline,
                                  size: 13, color: Color(0xFFE53935)),
                              SizedBox(width: 4),
                              Text('Hapus',
                                  style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFFE53935))),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
            const SizedBox(height: 12),

            // Gambar
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: _buildImage(goal),
            ),
            const SizedBox(height: 14),

            // Target harga + persentase
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Rp. ${_fmt(goal.targetAmount)}',
                        style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                            color: textMain)),
                    const SizedBox(height: 2),
                    Text(
                        'Rp. ${_fmt(goal.savingPerPeriod.toDouble())}/${goal.rencana.toLowerCase()}',
                        style: TextStyle(fontSize: 11, color: textSub)),
                  ],
                ),
                Text('$pct%',
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: textSub)),
              ],
            ),
            const SizedBox(height: 10),

            // Progress bar
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: goal.progressPercent,
                backgroundColor:
                    isDark ? Colors.white12 : Colors.grey.shade200,
                valueColor: const AlwaysStoppedAnimation<Color>(
                    Color(0xFF4CAF72)),
                minHeight: 5,
              ),
            ),
            const SizedBox(height: 12),

            Text('Dibuat: ${goal.createdDate}',
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: textMain)),
            const SizedBox(height: 2),
            Text('Estimasi: ${goal.estimasiDate}',
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: textMain)),

            // Dikumpulkan & Tersisa (hanya In Progress)
            if (!isCompleted) ...[
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _buildAmountBadge('Dikumpulkan', goal.collectedAmount,
                      const Color(0xFF4CAF72), isDark),
                  _buildAmountBadge('Yang Tersisa', goal.remaining,
                      const Color(0xFFE53935), isDark),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ── IMAGE ─────────────────────────────────────────────────────
  Widget _buildImage(SavingGoal goal) {
    // 1. URL dari Cloudinary (prioritas utama — persistent)
    if (goal.imageUrl != null && goal.imageUrl!.isNotEmpty) {
      return Image.network(
        goal.imageUrl!,
        height: 130,
        width: double.infinity,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => _imagePlaceholder(),
      );
    }
    // 2. Base64 (legacy — data lama yang tersimpan sebelumnya)
    if (goal.imageBase64 != null && goal.imageBase64!.isNotEmpty) {
      try {
        final bytes = base64Decode(goal.imageBase64!);
        return Image.memory(
          bytes,
          height: 130,
          width: double.infinity,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => _imagePlaceholder(),
        );
      } catch (_) {
        return _imagePlaceholder();
      }
    }
    return _imagePlaceholder();
  }

  Widget _imagePlaceholder() {
    return Container(
      height: 130,
      color: Colors.grey.shade200,
      child:
          const Icon(Icons.image_not_supported, size: 48, color: Colors.grey),
    );
  }

  // ── TOMBOL EDIT & HAPUS ───────────────────────────────────────
  Widget _buildEditButton(SavingGoal goal) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onTap: () => _bukaHalamanEdit(goal),
          child: Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xFF4CAF72).withOpacity(0.12),
              borderRadius: BorderRadius.circular(20),
              border:
                  Border.all(color: const Color(0xFF4CAF72), width: 1),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: const [
                Icon(Icons.edit, size: 13, color: Color(0xFF4CAF72)),
                SizedBox(width: 4),
                Text('Edit',
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF4CAF72))),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        GestureDetector(
          onTap: () => _hapusGoal(goal),
          child: Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: const Color(0xFFE53935).withOpacity(0.10),
              borderRadius: BorderRadius.circular(20),
              border:
                  Border.all(color: const Color(0xFFE53935), width: 1),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: const [
                Icon(Icons.delete_outline,
                    size: 13, color: Color(0xFFE53935)),
                SizedBox(width: 4),
                Text('Hapus',
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFFE53935))),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ── BADGE NOMINAL ─────────────────────────────────────────────
  Widget _buildAmountBadge(
      String label, double amount, Color color, bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: TextStyle(
                fontSize: 11,
                color: isDark ? Colors.white54 : Colors.black54)),
        const SizedBox(height: 4),
        Container(
          padding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
              color: color.withOpacity(0.12),
              borderRadius: BorderRadius.circular(8)),
          child: Text('Rp. ${_fmt(amount)}',
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: color)),
        ),
      ],
    );
  }

  // ── TOMBOL BAWAH: MANUAL & TAMBAH ─────────────────────────────
  Widget _buildBottomButtons(bool isDark) {
    return Container(
      color: const Color(0xFF4CAF72),
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 12,
        bottom: MediaQuery.of(context).padding.bottom + 12,
      ),
      child: Row(
        children: [
          Expanded(
            child: _buildBtn(
              label: '+ Manual',
              onTap: _bukaHalamanManual,
              outlined: true,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _buildBtn(
              label: '+ Tambah',
              onTap: _bukaHalamanTambah,
              outlined: false,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBtn({
    required String label,
    required VoidCallback onTap,
    required bool outlined,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 46,
        decoration: BoxDecoration(
          color: outlined ? Colors.transparent : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border:
              outlined ? Border.all(color: Colors.white, width: 1.5) : null,
        ),
        child: Center(
          child: Text(label,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: outlined ? Colors.white : const Color(0xFF4CAF72),
              )),
        ),
      ),
    );
  }

  // ── FORMAT CURRENCY ───────────────────────────────────────────
  String _fmt(double amount) {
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