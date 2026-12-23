import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:koini/app/koini_app.dart';
import 'package:koini/services/auth_service.dart';
import 'package:koini/services/koini_store.dart';
import 'package:koini/services/supabase_auth_service.dart';
import 'package:koini/services/supabase_config.dart';

import 'koini_store_test.dart' show MemoryStorage, createProfile;

class _FakeLiveAuthService implements AuthService {
  _FakeLiveAuthService({
    AccountSession? initialSession,
    this.pendingRecovery = false,
    this.initialError,
  }) : _session = initialSession;

  AccountSession? _session;
  bool pendingRecovery;
  String? initialError;
  String? lastResetEmail;
  String? lastUpdatedPassword;

  @override
  AccountSession? get currentSession => _session;

  @override
  bool get isLiveBackend => true;

  @override
  bool get usesGoogleProvider => false;

  @override
  bool get googleCheckRedirects => false;

  @override
  bool get hasPendingPasswordRecovery => pendingRecovery;

  @override
  String? get initialAuthError => initialError;

  @override
  void consumeInitialRecovery() {
    pendingRecovery = false;
    initialError = null;
  }

  @override
  Future<AccountSession> signIn() =>
      signInWithEmail('ibu@example.com', '123456');

  @override
  Future<AccountSession> signUp() =>
      signUpWithEmail('ibu@example.com', '123456');

  @override
  Future<AccountSession> signInWithGoogle() => signIn();

  @override
  Future<AccountSession> signInWithEmail(String email, String password) async {
    _session = AccountSession(
      userId: 'u-1',
      email: email.trim(),
      isDemo: false,
    );
    return _session!;
  }

  @override
  Future<AccountSession> signUpWithEmail(
    String email,
    String password, {
    String? name,
  }) async {
    _session = AccountSession(
      userId: 'u-1',
      email: email.trim(),
      displayName: (name ?? '').trim(),
      isDemo: false,
    );
    return _session!;
  }

  @override
  Future<String?> sendPasswordResetEmail(String email) async {
    lastResetEmail = email.trim();
    return null;
  }

  @override
  Future<String?> updatePassword(String newPassword) async {
    if (newPassword.length < 6) {
      return 'Kata sandi baru harus minimal 6 karakter.';
    }
    lastUpdatedPassword = newPassword;
    return null;
  }

  @override
  Future<String?> verifyParentForPinReset({String? password}) async => null;

  @override
  Future<void> signOut() async {
    _session = null;
  }
}

Future<void> _pumpApp(
  WidgetTester tester,
  KoiniStore store,
  AuthService auth,
) async {
  await tester.binding.setSurfaceSize(const Size(390, 844));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(KoiniApp(store: store, authService: auth));
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  await tester.pumpAndSettle();
}

