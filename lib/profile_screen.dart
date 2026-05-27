import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'signup_screen.dart';

// ============================================================
//  PROFILE SCREEN - TABUNGANKU
//  Data profil diambil dari Firestore setelah login Google
// ============================================================

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  // ── GOOGLE SIGN-IN & FIREBASE ─────────────────────────────────
  final GoogleSignIn _googleSignIn = GoogleSignIn(scopes: ['email', 'profile']);
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  GoogleSignInAccount? _googleUser;
  bool _isLoadingGoogle = false;

  // ── FIELD CONTROLLERS ────────────────────────────────────────
  final TextEditingController _namaController  = TextEditingController();
  final TextEditingController _hpController    = TextEditingController();
  final TextEditingController _emailController = TextEditingController();

  final FocusNode _namaFocus  = FocusNode();
  final FocusNode _hpFocus    = FocusNode();
  final FocusNode _emailFocus = FocusNode();

  String _savedNama  = '';
  String _savedHp    = '';
  String _savedEmail = '';

  bool _namaEditing  = false;
  bool _hpEditing    = false;
  bool _emailEditing = false;

  // ── FOTO PROFIL ──────────────────────────────────────────────
  File? _pendingImage;   // foto yang dipilih tapi belum disimpan
  File? _savedImage;     // foto yang sudah tersimpan permanen
  bool  _isSavingPhoto = false;

  final ImagePicker _picker = ImagePicker();

  @override
  void initState() {
    super.initState();
    // authStateChanges otomatis terpanggil saat app dibuka,
    // login, logout, maupun restart — session tetap ada selama
    // user belum logout manual
    _auth.authStateChanges().listen((User? user) async {
      if (!mounted) return;
      if (user != null) {
        final googleAccount = await _googleSignIn.signInSilently();
        if (!mounted) return;
        setState(() => _googleUser = googleAccount);
        await _loadProfileFromFirestore(user.uid);
      } else {
        if (!mounted) return;
        setState(() {
          _googleUser = null;
          _savedNama  = '';
          _savedHp    = '';
          _savedEmail = '';
          _namaController.clear();
          _hpController.clear();
          _emailController.clear();
        });
      }
    });
  }

  // ── AMBIL DATA PROFIL DARI FIRESTORE ─────────────────────────
  Future<void> _loadProfileFromFirestore(String uid) async {
    try {
      final docSnap = await _db.collection('users').doc(uid).get();
      if (!mounted) return;

      if (docSnap.exists) {
        final data = docSnap.data()!;
        final String? fotoPath = data['fotoLokal'];

        setState(() {
          _savedNama  = data['nama'] ?? '';
          _savedHp    = data['hp'] ?? '';
          _savedEmail = data['email'] ?? '';

          _namaController.text  = _savedNama;
          _hpController.text    = _savedHp;
          _emailController.text = _savedEmail;

          // Load foto dari path lokal jika ada dan file-nya masih ada
          if (fotoPath != null && fotoPath.isNotEmpty) {
            final file = File(fotoPath);
            if (file.existsSync()) {
              _savedImage = file;
            }
          }
        });
      }
    } catch (e) {
      debugPrint('Error loading profile: $e');
    }
  }

  // ── SIMPAN PERUBAHAN PROFIL KE FIRESTORE ─────────────────────
  Future<void> _simpanProfilKeFirestore({String? fotoPath}) async {
    final User? currentUser = _auth.currentUser;
    if (currentUser == null) return;

    try {
      final Map<String, dynamic> data = {
        'nama': _savedNama,
        'hp': _savedHp,
        'email': _savedEmail,
      };
      // Simpan path foto lokal jika ada
      if (fotoPath != null) {
        data['fotoLokal'] = fotoPath;
      }
      await _db.collection('users').doc(currentUser.uid).update(data);
    } catch (e) {
      debugPrint('Error saving profile: $e');
    }
  }

  @override
  void dispose() {
    _namaController.dispose();
    _hpController.dispose();
    _emailController.dispose();
    _namaFocus.dispose();
    _hpFocus.dispose();
    _emailFocus.dispose();
    super.dispose();
  }

  // ── GOOGLE SIGN-IN: LOGIN ─────────────────────────────────────
  Future<void> _loginWithGoogle() async {
    if (_googleUser != null) {
      _showLogoutDialog();
      return;
    }

    setState(() => _isLoadingGoogle = true);

    try {
      await _googleSignIn.signOut();
      final GoogleSignInAccount? account = await _googleSignIn.signIn();

      if (!mounted) return;

      if (account == null) {
        setState(() => _isLoadingGoogle = false);
        return;
      }

      // Login ke Firebase Auth
      final googleAuth = await account.authentication;
      final credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );
      final userCredential = await _auth.signInWithCredential(credential);
      final user = userCredential.user;

      if (user == null) {
        setState(() => _isLoadingGoogle = false);
        _showSnackbar('Gagal login, coba lagi.', isError: true);
        return;
      }

      // Cek apakah sudah terdaftar di Firestore
      final docSnap = await _db.collection('users').doc(user.uid).get();

      if (!mounted) return;

      if (!docSnap.exists) {
        await _auth.signOut();
        await _googleSignIn.signOut();
        setState(() => _isLoadingGoogle = false);
        _showAkunTidakTerdaftarDialog(user.email ?? account.email);
        return;
      }

      // Login berhasil → load data profil
      setState(() {
        _googleUser      = account;
        _isLoadingGoogle = false;
      });

      await _loadProfileFromFirestore(user.uid);
      _showSnackbar('Login berhasil! Selamat datang, ${account.displayName ?? account.email}');

    } on PlatformException catch (e) {
      if (!mounted) return;
      setState(() => _isLoadingGoogle = false);
      if (e.code == GoogleSignIn.kSignInCanceledError) return;
      _showSnackbar('Gagal login: ${e.message}', isError: true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoadingGoogle = false);
      _showSnackbar('Terjadi kesalahan: $e', isError: true);
    }
  }

  // ── GOOGLE SIGN-IN: LOGOUT ────────────────────────────────────
  void _showLogoutDialog() {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF2A2A2A) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          'Keluar dari Akun',
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: isDark ? Colors.white : Colors.black87,
          ),
        ),
        content: Text(
          'Kamu sedang login sebagai\n${_googleUser?.email ?? ''}.\n\nYakin ingin keluar?',
          style: TextStyle(
            fontSize: 13,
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
              await _auth.signOut();
              await _googleSignIn.signOut();
              if (!mounted) return;
              setState(() {
                _googleUser   = null;
                _savedNama    = '';
                _savedHp      = '';
                _savedEmail   = '';
                _namaController.clear();
                _hpController.clear();
                _emailController.clear();
              });
              _showSnackbar('Berhasil keluar dari akun Google.');
            },
            child: const Text(
              'Keluar',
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

  // ── DIALOG: AKUN TIDAK TERDAFTAR ─────────────────────────────
  void _showAkunTidakTerdaftarDialog(String emailGoogle) {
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
              child: const Icon(Icons.no_accounts_outlined,
                  color: Color(0xFFE53935), size: 22),
            ),
            const SizedBox(width: 10),
            Text(
              'Akun Tidak Terdaftar',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: isDark ? Colors.white : Colors.black87,
              ),
            ),
          ],
        ),
        content: RichText(
          text: TextSpan(
            style: TextStyle(
              fontSize: 13,
              height: 1.5,
              color: isDark ? Colors.white60 : Colors.black54,
            ),
            children: [
              const TextSpan(text: 'Akun Google\n'),
              TextSpan(
                text: emailGoogle,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: Color(0xFFE53935),
                ),
              ),
              const TextSpan(
                text: '\n\ntidak terdaftar di aplikasi ini.\n\n'
                    'Daftarkan diri kamu terlebih dahulu melalui tombol '
                    'Register.',
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              'Tutup',
              style: TextStyle(
                  color: isDark ? Colors.white54 : Colors.black45),
            ),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const SignUpScreen()),
              );
            },
            child: const Text(
              'Daftar Sekarang',
              style: TextStyle(
                color: Color(0xFF4CAF72),
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── FOTO ──────────────────────────────────────────────────────
  void _showFotoSourceSheet(bool isDark) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      backgroundColor: isDark ? const Color(0xFF2A2A2A) : Colors.white,
      builder: (_) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40, height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: isDark ? Colors.white24 : Colors.black12,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Text(
                  'Pilih Foto Profil',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: isDark ? Colors.white : Colors.black87,
                  ),
                ),
                const SizedBox(height: 8),
                ListTile(
                  leading: Container(
                    width: 40, height: 40,
                    decoration: BoxDecoration(
                      color: const Color(0xFF4CAF72).withOpacity(0.15),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.photo_library_outlined,
                        color: Color(0xFF4CAF72), size: 22),
                  ),
                  title: Text('Pilih dari Galeri',
                      style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: isDark ? Colors.white : Colors.black87)),
                  subtitle: Text('Pilih foto dari galeri HP',
                      style: TextStyle(
                          fontSize: 12,
                          color: isDark ? Colors.white38 : Colors.black38)),
                  onTap: () {
                    Navigator.pop(context);
                    _pickImage(ImageSource.gallery);
                  },
                ),
                Divider(height: 1, indent: 20, endIndent: 20,
                    color: isDark ? Colors.white12 : Colors.black12),
                ListTile(
                  leading: Container(
                    width: 40, height: 40,
                    decoration: BoxDecoration(
                      color: const Color(0xFF1565C0).withOpacity(0.12),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.camera_alt_outlined,
                        color: Color(0xFF1565C0), size: 22),
                  ),
                  title: Text('Ambil dari Kamera',
                      style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: isDark ? Colors.white : Colors.black87)),
                  subtitle: Text('Foto langsung dengan kamera',
                      style: TextStyle(
                          fontSize: 12,
                          color: isDark ? Colors.white38 : Colors.black38)),
                  onTap: () {
                    Navigator.pop(context);
                    _pickImage(ImageSource.camera);
                  },
                ),
                if (_savedImage != null) ...[
                  Divider(height: 1, indent: 20, endIndent: 20,
                      color: isDark ? Colors.white12 : Colors.black12),
                  ListTile(
                    leading: Container(
                      width: 40, height: 40,
                      decoration: BoxDecoration(
                        color: const Color(0xFFE53935).withOpacity(0.12),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.delete_outline,
                          color: Color(0xFFE53935), size: 22),
                    ),
                    title: const Text('Hapus Foto',
                        style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFFE53935))),
                    onTap: () async {
                      Navigator.pop(context);
                      // Hapus file fisik jika ada
                      if (_savedImage != null && _savedImage!.existsSync()) {
                        await _savedImage!.delete();
                      }
                      // Hapus path dari Firestore
                      final uid = _auth.currentUser?.uid;
                      if (uid != null) {
                        await _db.collection('users').doc(uid).update({'fotoLokal': ''});
                      }
                      setState(() {
                        _pendingImage = null;
                        _savedImage   = null;
                      });
                      _showSnackbar('Foto profil dihapus');
                    },
                  ),
                ],
                const SizedBox(height: 8),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final XFile? image = await _picker.pickImage(
        source: source,
        imageQuality: 85,
        maxWidth: 800,
        maxHeight: 800,
      );
      if (!mounted) return;
      if (image != null) {
        setState(() => _pendingImage = File(image.path));
        _showSavePhotoDialog();
      }
    } on PlatformException catch (e) {
      if (!mounted) return;
      String pesan = 'Gagal membuka sumber gambar.';
      if (e.code == 'photo_access_denied') {
        pesan = 'Izin galeri ditolak.\nBuka Pengaturan → Izin Aplikasi.';
      } else if (e.code == 'camera_access_denied') {
        pesan = 'Izin kamera ditolak.\nBuka Pengaturan → Izin Aplikasi.';
      }
      _showSnackbar(pesan, isError: true);
    } catch (e) {
      if (!mounted) return;
      _showSnackbar('Gagal memilih foto: $e', isError: true);
    }
  }

  void _showSavePhotoDialog() {
    if (_pendingImage == null) return;
    final bool isDark = Theme.of(context).brightness == Brightness.dark;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return Dialog(
              backgroundColor:
                  isDark ? const Color(0xFF2A2A2A) : Colors.white,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16)),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Simpan Foto Ini?',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: isDark ? Colors.white : Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 16),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.file(
                        _pendingImage!,
                        width: 160,
                        height: 160,
                        fit: BoxFit.cover,
                      ),
                    ),
                    const SizedBox(height: 20),
                    Row(
                      children: [
                        Expanded(
                          child: TextButton(
                            onPressed: () {
                              Navigator.pop(dialogContext);
                              setState(() => _pendingImage = null);
                            },
                            child: Text(
                              'Batal',
                              style: TextStyle(
                                  color: isDark
                                      ? Colors.white54
                                      : Colors.black45),
                            ),
                          ),
                        ),
                        Expanded(
                          child: ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF4CAF72),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10)),
                            ),
                            onPressed: () {
                              Navigator.pop(dialogContext);
                              _saveFoto();
                            },
                            child: _isSavingPhoto
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white))
                                : const Text('Save',
                                    style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.white)),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _saveFoto() async {
    if (_pendingImage == null) return;
    setState(() => _isSavingPhoto = true);

    try {
      // Salin foto ke direktori permanen app (tidak hilang saat restart)
      final appDir = await getApplicationDocumentsDirectory();
      final uid = _auth.currentUser?.uid ?? 'local';
      final ext = p.extension(_pendingImage!.path); // .jpg / .png
      final permanentPath = p.join(appDir.path, 'foto_profil_$uid$ext');
      final permanentFile = await _pendingImage!.copy(permanentPath);

      // Simpan path ke Firestore
      await _simpanProfilKeFirestore(fotoPath: permanentPath);

      if (!mounted) return;
      setState(() {
        _savedImage   = permanentFile;
        _pendingImage = null;
        _isSavingPhoto = false;
      });
      _showSnackbar('Foto profil berhasil disimpan!');
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSavingPhoto = false);
      _showSnackbar('Gagal menyimpan foto: $e', isError: true);
    }
  }

  void _konfirmasi(String field) async {
    setState(() {
      switch (field) {
        case 'nama':
          final val = _namaController.text.trim();
          if (val.isEmpty) {
            _showSnackbar('Nama tidak boleh kosong!', isError: true);
            return;
          }
          _savedNama = val;
          _namaEditing = false;
          _namaFocus.unfocus();
          break;
        case 'hp':
          final val = _hpController.text.trim();
          if (val.isEmpty) {
            _showSnackbar('No. Handphone tidak boleh kosong!', isError: true);
            return;
          }
          _savedHp = val;
          _hpEditing = false;
          _hpFocus.unfocus();
          break;
        case 'email':
          final val = _emailController.text.trim();
          if (val.isEmpty) {
            _showSnackbar('Email tidak boleh kosong!', isError: true);
            return;
          }
          if (!val.contains('@') || !val.contains('.')) {
            _showSnackbar('Format email tidak valid!', isError: true);
            return;
          }
          _savedEmail = val;
          _emailEditing = false;
          _emailFocus.unfocus();
          break;
      }
    });

    // Simpan ke Firestore jika sudah login
    await _simpanProfilKeFirestore();
    _showSnackbar('Berhasil disimpan!');
  }

  void _hapus(String field) {
    setState(() {
      switch (field) {
        case 'nama':
          _namaController.clear();
          _namaEditing = true;
          Future.delayed(const Duration(milliseconds: 100),
              () => _namaFocus.requestFocus());
          break;
        case 'hp':
          _hpController.clear();
          _hpEditing = true;
          Future.delayed(const Duration(milliseconds: 100),
              () => _hpFocus.requestFocus());
          break;
        case 'email':
          _emailController.clear();
          _emailEditing = true;
          Future.delayed(const Duration(milliseconds: 100),
              () => _emailFocus.requestFocus());
          break;
      }
    });
  }

  void _showSnackbar(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor:
            isError ? const Color(0xFFE53935) : const Color(0xFF4CAF72),
        behavior: SnackBarBehavior.floating,
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  // ── BUILD ─────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: const Text('Profil Saya'),
      ),
      body: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        child: SingleChildScrollView(
          padding:
              const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [

              // ── AVATAR ────────────────────────────────────────
              Center(
                child: Stack(
                  children: [
                    GestureDetector(
                      onTap: () => _showFotoSourceSheet(isDark),
                      child: CircleAvatar(
                        radius: 48,
                        backgroundColor:
                            const Color(0xFF4CAF72).withOpacity(0.15),
                        backgroundImage: _savedImage != null
                            ? FileImage(_savedImage!)
                            : (_googleUser?.photoUrl != null
                                ? NetworkImage(_googleUser!.photoUrl!)
                                    as ImageProvider
                                : null),
                        child: (_savedImage == null &&
                                _googleUser?.photoUrl == null)
                            ? const Icon(Icons.person,
                                size: 56, color: Color(0xFF4CAF72))
                            : null,
                      ),
                    ),
                    Positioned(
                      bottom: 0,
                      right: 0,
                      child: GestureDetector(
                        onTap: () => _showFotoSourceSheet(isDark),
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: const Color(0xFF4CAF72),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: isDark
                                  ? const Color(0xFF1E1E1E)
                                  : Colors.white,
                              width: 2,
                            ),
                          ),
                          child: const Icon(Icons.edit,
                              size: 14, color: Colors.white),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 8),
              Center(
                child: Text(
                  'Ketuk foto untuk mengubah',
                  style: TextStyle(
                    fontSize: 11,
                    color: isDark ? Colors.white38 : Colors.black38,
                  ),
                ),
              ),

              // ── STATUS LOGIN GOOGLE ───────────────────────────
              if (_googleUser != null) ...[
                const SizedBox(height: 12),
                Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF4CAF72).withOpacity(0.12),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: const Color(0xFF4CAF72).withOpacity(0.3),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.verified_user_outlined,
                            size: 16, color: Color(0xFF4CAF72)),
                        const SizedBox(width: 6),
                        Text(
                          'Login sebagai ${_googleUser!.displayName ?? _googleUser!.email}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF4CAF72),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],

              const SizedBox(height: 24),

              // ── FIELD PROFIL ──────────────────────────────────
              _buildProfileField(
                label: 'Nama',
                savedValue: _savedNama,
                controller: _namaController,
                focusNode: _namaFocus,
                fieldKey: 'nama',
                isEditing: _namaEditing,
                keyboardType: TextInputType.name,
                isDark: isDark,
                onChanged: (_) => setState(() => _namaEditing = true),
              ),
              const SizedBox(height: 8),
              _buildProfileField(
                label: 'No. Handphone',
                savedValue: _savedHp,
                controller: _hpController,
                focusNode: _hpFocus,
                fieldKey: 'hp',
                isEditing: _hpEditing,
                keyboardType: TextInputType.phone,
                isDark: isDark,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                onChanged: (_) => setState(() => _hpEditing = true),
              ),
              const SizedBox(height: 8),
              _buildProfileField(
                label: 'Email',
                savedValue: _savedEmail,
                controller: _emailController,
                focusNode: _emailFocus,
                fieldKey: 'email',
                isEditing: _emailEditing,
                keyboardType: TextInputType.emailAddress,
                isDark: isDark,
                onChanged: (_) => setState(() => _emailEditing = true),
              ),

              const SizedBox(height: 40),

              // ── LOGIN / LOGOUT / REGISTER ─────────────────────
              if (_googleUser == null) ...[
                // Belum login: tampilkan tombol Login + Register berdampingan
                Row(
                  children: [
                    Expanded(
                      child: _buildAuthButton(
                        label: 'Login',
                        isDark: isDark,
                        child: _isLoadingGoogle
                            ? SizedBox(
                                width: 24,
                                height: 24,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  color: isDark
                                      ? Colors.white54
                                      : Colors.black45,
                                ),
                              )
                            : Image.network(
                                'https://www.google.com/favicon.ico',
                                width: 28,
                                height: 28,
                                errorBuilder: (_, __, ___) => Icon(
                                    Icons.login,
                                    size: 28,
                                    color: isDark
                                        ? Colors.white54
                                        : Colors.grey),
                              ),
                        onTap: _isLoadingGoogle ? null : _loginWithGoogle,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: _buildAuthButton(
                        label: 'Register',
                        isDark: isDark,
                        child: Text(
                          'Sign Up?',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: isDark
                                ? const Color(0xFF9FA8DA)
                                : const Color(0xFF5C6BC0),
                          ),
                        ),
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute(
                              builder: (_) => const SignUpScreen()),
                        ),
                      ),
                    ),
                  ],
                ),
              ] else ...[
                // Sudah login: tampilkan tombol Logout full width
                _buildAuthButton(
                  label: 'Akun Google',
                  isDark: isDark,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.logout_rounded,
                          size: 22, color: Color(0xFFE53935)),
                      const SizedBox(width: 8),
                      const Text(
                        'Logout',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFFE53935),
                        ),
                      ),
                    ],
                  ),
                  onTap: _showLogoutDialog,
                ),
              ],
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  // ── WIDGETS ───────────────────────────────────────────────────

  Widget _buildProfileField({
    required String label,
    required String savedValue,
    required TextEditingController controller,
    required FocusNode focusNode,
    required String fieldKey,
    required bool isEditing,
    required TextInputType keyboardType,
    required bool isDark,
    List<TextInputFormatter>? inputFormatters,
    required ValueChanged<String> onChanged,
  }) {
    final Color textColor    = isDark ? Colors.white : Colors.black87;
    final Color subTextColor = isDark ? Colors.white54 : Colors.black54;
    final Color dividerColor = isDark ? Colors.white12 : Colors.black12;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Divider(color: dividerColor, height: 1),
        const SizedBox(height: 10),
        Row(
          children: [
            Text(label,
                style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: textColor)),
            const SizedBox(width: 8),
            if (!isEditing && savedValue.isNotEmpty)
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFF4CAF72).withOpacity(0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Text('Tersimpan ✓',
                    style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF4CAF72))),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: TextField(
                controller: controller,
                focusNode: focusNode,
                keyboardType: keyboardType,
                inputFormatters: inputFormatters,
                onChanged: onChanged,
                style: TextStyle(fontSize: 14, color: subTextColor),
                decoration: InputDecoration(
                  isDense: true,
                  contentPadding:
                      const EdgeInsets.symmetric(vertical: 4),
                  border: InputBorder.none,
                  hintText: 'Masukkan data...',
                  hintStyle: TextStyle(
                      fontSize: 14,
                      color: isDark ? Colors.white24 : Colors.black26),
                ),
              ),
            ),
            if (controller.text.isNotEmpty)
              GestureDetector(
                onTap: () => _hapus(fieldKey),
                child: Container(
                  margin: const EdgeInsets.only(right: 6),
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: isDark ? Colors.white12 : Colors.black12,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Icons.close,
                      size: 14,
                      color: isDark ? Colors.white54 : Colors.black45),
                ),
              ),
            GestureDetector(
              onTap: () => _konfirmasi(fieldKey),
              child: Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 14, vertical: 7),
                decoration: BoxDecoration(
                  color: const Color(0xFF4CAF72),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Text('Konfirmasi',
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: Colors.white)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Divider(color: dividerColor, height: 1),
      ],
    );
  }

  Widget _buildAuthButton({
    required String label,
    required Widget child,
    required VoidCallback? onTap,
    required bool isDark,
  }) {
    return Column(
      children: [
        Text(label,
            style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: isDark ? Colors.white54 : Colors.black54)),
        const SizedBox(height: 8),
        GestureDetector(
          onTap: onTap,
          child: Container(
            height: 52,
            decoration: BoxDecoration(
              color: isDark
                  ? const Color(0xFF2A2A2A)
                  : const Color(0xFFEEEEEE),
              borderRadius: BorderRadius.circular(26),
            ),
            child: Center(child: child),
          ),
        ),
      ],
    );
  }
}