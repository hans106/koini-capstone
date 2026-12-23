import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Reads Supabase and Google OAuth configuration from `--dart-define-from-file=env.json`.
abstract final class SupabaseConfig {
  static const url = String.fromEnvironment('SUPABASE_URL');
  static const publishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
  );
  static const googleWebClientId = String.fromEnvironment(
    'GOOGLE_WEB_CLIENT_ID',
  );
  static const defaultWebAppUrl = 'https://hans106.github.io/koini-capstone/';

  static bool get isConfigured =>
      url.isNotEmpty &&
      publishableKey.isNotEmpty &&
      !url.contains('your-project-ref') &&
      !publishableKey.contains('TEMPEL_PUBLISHABLE_KEY');

  static bool get hasGoogleClientId => googleWebClientId.isNotEmpty;

  /// Web signs in on Google's page through Supabase, so it needs no client ID.
  static bool get googleSignInAvailable => kIsWeb || hasGoogleClientId;

  static String cleanRedirectUrl(Uri base) {
    if (base.scheme != 'https' && base.scheme != 'http') {
      return defaultWebAppUrl;
    }
    var path = base.path;
    if (path.endsWith('/index.html')) {
      path = path.substring(0, path.length - 'index.html'.length);
    } else if (path == 'index.html') {
      path = '/';
    }
    if (path.isEmpty) {
      path = '/';
    } else if (!path.endsWith('/')) {
      path = '$path/';
    }
    return Uri(
      scheme: base.scheme,
      host: base.host,
      port: base.hasPort ? base.port : null,
      path: path,
    ).toString();
  }

  static String get passwordResetRedirectUrl =>
      kIsWeb ? cleanRedirectUrl(Uri.base) : defaultWebAppUrl;

  static bool _initialized = false;
  static bool get isInitialized => _initialized;

  static bool _pendingPasswordRecovery = false;
  static bool get pendingPasswordRecovery => _pendingPasswordRecovery;

  static String? _initialRecoveryError;
  static String? get initialRecoveryError => _initialRecoveryError;

  static void consumeInitialRecovery() {
    _pendingPasswordRecovery = false;
    _initialRecoveryError = null;
  }

  static bool hasRecoveryParam(Uri uri) {
    if (uri.queryParameters['type'] == 'recovery') return true;
    return RegExp(r'(?:^|&)type=recovery(?:&|$)').hasMatch(uri.fragment);
  }

  static String? recoveryErrorFromUri(Uri uri) {
    final fragment = uri.fragment;
    final errorCode =
        uri.queryParameters['error_code'] ??
        _fragmentParam(fragment, 'error_code');
    final error =
        uri.queryParameters['error'] ?? _fragmentParam(fragment, 'error');
    if (errorCode == null && error == null) return null;
    if (error == 'access_denied' && errorCode == null) {
      return 'Login Google dibatalkan.';
    }
    if (errorCode == 'otp_expired') {
      return 'Tautan verifikasi atau atur ulang kata sandi sudah kedaluwarsa atau pernah dipakai. Silakan minta tautan baru.';
    }
    return 'Tautan verifikasi atau atur ulang kata sandi tidak valid. Silakan minta tautan baru.';
  }

  static String? _fragmentParam(String fragment, String key) {
    final match = RegExp('(?:^|&)${RegExp.escape(key)}=([^&]+)')
        .firstMatch(fragment);
    final raw = match?.group(1);
    return raw == null ? null : Uri.decodeComponent(raw);
  }

  static Future<bool> initializeIfConfigured() async {
    if (_initialized) return true;
    if (!isConfigured) return false;
    final launchUri = kIsWeb ? Uri.base : null;
    final launchedWithRecovery =
        launchUri != null && hasRecoveryParam(launchUri);
    _initialRecoveryError = launchUri == null
        ? null
        : recoveryErrorFromUri(launchUri);
    try {
      await Supabase.initialize(
        url: url,
        publishableKey: publishableKey,
        // Implicit flow ensures password reset links requested on Android APK
        // or another device still work seamlessly when opened in a browser.
        authOptions: const FlutterAuthClientOptions(
          authFlowType: AuthFlowType.implicit,
        ),
      ).timeout(const Duration(seconds: 12));
      _initialized = true;
      await _inspectInitialRecoveryEvent(
        launchedWithRecovery: launchedWithRecovery,
      );
      return true;
    } catch (error) {
      debugPrint('Koini Supabase init failed: $error');
      return false;
    }
  }

  /// Checks whether GoTrue's replayed startup event is `passwordRecovery`.
  /// Using the actual auth event avoids false positives when a user is already
  /// signed in and opens an expired or malformed recovery link.
  static Future<void> _inspectInitialRecoveryEvent({
    required bool launchedWithRecovery,
  }) async {
    var sawRecoveryEvent = false;
    StreamSubscription<AuthState>? sub;
    try {
      final completer = Completer<void>();
      sub = Supabase.instance.client.auth.onAuthStateChange.listen(
        (authState) {
          if (authState.event == AuthChangeEvent.passwordRecovery) {
            sawRecoveryEvent = true;
          }
          if (!completer.isCompleted) completer.complete();
        },
        onError: (Object error, StackTrace _) {
          debugPrint('Koini initial auth stream error: $error');
          if (!completer.isCompleted) completer.complete();
        },
      );
      await completer.future.timeout(
        const Duration(milliseconds: 250),
        onTimeout: () {},
      );
    } catch (_) {
      // Ignore probe error; normal auth listener will handle subsequent events.
    } finally {
      await sub?.cancel();
    }

    if (sawRecoveryEvent &&
        Supabase.instance.client.auth.currentSession != null) {
      _pendingPasswordRecovery = true;
      _initialRecoveryError = null;
    } else if (launchedWithRecovery && _initialRecoveryError == null) {
      _initialRecoveryError = 'Tautan atur ulang kata sandi sudah kedaluwarsa atau pernah dipakai. Silakan minta tautan baru lewat Lupa kata sandi.';
    }
  }
}
