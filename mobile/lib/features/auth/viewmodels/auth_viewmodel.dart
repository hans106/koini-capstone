import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:koini/core/providers/app_providers.dart';
import 'package:koini/services/auth_service.dart';
import 'package:koini/services/supabase_auth_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show AuthChangeEvent, Supabase;

final authViewModelProvider = NotifierProvider<AuthViewModel, AuthState>(
  AuthViewModel.new,
);

class AuthState {
  const AuthState({this.session, this.busy = false, this.error});

  final AccountSession? session;
  final bool busy;
  final String? error;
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
        _authSub = Supabase.instance.client.auth.onAuthStateChange.listen((
          event,
        ) {
          if (!ref.mounted) return;
          if (event.event == AuthChangeEvent.signedOut && !state.busy) {
            unawaited(
              ref
                  .read(koiniStoreProvider)
                  .clearLocalSession()
                  .catchError((_) {}),
            );
            state = const AuthState();
          }
        });
        ref.onDispose(() => _authSub?.cancel());
      } catch (_) {
        // Ignore if Supabase client is not initialized in tests.
      }
    }
    return AuthState(session: service.currentSession);
  }

  bool get isLiveBackend => ref.read(authServiceProvider).isLiveBackend;

  void clearError() {
    if (state.error != null) {
      state = AuthState(session: state.session, busy: state.busy);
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
    state = AuthState(session: session, busy: true);
    try {
      await ref.read(authServiceProvider).signOut();
    } catch (_) {
      if (ref.mounted) {
        state = AuthState(
          session: session,
          error: 'Sesi belum ditutup. Coba lagi.',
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
