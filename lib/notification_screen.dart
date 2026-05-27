import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart'; // Add this import
import 'notification_service.dart'; // Import the local notification service

// ============================================================
//  NOTIFICATION SCREEN - TABUNGANKU (Dark Mode Ready)
//  Data disimpan ke Firestore koleksi 'notifications'
//
//  Notifikasi muncul otomatis dari:
//  1. addManualNotification()    → saat user tambah/kurang di TabunganManualScreen
//  2. addGoalNotification()      → saat user tambah tabungan baru di StatistikScreen
//  3. addCompletedNotification() → saat tabungan selesai / 100%
//  4. addDailyReminder()         → pengingat harian progress tabungan
// ============================================================

// ── TIPE NOTIFIKASI ──────────────────────────────────────────
enum NotifType {
  manual,    // Tambah / kurang tabungan manual
  newGoal,   // Tabungan baru ditambahkan
  completed, // Tabungan selesai 100%
  reminder,  // Pengingat harian
  security,  // Keamanan / sistem
}

// ── HELPER: string ↔ enum ────────────────────────────────────
NotifType _notifTypeFromString(String? s) {
  switch (s) {
    case 'manual':    return NotifType.manual;
    case 'newGoal':   return NotifType.newGoal;
    case 'completed': return NotifType.completed;
    case 'security':  return NotifType.security;
    default:          return NotifType.reminder;
  }
}

String _notifTypeToString(NotifType t) {
  switch (t) {
    case NotifType.manual:    return 'manual';
    case NotifType.newGoal:   return 'newGoal';
    case NotifType.completed: return 'completed';
    case NotifType.security:  return 'security';
    case NotifType.reminder:  return 'reminder';
  }
}

// ── MODEL NOTIFIKASI ─────────────────────────────────────────
class AppNotification {
  final String?   id;        // Firestore document ID
  final String    title;
  final String    body;
  final NotifType type;
  final DateTime  createdAt;
  bool            isRead;

  AppNotification({
    this.id,
    required this.title,
    required this.body,
    required this.type,
    required this.createdAt,
    this.isRead = false,
  });

  Map<String, dynamic> toMap() => {
    'title':     title,
    'body':      body,
    'type':      _notifTypeToString(type),
    'createdAt': createdAt.toIso8601String(),
    'isRead':    isRead,
  };

  factory AppNotification.fromMap(String id, Map<String, dynamic> map) =>
      AppNotification(
        id:        id,
        title:     (map['title']  as String?) ?? '',
        body:      (map['body']   as String?) ?? '',
        type:      _notifTypeFromString(map['type'] as String?),
        createdAt: map['createdAt'] != null
            ? DateTime.tryParse(map['createdAt'] as String) ?? DateTime.now()
            : DateTime.now(),
        isRead:    (map['isRead'] as bool?) ?? false,
      );
}

// ── FIRESTORE COLLECTION ──────────────────────────────────────
/// Koleksi notifikasi milik user yang sedang login.
/// Return null jika belum login.
CollectionReference<Map<String, dynamic>>? _notifCol() {
  final uid = FirebaseAuth.instance.currentUser?.uid;
  if (uid == null) return null;
  return FirebaseFirestore.instance
      .collection('users')
      .doc(uid)
      .collection('notifications');
}

// ── GLOBAL NOTIFIER ──────────────────────────────────────────
final ValueNotifier<List<AppNotification>> globalNotifications =
    ValueNotifier<List<AppNotification>>([]);

// ── LOAD DARI FIRESTORE ───────────────────────────────────────
/// Dipanggil di HomeScreen saat login agar data ter-load
Future<void> loadNotifications() async {
  final col = _notifCol();
  if (col == null) {
    globalNotifications.value = [];
    return;
  }
  final snap = await col
      .orderBy('createdTimestamp', descending: true)
      .get();
  globalNotifications.value = snap.docs
      .map((doc) => AppNotification.fromMap(doc.id, doc.data()))
      .toList();
}

