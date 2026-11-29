import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/widget_previews.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:koini/app/app_router.dart';
import 'package:koini/app/child_shell.dart';
import 'package:koini/core/providers/app_providers.dart';
import 'package:koini/core/theme/koini_theme.dart';
import 'package:koini/core/widgets/koini_ui.dart';
import 'package:koini/features/parents/viewmodels/parent_pin_viewmodel.dart';
import 'package:koini/previews/preview_host.dart';
import 'package:koini/services/auth_service.dart';
import 'package:koini/services/supabase_config.dart';

final _viewModelProvider = ChangeNotifierProvider.autoDispose
    .family<ParentPinViewModel, ParentPinView>(
      (ref, view) => ParentPinViewModel(view.verify),
    );

class ParentPinView extends ConsumerStatefulWidget {
  const ParentPinView({
    super.key,
    required this.title,
    required this.prompt,
    required this.verify,
    this.recovery = false,
    this.requireAccountSetup = false,
    this.onVerified,
    this.onResetPin,
    this.buttonLabel = 'Buka ringkasan',
  });

  final String title;
  final String prompt;
  final Future<String?> Function(String) verify;
  final bool recovery;
  final bool requireAccountSetup;
  final String buttonLabel;
  final VoidCallback? onVerified;
  final Future<String?> Function(String)? onResetPin;

  @override
  ConsumerState<ParentPinView> createState() => _ParentPinViewState();
}

class _ParentPinViewState extends ConsumerState<ParentPinView> {
  Future<void> submit() async {
    if (!await model.verify() || !mounted) return;
    _completeVerification();
  }

  void _completeVerification() {
    if (widget.onVerified case final onVerified?) {
      onVerified();
    } else {
      Navigator.pop(context, true);
    }
  }

  Future<void> _openForgotPinDialog({bool isSetup = false}) async {
    final resetPin = widget.onResetPin;
    if (resetPin == null) {
      kSheet(
        context,
        'Lupa PIN?',
        'PIN bawaan mode demo adalah 123456. Kamu juga dapat mengatur PIN di Area Orang Tua.',
      );
      return;
    }

    final auth = ref.read(authServiceProvider);
    final didReset = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      barrierDismissible: false,
      builder: (_) => _PinResetDialog(
        auth: auth,
        resetPin: resetPin,
        title: isSetup ? 'Buat PIN perangkat' : 'Atur ulang PIN',
      ),
    );

    if (didReset == true && mounted) {
      note(context, 'PIN baru tersimpan.');
      _completeVerification();
    }
  }

  late final _provider = _viewModelProvider(widget);
  ParentPinViewModel get model => ref.read(_provider);

  @override
  Widget build(BuildContext context) {
    ref.watch(_provider);
    return buildPage(context);
  }

  Widget buildPage(BuildContext context) {
    if (widget.requireAccountSetup) {
      return KPage(
        title: widget.title,
        footer: KButton(
          'Verifikasi & buat PIN',
          onTap: () => _openForgotPinDialog(isSetup: true),
        ),
        children: [
          KCard(
            bright: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                heading('Khusus Ayah/Bunda', size: 18, color: KColors.gold),
                const Gap(4),
                Text(widget.prompt),
                const Gap(8),
                caption(
                  'Demi keamanan anak, verifikasi akun orang tua diperlukan sebelum membuat PIN di perangkat baru.',
                ),
              ],
            ),
          ),
        ],
      );
    }

    return KPage(
      title: widget.title,
      footer: KButton(widget.buttonLabel, onTap: model.busy ? null : submit),
      children: [
        KCard(
          bright: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              heading('Khusus Ayah/Bunda', size: 18, color: KColors.gold),
              Text(widget.prompt),
            ],
          ),
        ),
        const Gap(17),
        PinDots(count: model.length),
        const Gap(9),
        caption(
          model.error ?? 'PIN tersimpan di HP ini.',
          color: model.error == null ? KColors.text : KColors.error,
          align: TextAlign.center,
        ),
        const Gap(),
        Keypad(pin: true, onDigit: model.enterDigit),
        if (widget.recovery)
          Center(
            child: TextButton(
              onPressed: _openForgotPinDialog,
              child: const Text('Lupa PIN?'),
            ),
          ),
      ],
    );
  }
}

class _PinResetDialog extends StatefulWidget {
  const _PinResetDialog({
    required this.auth,
    required this.resetPin,
    required this.title,
  });

