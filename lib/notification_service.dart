import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

// ── SINGLETON SERVICE ─────────────────────────────────────────
class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;

  // ── INISIALISASI ─────────────────────────────────────────────
  /// Panggil sekali di main() sebelum runApp()
  /// Contoh:
  ///   void main() async {
  ///     WidgetsFlutterBinding.ensureInitialized();
  ///     await NotificationService.instance.init();
  ///     runApp(const MyApp());
  ///   }
  Future<void> init() async {
    if (_initialized) return;

    const androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');

    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    const initSettings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
    );

    await _plugin.initialize(initSettings);

    // Minta izin notifikasi (Android 13+ / iOS)
    await _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();

    _initialized = true;
  }

  // ── DETAIL CHANNEL ANDROID ────────────────────────────────────
  AndroidNotificationDetails _androidDetails({
    String channelId = 'tabunganku_channel',
    String channelName = 'Tabunganku',
    String channelDesc = 'Notifikasi aktivitas tabungan',
    Importance importance = Importance.high,
    Priority priority = Priority.high,
  }) =>
      AndroidNotificationDetails(
        channelId,
        channelName,
        channelDescription: channelDesc,
        importance: importance,
        priority: priority,
        playSound: true,
        enableLights: true,
        color: const Color(0xFF4CAF72),
        ledColor: const Color(0xFF4CAF72),
        ledOnMs: 1000,
        ledOffMs: 500,
      );

  DarwinNotificationDetails get _iosDetails =>
      const DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      );

  // ── TAMPILKAN NOTIFIKASI ──────────────────────────────────────
  Future<void> _show({
    required int    id,
    required String title,
    required String body,
  }) async {
    if (!_initialized) await init();

    final details = NotificationDetails(
      android: _androidDetails(),
      iOS: _iosDetails,
    );

    await _plugin.show(id, title, body, details);
  }

  // ── ID UNIK DARI STRING (deterministik) ───────────────────────
  /// Menghasilkan int dari string agar tidak bentrok antar goal.
  int _idFromString(String s) =>
      s.codeUnits.fold(0, (prev, e) => (prev * 31 + e) & 0x7FFFFFFF);

  // ============================================================
  //  FUNGSI PUBLIK — dipanggil dari screen
  // ============================================================

  // ── 1. TABUNGAN BARU DITAMBAHKAN ─────────────────────────────
  /// Panggil di StatistikScreen._bukaHalamanTambah() setelah addGoal() sukses.
  Future<void> notifTabunganBaru({
    required String namaGoal,
    required double target,
  }) async {
    await _show(
      id:    _idFromString('newGoal_$namaGoal') % 100000,
      title: 'Tabungan Baru Ditambahkan 🎯',
      body:  '"$namaGoal" berhasil dibuat. '
             'Target: Rp.${_fmt(target)}. Semangat menabung!',
    );
  }

  // ── 2. TABUNGAN BERTAMBAH (MANUAL +) ─────────────────────────
  /// Panggil di TabunganManualScreen saat user klik Save (isTambah: true).
  Future<void> notifTabunganBertambah({
    required String namaGoal,
    required double nominal,
    required double progressPersen,
  }) async {
    await _show(
      id:    _idFromString('add_$namaGoal') % 100000,
      title: 'Tabungan Bertambah 💰',
      body:  '"$namaGoal" +Rp.${_fmt(nominal)} · '
             'Progress: ${progressPersen.toStringAsFixed(1)}%',
    );
  }

  // ── 3. TABUNGAN BERKURANG (MANUAL −) ─────────────────────────
  /// Panggil di TabunganManualScreen saat user klik Save (isTambah: false).
  Future<void> notifTabunganBerkurang({
    required String namaGoal,
    required double nominal,
    required double progressPersen,
  }) async {
    await _show(
      id:    _idFromString('sub_$namaGoal') % 100000,
      title: 'Tabungan Berkurang 📤',
      body:  '"$namaGoal" −Rp.${_fmt(nominal)} · '
             'Progress: ${progressPersen.toStringAsFixed(1)}%',
    );
  }

  // ── 4. TABUNGAN SELESAI 100% ──────────────────────────────────
  /// Panggil saat collectedAmount >= targetAmount.
  Future<void> notifTabunganSelesai({
    required String namaGoal,
    required double total,
  }) async {
    await _show(
      id:    _idFromString('done_$namaGoal') % 100000,
      title: 'Tabungan Selesai! 🎉',
      body:  'Selamat! "$namaGoal" telah tercapai. '
             'Total: Rp.${_fmt(total)}. Luar biasa!',
    );
  }

  // ── 5. PENGINGAT HARIAN PROGRESS ─────────────────────────────
  /// Hanya kirim SEKALI PER HARI per goal (throttle via SharedPreferences).
  /// Panggil di StatistikScreen._kirimPengingatHarian().
  Future<void> notifPengingatHarian({
    required String namaGoal,
    required double progressPersen,
    required double sisaAmount,
  }) async {
    final prefs    = await SharedPreferences.getInstance();
    final prefKey  = 'reminder_last_${namaGoal.replaceAll(' ', '_')}';
    final today    = DateTime.now();
    final todayStr = '${today.year}-${today.month}-${today.day}';
    final lastSent = prefs.getString(prefKey) ?? '';

    // Sudah kirim hari ini → skip, tidak kirim lagi
    if (lastSent == todayStr) return;

    await _show(
      id:    _idFromString('reminder_$namaGoal') % 100000,
      title: 'Pengingat Tabungan 📅',
      body:  '"$namaGoal" ${progressPersen.toStringAsFixed(1)}% tercapai · '
             'Sisa Rp.${_fmt(sisaAmount)}. Yuk semangat!',
    );

    // Catat sudah kirim hari ini
    await prefs.setString(prefKey, todayStr);
  }

  // ── FORMAT CURRENCY ───────────────────────────────────────────
  String _fmt(double amount) {
    final raw    = amount.toStringAsFixed(0);
    final buffer = StringBuffer();
    int count    = 0;
    for (int i = raw.length - 1; i >= 0; i--) {
      if (count > 0 && count % 3 == 0) buffer.write('.');
      buffer.write(raw[i]);
      count++;
    }
    return buffer.toString().split('').reversed.join('');
  }
}

// ── SHORTHAND GLOBAL (agar mudah dipanggil dari mana saja) ────
final notifService = NotificationService.instance;