// ── PUSH NOTIFIKASI (simpan ke Firestore + update lokal) ──────
Future<void> _pushNotif(AppNotification notif) async {
  final col = _notifCol();
  if (col == null) return; // Belum login, abaikan
  final data = notif.toMap();
  data['createdTimestamp'] = DateTime.now().millisecondsSinceEpoch;
  final ref = await col.add(data);
  final saved = AppNotification.fromMap(ref.id, notif.toMap());
  globalNotifications.value = [saved, ...globalNotifications.value];
}

// ── FUNGSI TAMBAH NOTIFIKASI ──────────────────────────────────

/// Dipanggil dari TabunganManualScreen saat user klik Save
Future<void> addManualNotification({
  required String unitNama,
  required double nominal,
  required bool   isTambah,
  required String catatan,
  required double progressPersen,
}) async {
  await _pushNotif(AppNotification(
    title: isTambah ? 'Tabungan Bertambah 💰' : 'Tabungan Berkurang 📤',
    body:
        '$unitNama ${isTambah ? 'ditambahkan' : 'dikurangi'} sebesar Rp.${_fmtCurrency(nominal)}.\n'
        'Catatan: $catatan\n'
        'Progress: ${progressPersen.toStringAsFixed(1)}%',
    type:      NotifType.manual,
    createdAt: DateTime.now(),
  ));

  // Juga tampilkan notifikasi lokal
  if (isTambah) {
    await notifService.notifTabunganBertambah(
      namaGoal: unitNama,
      nominal: nominal,
      progressPersen: progressPersen,
    );
  } else {
    await notifService.notifTabunganBerkurang(
      namaGoal: unitNama,
      nominal: nominal,
      progressPersen: progressPersen,
    );
  }
}

/// Dipanggil dari StatistikScreen saat user menambah goal baru
Future<void> addGoalNotification({
  required String namaGoal,
  required double target,
}) async {
  await _pushNotif(AppNotification(
    title: 'Tabungan Baru Ditambahkan 🎯',
    body:
        'Tabungan "$namaGoal" berhasil dibuat.\n'
        'Target: Rp.${_fmtCurrency(target)}. Semangat menabung!',
    type:      NotifType.newGoal,
    createdAt: DateTime.now(),
  ));

  // Juga tampilkan notifikasi lokal
  await notifService.notifTabunganBaru(
    namaGoal: namaGoal,
    target: target,
  );
}

/// Dipanggil dari StatistikScreen saat collectedAmount >= targetAmount
Future<void> addCompletedNotification({
  required String namaGoal,
  required double total,
}) async {
  await _pushNotif(AppNotification(
    title: 'Tabungan Selesai! 🎉',
    body:
        'Selamat! Tabungan "$namaGoal" telah tercapai.\n'
        'Total terkumpul: Rp.${_fmtCurrency(total)}. Luar biasa!',
    type:      NotifType.completed,
    createdAt: DateTime.now(),
  ));

  // Juga tampilkan notifikasi lokal
  await notifService.notifTabunganSelesai(
    namaGoal: namaGoal,
    total: total,
  );
}

/// Dipanggil dari StatistikScreen saat load goals
Future<void> addDailyReminder({
  required String namaGoal,
  required double progressPersen,
  required double sisaAmount,
}) async {
  final prefs    = await SharedPreferences.getInstance();
  final prefKey  = 'firestore_reminder_last_${namaGoal.replaceAll(' ', '_')}';
  final today    = DateTime.now();
  final todayStr = '${today.year}-${today.month}-${today.day}';
  final lastSent = prefs.getString(prefKey) ?? '';

  // Sudah kirim hari ini → skip, tidak kirim lagi ke Firestore
  if (lastSent == todayStr) return;

  await _pushNotif(AppNotification(
    title: 'Pengingat Tabungan Harian 📅',
    body:
        '"$namaGoal" sudah ${progressPersen.toStringAsFixed(1)}% tercapai.\n'
        'Sisa yang perlu ditabung: Rp.${_fmtCurrency(sisaAmount)}. Yuk semangat!',
    type:      NotifType.reminder,
    createdAt: DateTime.now(),
  ));

  // Catat sudah kirim hari ini ke Firestore
  await prefs.setString(prefKey, todayStr);

  // Juga tampilkan notifikasi lokal (dengan throttle harian)
  await notifService.notifPengingatHarian(
    namaGoal: namaGoal,
    progressPersen: progressPersen,
    sisaAmount: sisaAmount,
  );
}

