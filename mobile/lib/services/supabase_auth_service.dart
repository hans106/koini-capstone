import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:koini/services/auth_service.dart';
import 'package:koini/services/supabase_config.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AuthFailure implements Exception {
  const AuthFailure(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Authenticates parents against Supabase Auth (Google Sign-In or Email).
final class SupabaseAuthService implements AuthService {
  SupabaseAuthService(this._client);

  final SupabaseClient _client;
  static bool _googleInitialized = false;

  @override
  bool get isLiveBackend => true;

  @override
  bool get hasPendingPasswordRecovery => SupabaseConfig.pendingPasswordRecovery;

  @override
  String? get initialAuthError => SupabaseConfig.initialRecoveryError;

  @override
  void consumeInitialRecovery() => SupabaseConfig.consumeInitialRecovery();

  @override
  bool get usesGoogleProvider {
    final user = _client.auth.currentUser;
    if (user == null) return false;
    final providers = user.appMetadata['providers'];
    if (providers is List) {
      if (providers.contains('email')) return false;
      return providers.contains('google');
    }
    return user.appMetadata['provider'] == 'google';
  }

  @override
  bool get googleCheckRedirects =>
      kIsWeb &&
      usesGoogleProvider &&
      !isRecentSignIn(
        _client.auth.mfa
            .getAuthenticatorAssuranceLevel()
            .currentAuthenticationMethods
            .map((entry) => entry.timestamp),
        DateTime.now(),
      );

  /// A page reload drops the PIN dialog, so a fresh sign-in is the proof.
  @visibleForTesting
  static bool isRecentSignIn(Iterable<DateTime> signIns, DateTime now) =>
      signIns.any(
        (at) => now.difference(at).abs() < const Duration(minutes: 5),
      );

  /// Leaves the page; the session is read from the URL on the next start.
  Future<Never> _openGooglePage({String? email}) async {
    final opened = await _client.auth.signInWithOAuth(
      OAuthProvider.google,
      redirectTo: SupabaseConfig.passwordResetRedirectUrl,
      queryParams: {'prompt': 'select_account', 'login_hint': ?email},
    );
    // Still here after a while means it never opened or the parent came back.
    if (opened) await Future<void>.delayed(const Duration(seconds: 10));
    throw const AuthFailure('Halaman Google belum selesai. Coba lagi.');
  }

  @override
  AccountSession? get currentSession {
    final user = _client.auth.currentUser;
    if (user == null) return null;
    return _sessionFromUser(user);
  }

  @override
  Future<AccountSession> signIn() => signInWithGoogle();

  @override
  Future<AccountSession> signUp() => signInWithGoogle();

  @override
  Future<AccountSession> signInWithGoogle() async {
    if (kIsWeb) return _openGooglePage();
    if (!SupabaseConfig.hasGoogleClientId) {
      throw const AuthFailure(
        'Login Google belum disetel. Isi GOOGLE_WEB_CLIENT_ID di env.json atau masuk dengan email.',
      );
    }
    try {
      final googleSignIn = GoogleSignIn.instance;
      if (!_googleInitialized) {
        await googleSignIn.initialize(
          serverClientId: SupabaseConfig.googleWebClientId,
        );
        _googleInitialized = true;
      }
      final account = await googleSignIn.authenticate();
      final idToken = account.authentication.idToken;
      if (idToken == null || idToken.isEmpty) {
        throw const AuthFailure(
          'Token Google tidak ditemukan. Periksa konfigurasi Google OAuth.',
        );
      }
      final response = await _client.auth.signInWithIdToken(
        provider: OAuthProvider.google,
        idToken: idToken,
      );
      final user = response.user;
      if (user == null) {
        throw const AuthFailure('Login Google belum berhasil. Coba lagi.');
      }
      return _sessionFromUser(user);
    } on AuthFailure {
      rethrow;
    } on GoogleSignInException catch (error) {
      debugPrint(
        'Koini Google Sign-In error: ${error.code} (${error.description})',
      );
      if (error.code == GoogleSignInExceptionCode.canceled) {
        throw const AuthFailure('Login Google dibatalkan.');
      }
      throw const AuthFailure(
        'Login Google gagal. Pastikan SHA-1 dan Google OAuth sudah aktif.',
      );
    } on AuthException catch (error) {
      debugPrint('Koini Supabase Auth error: ${error.message}');
      throw AuthFailure(_friendlyAuthMessage(error.message));
    } catch (error) {
      debugPrint('Koini Google Sign-In unexpected error: $error');
      throw const AuthFailure(
        'Tidak bisa terhubung ke Google. Periksa koneksi internet.',
      );
    }
  }

  @override
  Future<AccountSession> signInWithEmail(String email, String password) async {
    final trimmed = email.trim();
    if (!_looksLikeEmail(trimmed) || password.length < 6) {
      throw const AuthFailure(
        'Isi email yang valid dan kata sandi minimal 6 karakter.',
      );
    }
    try {
      final response = await _client.auth.signInWithPassword(
        email: trimmed,
        password: password,
      );
      final user = response.user;
      if (user == null) {
        throw const AuthFailure('Email atau kata sandi belum tepat.');
      }
      return _sessionFromUser(user);
    } on AuthException catch (error) {
      throw AuthFailure(_friendlyAuthMessage(error.message));
    } catch (_) {
      throw const AuthFailure(
        'Gagal masuk. Periksa koneksi internet dan coba lagi.',
      );
    }
  }

  @override
  Future<AccountSession> signUpWithEmail(
    String email,
    String password, {
    String? name,
  }) async {
    final trimmed = email.trim();
    if (!_looksLikeEmail(trimmed) || password.length < 6) {
      throw const AuthFailure(
        'Isi email yang valid dan kata sandi minimal 6 karakter.',
      );
    }
    try {
      final response = await _client.auth.signUp(
        email: trimmed,
        password: password,
        data: (name != null && name.trim().isNotEmpty)
            ? {'full_name': name.trim()}
            : null,
      );
      final user = response.user;
      if (user == null) {
        throw const AuthFailure('Pendaftaran belum berhasil. Coba lagi.');
      }
      if (response.session == null) {
        throw const AuthFailure(
          'Akun dibuat! Cek kotak masuk emailmu untuk konfirmasi, lalu masuk kembali.',
        );
      }
      return _sessionFromUser(user);
    } on AuthException catch (error) {
      throw AuthFailure(_friendlyAuthMessage(error.message));
    } catch (_) {
      throw const AuthFailure(
        'Gagal mendaftar. Periksa koneksi internet dan coba lagi.',
      );
    }
  }

  @override
  Future<String?> sendPasswordResetEmail(String email) async {
    final trimmed = email.trim();
    if (!_looksLikeEmail(trimmed)) {
      return 'Masukkan alamat email yang valid.';
    }
    try {
      await _client.auth.resetPasswordForEmail(
        trimmed,
        redirectTo: SupabaseConfig.passwordResetRedirectUrl,
      );
      return null;
    } on AuthException catch (error) {
      debugPrint('Koini password reset error: ${error.message}');
      return _friendlyAuthMessage(error.message);
    } catch (_) {
      return 'Gagal mengirim tautan reset. Periksa koneksi internet dan coba lagi.';
    }
  }

  @override
  Future<String?> updatePassword(String newPassword) async {
    if (newPassword.length < 6) {
      return 'Kata sandi baru harus minimal 6 karakter.';
    }
    if (_client.auth.currentSession == null) {
      return 'Sesi pemulihan sudah berakhir. Minta tautan baru lewat Lupa kata sandi.';
    }
    try {
      await _client.auth.updateUser(UserAttributes(password: newPassword));
      return null;
    } on AuthException catch (error) {
      debugPrint('Koini update password error: ${error.message}');
      return _friendlyAuthMessage(error.message);
    } catch (_) {
      return 'Gagal menyimpan kata sandi baru. Periksa koneksi internet dan coba lagi.';
    }
  }

  @override
  Future<String?> verifyParentForPinReset({String? password}) async {
    final user = _client.auth.currentUser;
    final email = user?.email?.trim() ?? '';
    if (user == null || email.isEmpty) {
      return 'Sesi orang tua tidak aktif. Silakan masuk ulang.';
    }
    if (kIsWeb && usesGoogleProvider) {
      if (!googleCheckRedirects) return null;
      try {
        await _openGooglePage(email: email);
      } on AuthFailure catch (failure) {
        return failure.message;
      } catch (_) {
        return 'Verifikasi Google belum berhasil. Coba lagi.';
      }
    }
    final useNativeGoogle =
        usesGoogleProvider &&
        SupabaseConfig.hasGoogleClientId &&
        (password == null || password.isEmpty);
    if (useNativeGoogle) {
      try {
        final googleSignIn = GoogleSignIn.instance;
        if (!_googleInitialized) {
          await googleSignIn.initialize(
            serverClientId: SupabaseConfig.googleWebClientId,
          );
          _googleInitialized = true;
        }
        final account = await googleSignIn.authenticate();
        if (account.email.toLowerCase() != email.toLowerCase()) {
          return 'Gunakan akun Google yang sama ($email).';
        }
        return null;
      } on GoogleSignInException catch (error) {
        if (error.code == GoogleSignInExceptionCode.canceled) {
          return 'Verifikasi Google dibatalkan.';
        }
        return 'Verifikasi Google belum berhasil. Coba lagi.';
      } catch (_) {
        return 'Verifikasi Google belum berhasil. Coba lagi.';
      }
    }
    final pwd = password ?? '';
    if (pwd.length < 6) {
      return 'Masukkan kata sandi akun orang tua (minimal 6 karakter).';
    }
    try {
      await _client.auth.signInWithPassword(email: email, password: pwd);
      return null;
    } on AuthException catch (error) {
      return _friendlyAuthMessage(error.message);
    } catch (_) {
      return 'Gagal memverifikasi akun. Periksa koneksi internet.';
    }
  }

  @override
  Future<void> signOut() async {
    try {
      if (_googleInitialized) {
        await GoogleSignIn.instance.signOut();
      }
    } catch (_) {
      // Ignore Google local sign-out failure when ending Supabase session.
    }
    await _client.auth.signOut();
  }

  AccountSession _sessionFromUser(User user) {
    final rawName =
        user.userMetadata?['full_name'] ?? user.userMetadata?['name'];
    return AccountSession(
      userId: user.id,
      email: user.email ?? '',
      displayName: rawName is String ? rawName : '',
      isDemo: false,
    );
  }

  static bool _looksLikeEmail(String value) =>
      RegExp(r'^\S+@\S+\.\S+$').hasMatch(value);

  String _friendlyAuthMessage(String raw) {
    final lower = raw.toLowerCase();
    if (lower.contains('invalid login credentials')) {
      return 'Email atau kata sandi belum tepat.';
    }
    if (lower.contains('invalid email') ||
        lower.contains('unable to validate email')) {
      return 'Format alamat email belum benar.';
    }
    if (lower.contains('email not confirmed')) {
      return 'Email belum dikonfirmasi. Periksa kotak masuk emailmu.';
    }
    if (lower.contains('already registered') ||
        lower.contains('already exists')) {
      return 'Email ini sudah terdaftar. Silakan masuk.';
    }
    if (lower.contains('same password') ||
        lower.contains('different from the old')) {
      return 'Kata sandi baru harus berbeda dari kata sandi sebelumnya.';
    }
    if (lower.contains('weak password') || lower.contains('at least 6')) {
      return 'Kata sandi minimal 6 karakter dan lebih sulit ditebak.';
    }
    if (lower.contains('rate limit') || lower.contains('over_email_send')) {
      return 'Batas pengiriman email tercapai. Tunggu beberapa saat lalu coba lagi.';
    }
    return 'Gagal memproses akun. Periksa koneksi dan coba lagi.';
  }
}
