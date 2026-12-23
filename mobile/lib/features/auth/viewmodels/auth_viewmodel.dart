import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:koini/core/providers/app_providers.dart';
import 'package:koini/services/auth_service.dart';
import 'package:koini/services/supabase_auth_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show AuthChangeEvent, AuthException, Supabase;

final authViewModelProvider = NotifierProvider<AuthViewModel, AuthState>(
  AuthViewModel.new,
);

class AuthState {
  const AuthState({
    this.session,
    this.busy = false,
    this.error,
    this.passwordRecovery = false,
  });

  final AccountSession? session;
  final bool busy;
  final String? error;
  final bool passwordRecovery;
  bool get signedIn => session != null;
}

class AuthViewModel extends Notifier<AuthState> {
  StreamSubscription<dynamic>? _authSub;

  @override
  AuthState build() {
    final service = ref.read(authServiceProvider);
    _authSub?.cancel();
    if (service.isLiveBackend) {
      try {
        _authSub = Supabase.instance.client.auth.onAuthStateChange.listen(
          (event) {
            if (!ref.mounted) return;
            if (event.event == AuthChangeEvent.passwordRecovery) {
              state = AuthState(
                session: service.currentSession ?? state.session,
                passwordRecovery: true,
              );
              return;
            }
            if (event.event == AuthChangeEvent.userUpdated &&
                state.passwordRecovery &&
                !state.busy) {
              unawaited(
                ref
                    .read(koiniStoreProvider)
                    .syncFromRemote()
                    .catchError((_) {}),
              );
              state = AuthState(
                session: service.currentSession ?? state.session,
              );
              return;
            }
            if (event.event == AuthChangeEvent.signedOut && !state.busy) {
              unawaited(
                ref
                    .read(koiniStoreProvider)
                    .clearLocalSession()
                    .catchError((_) {}),
              );
              state = const AuthState();
            }
          },
          onError: (Object error, StackTrace _) {
            debugPrint('Koini auth state stream error: $error');
            if (!ref.mounted || state.busy || state.signedIn) return;
            // Keep the startup message, e.g. a cancelled Google login.
            if (state.error != null) return;
            if (error is AuthException) {
              state = const AuthState(
                error: 'Tautan verifikasi atau atur ulang kata sandi sudah kedaluwarsa. Silakan minta tautan baru.',
              );
            }
          },
        );
        ref.onDispose(() => _authSub?.cancel());
      } catch (_) {
        // Ignore if Supabase client is not initialized in tests.
      }
    }
    final pendingRecovery =
        service.hasPendingPasswordRecovery && service.currentSession != null;
    final initialError = pendingRecovery ? null : service.initialAuthError;
    service.consumeInitialRecovery();
    return AuthState(
      session: service.currentSession,
      error: initialError,
      passwordRecovery: pendingRecovery,
    );
  }

  bool get isLiveBackend => ref.read(authServiceProvider).isLiveBackend;

  void clearError() {
    if (state.error != null) {
      state = AuthState(
        session: state.session,
        busy: state.busy,
        passwordRecovery: state.passwordRecovery,
      );
    }
  }

  Future<void> signIn() => _authenticate(ref.read(authServiceProvider).signIn);
  Future<void> signUp() => _authenticate(ref.read(authServiceProvider).signUp);

  Future<void> signInWithGoogle() =>
      _authenticate(ref.read(authServiceProvider).signInWithGoogle);

  Future<void> signInWithEmail(String email, String password) => _authenticate(
    () => ref.read(authServiceProvider).signInWithEmail(email, password),
  );

  Future<void> signUpWithEmail(String email, String password, {String? name}) =>
      _authenticate(
        () => ref
            .read(authServiceProvider)
            .signUpWithEmail(email, password, name: name),
      );

  Future<String?> sendPasswordResetEmail(String email) =>
      ref.read(authServiceProvider).sendPasswordResetEmail(email);

  Future<String?> completePasswordRecovery(String newPassword) async {
    if (state.busy) return 'Sedang menyimpan. Tunggu sebentar.';
    final current = state.session;
    state = AuthState(session: current, busy: true, passwordRecovery: true);
    final service = ref.read(authServiceProvider);
    final error = await service.updatePassword(newPassword);
    if (!ref.mounted) return error;
    if (error != null) {
      state = AuthState(
        session: service.currentSession ?? current,
        error: error,
        passwordRecovery: true,
      );
      return error;
    }
    final activeSession = service.currentSession;
    if (activeSession == null) {
      state = const AuthState();
      return null;
    }
    try {
      await ref.read(koiniStoreProvider).syncFromRemote();
    } catch (_) {
      // Keep the updated session even if initial sync retries later.
    }
    if (!ref.mounted) return null;
    state = AuthState(session: service.currentSession ?? activeSession);
    return null;
  }

  Future<void> cancelPasswordRecovery() async {
    if (state.busy) return;
    if (state.signedIn) {
      await signOut();
    } else {
      state = const AuthState();
    }
  }

  Future<void> _authenticate(Future<AccountSession> Function() action) async {
    if (state.busy || state.signedIn) return;
    state = const AuthState(busy: true);
    try {
      final session = await action();
      if (!ref.mounted) return;
      await ref.read(koiniStoreProvider).syncFromRemote();
      if (!ref.mounted) return;
      state = AuthState(session: session);
    } on AuthFailure catch (failure) {
      if (ref.mounted) {
        state = AuthState(error: failure.message);
      }
    } catch (_) {
      if (ref.mounted) {
        state = AuthState(
          error: isLiveBackend
              ? 'Belum bisa masuk. Periksa koneksi internet dan coba lagi.'
              : 'Sesi demo belum dibuka. Coba lagi.',
        );
      }
    }
  }

  Future<void> signOut() async {
    if (state.busy || !state.signedIn) return;
    final session = state.session;
    final wasRecovery = state.passwordRecovery;
    final service = ref.read(authServiceProvider);
    state = AuthState(
      session: session,
      busy: true,
      passwordRecovery: wasRecovery,
    );
    var remoteFailed = false;
    try {
      await service.signOut();
    } catch (_) {
      remoteFailed = true;
    }
    // GoTrue clears local session before calling the server; if it is already
    // gone locally (e.g. offline), complete local sign-out instead of trapping
    // the user in a dead session.
    if (remoteFailed && service.currentSession != null) {
      if (ref.mounted) {
        state = AuthState(
          session: session,
          error: 'Sesi belum ditutup. Coba lagi.',
          passwordRecovery: wasRecovery,
        );
      }
      return;
    }
    if (isLiveBackend) {
      try {
        await ref.read(koiniStoreProvider).clearLocalSession();
      } catch (_) {
        // Remote session is already closed; still transition UI to signed-out.
      }
    }
    if (ref.mounted) state = const AuthState();
  }
}