String _fmtCurrency(double amount) {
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

// ── SCREEN ────────────────────────────────────────────────────
class NotificationScreen extends StatelessWidget {
  const NotificationScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: const Text('Notifikasi'),
        actions: [
          ValueListenableBuilder<List<AppNotification>>(
            valueListenable: globalNotifications,
            builder: (context, notifs, _) {
              final hasUnread = notifs.any((n) => !n.isRead);
              if (!hasUnread) return const SizedBox.shrink();
              return TextButton(
                onPressed: () async {
                  final col = _notifCol();
                  if (col == null) return;
                  // Update semua isRead = true di Firestore (batch write)
                  final batch = FirebaseFirestore.instance.batch();
                  for (final n in globalNotifications.value) {
                    if (!n.isRead && n.id != null) {
                      batch.update(col.doc(n.id), {'isRead': true});
                      n.isRead = true;
                    }
                  }
                  await batch.commit();
                  globalNotifications.value =
                      List.from(globalNotifications.value);
                },
                child: const Text(
                  'Baca Semua',
                  style: TextStyle(
                    fontSize: 13,
                    color: Color(0xFF4CAF72),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              );
            },
          ),
        ],
      ),
      body: ValueListenableBuilder<List<AppNotification>>(
        valueListenable: globalNotifications,
        builder: (context, notifs, _) {
          if (notifs.isEmpty) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.notifications_off_outlined,
                      size: 56,
                      color: isDark ? Colors.white24 : Colors.black26),
                  const SizedBox(height: 12),
                  Text(
                    'Belum ada notifikasi',
                    style: TextStyle(
                      fontSize: 15,
                      color: isDark ? Colors.white38 : Colors.black38,
                    ),
                  ),
                ],
              ),
            );
          }

          final Map<String, List<AppNotification>> grouped =
              _groupByTime(notifs);

          return ListView(
            padding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            children: [
              for (final entry in grouped.entries) ...[
                _buildSectionHeader(entry.key, isDark),
                const SizedBox(height: 6),
                ...entry.value.map((notif) => _buildNotifCard(
                      context:   context,
                      notif:     notif,
                      isDark:    isDark,
                      onTap: () async {
                        // Tandai sebagai sudah dibaca → simpan ke Firestore
                        if (!notif.isRead && notif.id != null) {
                          await _notifCol()?.doc(notif.id).update({'isRead': true});
                        }
                        notif.isRead = true;
                        globalNotifications.value =
                            List.from(globalNotifications.value);
                      },
                      onDismiss: () async {
                        // Hapus dari Firestore lalu update lokal
                        if (notif.id != null) {
                          await _notifCol()?.doc(notif.id).delete();
                        }
                        globalNotifications.value = globalNotifications
                            .value
                            .where((n) => n != notif)
                            .toList();
                      },
                    )),
                const SizedBox(height: 8),
              ],
              const SizedBox(height: 20),
            ],
          );
        },
      ),
    );
  }

  // ── SECTION HEADER ────────────────────────────────────────────
  Widget _buildSectionHeader(String label, bool isDark) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: isDark ? Colors.white70 : Colors.black54,
        ),
      ),
    );
  }

  // ── KARTU NOTIFIKASI ──────────────────────────────────────────
  Widget _buildNotifCard({
    required BuildContext    context,
    required AppNotification notif,
    required bool            isDark,
    required VoidCallback    onTap,
    required VoidCallback    onDismiss,
  }) {
    final Color cardColor = isDark
        ? (notif.isRead ? const Color(0xFF1E1E1E) : const Color(0xFF2A2A2A))
        : (notif.isRead ? Colors.white : const Color(0xFFF0FBF3));

    final Color borderColor = notif.isRead
        ? Colors.transparent
        : const Color(0xFF4CAF72).withOpacity(0.4);

    return Dismissible(
      key: ValueKey(notif.id ?? notif.createdAt.toString()),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        margin: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(
          color: const Color(0xFFE53935),
          borderRadius: BorderRadius.circular(14),
        ),
        child: const Icon(Icons.delete_outline, color: Colors.white, size: 26),
      ),
      onDismissed: (_) => onDismiss(),
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: cardColor,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: borderColor, width: 1.2),
            boxShadow: [
              BoxShadow(
                color: isDark
                    ? Colors.black26
                    : Colors.black.withOpacity(0.06),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── IKON ──────────────────────────────────────────
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: _notifIconBg(notif.type),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  _notifIcon(notif.type),
                  color: _notifIconColor(notif.type),
                  size: 24,
                ),
              ),
              const SizedBox(width: 12),

              // ── KONTEN ────────────────────────────────────────
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            notif.title,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: notif.isRead
                                  ? FontWeight.w500
                                  : FontWeight.w700,
                              color:
                                  isDark ? Colors.white : Colors.black87,
                            ),
                          ),
                        ),
                        if (!notif.isRead)
                          Container(
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(
                              color: Color(0xFF4CAF72),
                              shape: BoxShape.circle,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      notif.body,
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.45,
                        color: isDark ? Colors.white54 : Colors.black54,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _formatTime(notif.createdAt),
                      style: TextStyle(
                        fontSize: 11,
                        color: isDark ? Colors.white30 : Colors.black38,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── HELPERS ───────────────────────────────────────────────────
  IconData _notifIcon(NotifType type) {
    switch (type) {
      case NotifType.manual:    return Icons.account_balance_wallet_outlined;
      case NotifType.newGoal:   return Icons.flag_outlined;
      case NotifType.completed: return Icons.emoji_events_outlined;
      case NotifType.reminder:  return Icons.notifications_outlined;
      case NotifType.security:  return Icons.shield_outlined;
    }
  }

  Color _notifIconColor(NotifType type) {
    switch (type) {
      case NotifType.manual:    return const Color(0xFF4CAF72);
      case NotifType.newGoal:   return const Color(0xFF1565C0);
      case NotifType.completed: return const Color(0xFFF57F17);
      case NotifType.reminder:  return const Color(0xFF4CAF72);
      case NotifType.security:  return const Color(0xFF6A1B9A);
    }
  }

  Color _notifIconBg(NotifType type) {
    switch (type) {
      case NotifType.manual:    return const Color(0xFFE8F5E9);
      case NotifType.newGoal:   return const Color(0xFFE3F2FD);
      case NotifType.completed: return const Color(0xFFFFF8E1);
      case NotifType.reminder:  return const Color(0xFFE8F5E9);
      case NotifType.security:  return const Color(0xFFF3E5F5);
    }
  }

  String _formatTime(DateTime dt) {
    final now  = DateTime.now();
    final diff = now.difference(dt);

    if (diff.inMinutes < 1)  return 'Baru saja';
    if (diff.inMinutes < 60) return '${diff.inMinutes} menit lalu';
    if (diff.inHours < 24)   return '${diff.inHours} jam lalu';
    if (diff.inDays == 1)    return 'Kemarin';
    if (diff.inDays < 7)     return '${diff.inDays} hari lalu';

    const bulan = [
      '', 'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun',
      'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des',
    ];
    return '${dt.day} ${bulan[dt.month]} ${dt.year}';
  }

  Map<String, List<AppNotification>> _groupByTime(
      List<AppNotification> notifs) {
    final now       = DateTime.now();
    final today     = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final weekAgo   = today.subtract(const Duration(days: 7));

    final Map<String, List<AppNotification>> result = {};

    for (final n in notifs) {
      final d = DateTime(n.createdAt.year, n.createdAt.month, n.createdAt.day);
      String group;
      if (d == today)              group = 'Hari ini';
      else if (d == yesterday)     group = 'Kemarin';
      else if (d.isAfter(weekAgo)) group = 'Minggu Ini';
      else                         group = 'Lebih Lama';
      result.putIfAbsent(group, () => []).add(n);
    }

    const order = ['Hari ini', 'Kemarin', 'Minggu Ini', 'Lebih Lama'];
    final sorted = <String, List<AppNotification>>{};
    for (final key in order) {
      if (result.containsKey(key)) sorted[key] = result[key]!;
    }
    return sorted;
  }
}