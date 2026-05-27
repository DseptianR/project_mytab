import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'statistik_screen.dart';
import 'transaction_data.dart';    // ← addTransaction + AppTransaction
import 'notification_screen.dart'; // ← addManualNotification + addCompletedNotification

class SavingGoalService {
  static String get _uid {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw Exception('User belum login');
    return user.uid;
  }

  static CollectionReference<Map<String, dynamic>> get _col =>
      FirebaseFirestore.instance
          .collection('users')
          .doc(_uid)
          .collection('saving_goals');

  static Future<List<SavingGoal>> loadAll() async {
    if (FirebaseAuth.instance.currentUser == null) return [];
    final snap =
        await _col.orderBy('createdTimestamp', descending: false).get();
    return snap.docs
        .map((doc) => SavingGoal.fromMap(doc.id, doc.data()))
        .toList();
  }

  static Future<String> addGoal(SavingGoal goal) async {
    final data = goal.toMap();
    data['createdTimestamp'] = DateTime.now().millisecondsSinceEpoch;
    final ref = await _col.add(data);
    return ref.id;
  }

  static Future<void> updateGoal(SavingGoal goal) async {
    if (goal.id == null || goal.id!.isEmpty) return;
    await _col.doc(goal.id).update(goal.toMap());
  }

  static Future<void> deleteGoal(String id) async {
    await _col.doc(id).delete();
  }

  static Future<void> updateCollectedAmount(
    String id,
    double collectedAmount,
    bool isCompleted,
    DateTime? lastIncrementedDate,
  ) async {
    await _col.doc(id).update({
      'collectedAmount': collectedAmount,
      'isCompleted': isCompleted,
      'lastIncrementedDate': lastIncrementedDate?.toIso8601String(),
    });
  }

  // ── AUTO INCREMENT ─────────────────────────────────────────────
  // Selain update saldo, sekarang juga:
  // ✅ Catat ke riwayat transaksi → muncul di HomeScreen & TransactionScreen
  // ✅ Kirim notifikasi in-app → muncul di NotificationScreen
  static Future<void> autoIncrementGoals() async {
    if (FirebaseAuth.instance.currentUser == null) return;

    final List<SavingGoal> goals = await loadAll();
    final DateTime now = DateTime.now();

    for (final goal in goals) {
      if (goal.isCompleted) continue;

      final DateTime? last = goal.lastIncrementedDate;
      int periods = 0;

      if (last == null) {
        periods = 1;
      } else {
        switch (goal.rencana.toLowerCase()) {
          case 'harian':
            periods = now.difference(last).inDays;
            break;
          case 'mingguan':
            periods = now.difference(last).inDays ~/ 7;
            break;
          case 'bulanan':
            int months =
                (now.year - last.year) * 12 + (now.month - last.month);
            if (now.day < last.day) months = (months - 1).clamp(0, 9999);
            periods = months;
            break;
        }
      }

      if (periods <= 0) continue;

      final double added = goal.savingPerPeriod.toDouble() * periods;
      final double newCollected =
          (goal.collectedAmount + added).clamp(0.0, goal.targetAmount);
      final bool done = newCollected >= goal.targetAmount;
      final double progressPersen =
          (newCollected / goal.targetAmount * 100).clamp(0.0, 100.0);
      final String keterangan =
          'Tabungan otomatis ${goal.rencana.toLowerCase()} '
          '($periods periode x Rp. ${_fmt(goal.savingPerPeriod.toDouble())})';

      // Jalankan paralel: update Firestore + catat transaksi + kirim notif
      await Future.wait([
        updateCollectedAmount(goal.id!, newCollected, done, now),
        addTransaction(AppTransaction(
          title:    goal.title,
          subtitle: keterangan,
          amount:   added,
          date:     formatTodayDate(),
          type:     'income',
        )),
        addManualNotification(
          unitNama:       goal.title,
          nominal:        added,
          isTambah:       true,
          catatan:        keterangan,
          progressPersen: progressPersen,
        ),
        if (done)
          addCompletedNotification(
            namaGoal: goal.title,
            total:    newCollected,
          ),
      ]);
    }
  }

  static String _fmt(double amount) {
    final raw = amount.toStringAsFixed(0);
    final buf = StringBuffer();
    int count = 0;
    for (int i = raw.length - 1; i >= 0; i--) {
      if (count > 0 && count % 3 == 0) buf.write('.');
      buf.write(raw[i]);
      count++;
    }
    return buf.toString().split('').reversed.join('');
  }
}