  final AuthService auth;
  final Future<String?> Function(String) resetPin;
  final String title;

  @override
  State<_PinResetDialog> createState() => _PinResetDialogState();
}

class _PinResetDialogState extends State<_PinResetDialog> {
  final _passwordController = TextEditingController();
  final _pinController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _busy = false;
  String? _errorText;

  @override
  void dispose() {
    _passwordController.dispose();
    _pinController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final isLive = widget.auth.isLiveBackend;
    final usesGoogle = isLive && widget.auth.usesGoogleProvider;
    final newPin = _pinController.text.trim();
    final confirmPin = _confirmController.text.trim();
    if (!RegExp(r'^\d{6}$').hasMatch(newPin)) {
      setState(() => _errorText = 'PIN baru harus terdiri dari 6 angka.');
      return;
    }
    if (newPin != confirmPin) {
      setState(() => _errorText = 'Konfirmasi PIN belum sama.');
      return;
    }
    setState(() {
      _busy = true;
      _errorText = null;
    });
    if (isLive) {
      final authError = await widget.auth.verifyParentForPinReset(
        password: usesGoogle ? null : _passwordController.text,
      );
      if (!mounted) return;
      if (authError != null) {
        setState(() {
          _busy = false;
          _errorText = authError;
        });
        return;
      }
    }
    final saveError = await widget.resetPin(newPin);
    if (!mounted) return;
    if (saveError != null) {
      setState(() {
        _busy = false;
        _errorText = saveError;
      });
      return;
    }
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final isLive = widget.auth.isLiveBackend;
    final usesGoogle = isLive && widget.auth.usesGoogleProvider;
    final googleUnavailable =
        usesGoogle && (kIsWeb || !SupabaseConfig.hasGoogleClientId);
    final email = widget.auth.currentSession?.email ?? '';

    return PopScope(
      canPop: !_busy,
      child: AlertDialog(
        title: heading(widget.title),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                googleUnavailable
                    ? 'Akun ini masuk dengan Google ($email). Untuk mengatur PIN baru di browser, keluar akun dari tab Profil lalu masuk ulang.'
                    : !isLive
                    ? 'Mode demo: PIN bawaan 123456. Kamu bisa langsung buat PIN baru 6 angka di bawah.'
                    : usesGoogle
                    ? 'Verifikasi akun Google ($email) untuk membuat PIN baru di perangkat ini.'
                    : 'Masukkan kata sandi akun orang tua${email.isNotEmpty ? ' ($email)' : ''} untuk membuat PIN baru.',
              ),
              if (!googleUnavailable) ...[
                const Gap(12),
                if (isLive && !usesGoogle) ...[
                  KField(
                    'Kata sandi akun',
                    _passwordController,
                    secret: true,
                    hint: 'Kata sandi login Koini',
                  ),
                  const Gap(10),
                ],
                KField(
                  'PIN baru (6 angka)',
                  _pinController,
                  numeric: true,
                  secret: true,
                  length: 6,
                  hint: 'Contoh: 123456',
                ),
                const Gap(10),
                KField(
                  'Ulangi PIN baru',
                  _confirmController,
                  numeric: true,
                  secret: true,
                  length: 6,
                  hint: 'Ketik ulang 6 angka',
                ),
              ],
              if (_errorText != null) ...[
                const Gap(8),
                caption(_errorText!, color: KColors.error),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _busy ? null : () => Navigator.pop(context, false),
            child: Text(googleUnavailable ? 'Mengerti' : 'Batal'),
          ),
          if (!googleUnavailable)
            FilledButton(
              onPressed: _busy ? null : _submit,
              child: Text(
                _busy
                    ? 'Memverifikasi...'
                    : (usesGoogle ? 'Verifikasi Google' : 'Simpan PIN baru'),
              ),
            ),
        ],
      ),
    );
  }
}

@Preview(
  name: 'Masuk dengan PIN demo 123456',
  group: 'Orang tua',
  size: koiniPreviewSize,
)
Widget parentPinPreview() => KoiniPreviewHost(
  page: (context, store) => ParentPinView(
    title: 'PIN orang tua',
    prompt: 'Masukkan PIN 6 digit untuk membuka pengawasan di HP ini.',
    verify: (pin) async => store.checkPin(pin),
    onResetPin: store.resetPin,
    recovery: true,
    onVerified: () => openPage(context, KRoute.parentDashboard),
  ),
  returnPage: (_, store) =>
      ChildShell(store: store, initialTab: ChildTab.profile),
);