void main() {
  test('SupabaseConfig detects recovery links and expired link errors', () {
    expect(
      SupabaseConfig.hasRecoveryParam(
        Uri.parse(
          'https://hans106.github.io/koini-capstone/#access_token=abc&type=recovery',
        ),
      ),
      isTrue,
    );
    expect(
      SupabaseConfig.hasRecoveryParam(
        Uri.parse('https://hans106.github.io/koini-capstone/?type=recovery'),
      ),
      isTrue,
    );
    expect(
      SupabaseConfig.hasRecoveryParam(
        Uri.parse('https://hans106.github.io/koini-capstone/'),
      ),
      isFalse,
    );
    expect(
      SupabaseConfig.recoveryErrorFromUri(
        Uri.parse(
          'https://hans106.github.io/koini-capstone/#error=access_denied&error_code=otp_expired',
        ),
      ),
      contains('kedaluwarsa'),
    );
    expect(
      SupabaseConfig.recoveryErrorFromUri(
        Uri.parse('https://hans106.github.io/koini-capstone/'),
      ),
      isNull,
    );
    expect(
      SupabaseConfig.cleanRedirectUrl(
        Uri.parse(
          'https://hans106.github.io/koini-capstone/index.html?utm_source=wa#abc',
        ),
      ),
      'https://hans106.github.io/koini-capstone/',
    );
    expect(
      SupabaseConfig.cleanRedirectUrl(
        Uri.parse('https://hans106.github.io/koini-capstone?foo=bar'),
      ),
      'https://hans106.github.io/koini-capstone/',
    );
  });

  test('web Google login: cancel message and 5-minute PIN proof', () {
    expect(
      SupabaseConfig.recoveryErrorFromUri(
        Uri.parse(
          'https://hans106.github.io/koini-capstone/#error=access_denied&error_description=denied',
        ),
      ),
      'Login Google dibatalkan.',
    );
    final now = DateTime.utc(2026, 12, 23, 9);
    bool recent(int minutes) => SupabaseAuthService.isRecentSignIn([
      now.subtract(Duration(minutes: minutes)),
    ], now);
    expect(recent(4), isTrue);
    expect(recent(5), isFalse);
    expect(recent(-10), isFalse);
    expect(SupabaseAuthService.isRecentSignIn(const [], now), isFalse);
  });

  testWidgets('forgot password dialog validates and sends reset email', (
    tester,
  ) async {
    final store = KoiniStore(MemoryStorage());
    final auth = _FakeLiveAuthService();
    await _pumpApp(tester, store, auth);

    final forgotButton = find.text('Lupa kata sandi?');
    await tester.ensureVisible(forgotButton);
    await tester.pumpAndSettle();
    expect(forgotButton, findsOneWidget);
    await tester.tap(forgotButton);
    await tester.pumpAndSettle();

    // Empty email rejected.
    await tester.tap(find.text('Kirim tautan'));
    await tester.pumpAndSettle();
    expect(find.text('Masukkan alamat email yang valid.'), findsOneWidget);
    expect(auth.lastResetEmail, isNull);

    // Valid email sends recovery link and shows confirmation.
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      'bunda@example.com',
    );
    await tester.tap(find.text('Kirim tautan'));
    await tester.pumpAndSettle();

    expect(auth.lastResetEmail, 'bunda@example.com');
    expect(
      find.textContaining('Tautan atur ulang kata sandi telah dikirim'),
      findsOneWidget,
    );
    await tester.tap(find.text('Mengerti'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('expired recovery link surfaces clear error on login screen', (
    tester,
  ) async {
    final store = KoiniStore(MemoryStorage());
    final auth = _FakeLiveAuthService(
      initialError: 'Tautan atur ulang kata sandi sudah kedaluwarsa atau pernah dipakai. Minta tautan baru lewat Lupa kata sandi.',
    );
    await _pumpApp(tester, store, auth);

    expect(find.text('Untuk Ayah/Bunda'), findsOneWidget);
    expect(find.textContaining('kedaluwarsa'), findsOneWidget);
  });

  testWidgets(
    'pending password recovery routes to ResetPasswordView and saves',
    (tester) async {
      final store = KoiniStore(MemoryStorage());
      await store.load();
      await createProfile(store);
      final auth = _FakeLiveAuthService(
        initialSession: const AccountSession(
          userId: 'u-1',
          email: 'bunda@example.com',
          isDemo: false,
        ),
        pendingRecovery: true,
      );
      await _pumpApp(tester, store, auth);

      expect(find.text('Buat kata sandi baru'), findsOneWidget);
      expect(find.text('Akun: bunda@example.com'), findsOneWidget);

      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'abc123');
      await tester.enterText(fields.at(1), 'beda99');
      await tester.tap(find.text('Simpan kata sandi baru'));
      await tester.pumpAndSettle();
      expect(find.text('Konfirmasi kata sandi belum cocok.'), findsOneWidget);

      await tester.enterText(fields.at(0), 'sandibaru123');
      await tester.enterText(fields.at(1), 'sandibaru123');
      await tester.tap(find.text('Simpan kata sandi baru'));
      await tester.pumpAndSettle();

      expect(auth.lastUpdatedPassword, 'sandibaru123');
      expect(find.text('Hai, Raka!'), findsOneWidget);
    },
  );

  testWidgets('canceling password recovery returns to login screen', (
    tester,
  ) async {
    final store = KoiniStore(MemoryStorage());
    await store.load();
    await createProfile(store);
    final auth = _FakeLiveAuthService(
      initialSession: const AccountSession(
        userId: 'u-1',
        email: 'bunda@example.com',
        isDemo: false,
      ),
      pendingRecovery: true,
    );
    await _pumpApp(tester, store, auth);

    expect(find.text('Buat kata sandi baru'), findsOneWidget);
    await tester.tap(find.text('Batal & kembali ke halaman masuk'));
    await tester.pumpAndSettle();

    expect(auth.currentSession, isNull);
    expect(find.text('Untuk Ayah/Bunda'), findsOneWidget);
  });
}
