import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_sign_in/google_sign_in.dart';

// ============================================================
//  SIGN UP SCREEN - TABUNGANKU
//  Muncul ketika user menekan tombol Register di ProfileScreen
// ============================================================

class SignUpScreen extends StatefulWidget {
  const SignUpScreen({super.key});

  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> {
  bool _isLoadingGoogle = false;

  final GoogleSignIn _googleSignIn = GoogleSignIn(scopes: ['email', 'profile']);
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  // ── SIMPAN DATA USER KE FIRESTORE ────────────────────────────
  Future<void> _simpanUserKeFirestore(User user) async {
    final docRef = _db.collection('users').doc(user.uid);
    final docSnap = await docRef.get();

    // Hanya simpan jika belum ada (hindari overwrite data lama)
    if (!docSnap.exists) {
      await docRef.set({
        'uid': user.uid,
        'nama': user.displayName ?? '',
        'email': user.email?.trim().toLowerCase() ?? '',
        'foto': user.photoURL ?? '',
        'createdAt': FieldValue.serverTimestamp(),
      });
    }
  }

  // ── DAFTAR DENGAN GOOGLE ─────────────────────────────────────
  Future<void> _daftarDenganGoogle() async {
    setState(() => _isLoadingGoogle = true);

    try {
      // Paksa tampilkan account picker
      await _googleSignIn.signOut();
      final GoogleSignInAccount? account = await _googleSignIn.signIn();

      if (account == null) {
        // User membatalkan pemilihan akun
        setState(() => _isLoadingGoogle = false);
        return;
      }

      // Ambil token autentikasi dari Google
      final GoogleSignInAuthentication googleAuth =
          await account.authentication;

      // Pastikan token tersedia
      if (googleAuth.accessToken == null || googleAuth.idToken == null) {
        setState(() => _isLoadingGoogle = false);
        _showSnackbar(
          'Gagal mendapatkan token Google. Pastikan koneksi internet stabil.',
          isError: true,
        );
        return;
      }

      final credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );

      // Login ke Firebase Auth
      final userCredential = await _auth.signInWithCredential(credential);
      final user = userCredential.user;

      if (user == null) {
        setState(() => _isLoadingGoogle = false);
        _showSnackbar('Gagal mendaftar, coba lagi.', isError: true);
        return;
      }

      // Simpan ke Firestore
      await _simpanUserKeFirestore(user);

      if (!mounted) return;
      setState(() => _isLoadingGoogle = false);

      _showSnackbar(
        'Pendaftaran berhasil! Selamat datang, ${user.displayName ?? user.email}',
      );

      // Kembali ke halaman sebelumnya setelah 1 detik
      await Future.delayed(const Duration(seconds: 1));
      if (mounted) Navigator.of(context).pop();
    } on FirebaseAuthException catch (e) {
      // Error spesifik dari Firebase Auth
      if (!mounted) return;
      setState(() => _isLoadingGoogle = false);

      String pesan;
      switch (e.code) {
        case 'account-exists-with-different-credential':
          pesan = 'Akun ini sudah terdaftar dengan metode login lain.';
          break;
        case 'network-request-failed':
          pesan = 'Tidak ada koneksi internet. Coba lagi.';
          break;
        case 'sign_in_failed':
          pesan =
              'Google Sign-In gagal. Pastikan SHA-1 sudah didaftarkan di Firebase Console.\nDetail: ${e.message}';
          break;
        default:
          pesan = 'Firebase error (${e.code}): ${e.message}';
      }
      _showSnackbar(pesan, isError: true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoadingGoogle = false);
      // Tampilkan pesan error lengkap agar mudah di-debug
      _showSnackbar('Terjadi kesalahan: $e', isError: true);
    }
  }

  void _showSnackbar(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor:
            isError ? const Color(0xFFE53935) : const Color(0xFF2E7D32),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        // Durasi lebih panjang agar pesan error sempat terbaca
        duration: Duration(seconds: isError ? 5 : 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF4CAF72),
      appBar: AppBar(
        backgroundColor: const Color(0xFF4CAF72),
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.black87),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: const Text(
          'Sign Up',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: Colors.black87,
          ),
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 60),

            // ── TOMBOL DAFTAR DENGAN GOOGLE ──────────────────────
            _buildGoogleButton(),

            const SizedBox(height: 12),

            // ── TEKS KETERANGAN ──────────────────────────────────
            const Center(
              child: Text(
                'untuk melanjutkan pendaftaran',
                style: TextStyle(
                  fontSize: 12,
                  color: Color(0xFF1A5C2E),
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── TOMBOL GOOGLE ─────────────────────────────────────────────
  Widget _buildGoogleButton() {
    return GestureDetector(
      onTap: _isLoadingGoogle ? null : _daftarDenganGoogle,
      child: Container(
        height: 54,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.08),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Lanjut dengan Google',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: Colors.black87,
                ),
              ),
              _isLoadingGoogle
                  ? const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: Color(0xFF4CAF72),
                      ),
                    )
                  : _buildGoogleLogo(),
            ],
          ),
        ),
      ),
    );
  }

  // ── GOOGLE LOGO ────────────────────────────────────────────────
  Widget _buildGoogleLogo() {
    return SizedBox(
      width: 28,
      height: 28,
      child: CustomPaint(painter: _GoogleLogoPainter()),
    );
  }
}

// ── CUSTOM PAINTER LOGO GOOGLE ─────────────────────────────────
class _GoogleLogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final double cx = size.width / 2;
    final double cy = size.height / 2;
    final double r = size.width / 2;

    const Color blue = Color(0xFF4285F4);
    const Color red = Color(0xFFEA4335);
    const Color yellow = Color(0xFFFBBC05);
    const Color green = Color(0xFF34A853);

    final Paint paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.38;

    canvas.drawArc(Rect.fromCircle(center: Offset(cx, cy), radius: r * 0.62),
        3.14 + 0.3, 1.3, false, paint..color = red);
    canvas.drawArc(Rect.fromCircle(center: Offset(cx, cy), radius: r * 0.62),
        4.75, 1.05, false, paint..color = yellow);
    canvas.drawArc(Rect.fromCircle(center: Offset(cx, cy), radius: r * 0.62),
        5.8, 0.85, false, paint..color = green);
    canvas.drawArc(Rect.fromCircle(center: Offset(cx, cy), radius: r * 0.62),
        0.3, 3.14, false, paint..color = blue);

    final Paint barPaint = Paint()
      ..color = blue
      ..strokeWidth = r * 0.38
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(cx, cy), Offset(cx + r * 0.62, cy), barPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}