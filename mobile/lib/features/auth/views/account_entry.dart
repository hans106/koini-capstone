import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:koini/app/app_router.dart';
import 'package:koini/core/theme/koini_theme.dart';
import 'package:koini/core/widgets/koini_ui.dart';
import 'package:koini/features/auth/viewmodels/auth_viewmodel.dart';
import 'package:koini/services/supabase_config.dart';

class AccountEntry extends ConsumerStatefulWidget {
  const AccountEntry({super.key, required this.signUp});

  final bool signUp;

  @override
  ConsumerState<AccountEntry> createState() => _AccountEntryState();
}

class _AccountEntryState extends ConsumerState<AccountEntry> {
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submitEmail(AuthViewModel model) async {
    if (widget.signUp) {
      await model.signUpWithEmail(
        _emailController.text,
        _passwordController.text,
        name: _nameController.text,
      );
    } else {
      await model.signInWithEmail(
        _emailController.text,
        _passwordController.text,
      );
    }
    if (mounted && ref.read(authViewModelProvider).signedIn) {
      continueAfterDemoAuth(context);
    }
  }

  Future<void> _openForgotPasswordDialog(AuthViewModel model) async {
    FocusScope.of(context).unfocus();
    model.clearError();
    await showDialog<void>(
      context: context,
      useRootNavigator: false,
      barrierDismissible: false,
      builder: (_) => _ForgotPasswordDialog(
        initialEmail: _emailController.text.trim(),
        onSend: model.sendPasswordResetEmail,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(authViewModelProvider);
    final model = ref.read(authViewModelProvider.notifier);
    final isLive = model.isLiveBackend;
    final signUp = widget.signUp;

    final actions = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (isLive) ...[
          if (SupabaseConfig.hasGoogleClientId && !kIsWeb) ...[
            KButton(
              signUp ? 'Daftar dengan Google' : 'Masuk dengan Google',
              white: true,
              onTap: state.busy
                  ? null
                  : () async {
                      await model.signInWithGoogle();
                      if (context.mounted &&
                          ref.read(authViewModelProvider).signedIn) {
                        continueAfterDemoAuth(context);
                      }
                    },
            ),
            const Gap(8),
          ],
          KButton(
            signUp ? 'Daftar dengan Email' : 'Masuk dengan Email',
            secondary: SupabaseConfig.hasGoogleClientId && !kIsWeb,
            white: !SupabaseConfig.hasGoogleClientId || kIsWeb,
            onTap: state.busy ? null : () => _submitEmail(model),
          ),
        ] else
          KButton(
            signUp ? 'Daftar dalam mode demo' : 'Masuk dalam mode demo',
            white: true,
            onTap: state.busy
                ? null
                : () async {
                    await (signUp ? model.signUp() : model.signIn());
                    if (context.mounted &&
                        ref.read(authViewModelProvider).signedIn) {
                      continueAfterDemoAuth(context);
                    }
                  },
          ),
        const Gap(4),
        TextButton(
          onPressed: state.busy
              ? null
              : () {
                  model.clearError();
                  if (signUp) {
                    returnToLogin(context);
                  } else {
                    openPage(context, KRoute.signUp);
                  }
                },
          child: Text(
            signUp ? 'Sudah punya akun? Masuk' : 'Belum punya akun? Daftar',
          ),
        ),
      ],
    );

    return KPage(
      leading: signUp
          ? KBack(
              onTap: () {
                model.clearError();
                returnToLogin(context);
              },
            )
          : null,
      back: signUp,
      // Long sign-up form keeps the buttons pinned; short login lets them follow the content.
      footer: signUp ? actions : null,
      children: [
        Row(
          children: [
            Expanded(
              child: heading(
                signUp ? 'Daftar untuk Ayah/Bunda' : 'Untuk Ayah/Bunda',
                size: 28,
              ),
            ),
            const SizedBox(width: 8),
            const Mascot(size: 64),
          ],
        ),
        const Gap(6),
        Text(
          signUp
              ? 'Bijak mengelola koin sejak dini — siapkan Koini untuk anak.'
              : 'Bijak mengelola koin sejak dini — masuk untuk mengawasi Koini.',
        ),
        const Gap(13),
        KCard(
          child: Text(
            isLive
                ? (signUp
                      ? 'Buat akun orang tua agar data tabungan anak tersimpan aman di Supabase.'
                      : 'Masuk dengan akun orang tua. Area pengawasan tetap dijaga PIN 6 digit.')
                : (signUp
                      ? 'Lanjutkan ke pengaturan profil anak, PIN, dan uang saku dalam mode demo.'
                      : 'Gunakan sesi demo di HP ini. Akses pengawasan orang tua memakai PIN 6 digit.'),
          ),
        ),
        if (isLive) ...[
          const Gap(12),
          if (signUp) ...[
            KField(
              'Nama Ayah/Bunda',
              _nameController,
              hint: 'Contoh: Bunda Raka',
              length: 60,
            ),
            const Gap(8),
          ],
          KField(
            'Email Ayah/Bunda',
            _emailController,
            email: true,
            hint: 'ayah.bunda@email.com',
          ),
          const Gap(8),
          KField(
            'Kata sandi (minimal 6 karakter)',
            _passwordController,
            secret: true,
            hint: 'Minimal 6 karakter',
          ),
        ],
        const Gap(),
        const Wrap(
          spacing: 7,
          runSpacing: 7,
          children: [
            Pill('Hanya mencatat', color: KColors.mint),
            Pill('Tanpa iklan', color: KColors.mint),
            Pill('Tanpa uang sungguhan', color: KColors.mint),
          ],
        ),
        if (state.error case final error?) ...[
          const Gap(),
          Text(error, style: const TextStyle(color: KColors.error)),
        ],
        if (!signUp)
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 8,
            runSpacing: 4,
            children: [
              TextButton(
                onPressed: state.busy
                    ? null
                    : () => openPage(context, KRoute.welcome),
                child: const Text('Kenali Koini'),
              ),
              if (isLive)
                TextButton(
                  onPressed: state.busy
                      ? null
                      : () => _openForgotPasswordDialog(model),
                  child: const Text('Lupa kata sandi?'),
                ),
            ],
          ),
        if (!signUp) ...[const Gap(24), actions],
      ],
    );
  }
}

class _ForgotPasswordDialog extends StatefulWidget {
  const _ForgotPasswordDialog({
    required this.initialEmail,
    required this.onSend,
  });

  final String initialEmail;
  final Future<String?> Function(String email) onSend;

  @override
  State<_ForgotPasswordDialog> createState() => _ForgotPasswordDialogState();
}

class _ForgotPasswordDialogState extends State<_ForgotPasswordDialog> {
  late final TextEditingController _email;
  bool _busy = false;
  bool _sent = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _email = TextEditingController(text: widget.initialEmail);
  }

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final trimmed = _email.text.trim();
    if (!RegExp(r'^\S+@\S+\.\S+$').hasMatch(trimmed)) {
      setState(() => _error = 'Masukkan alamat email yang valid.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await widget.onSend(trimmed);
    if (!mounted) return;
    if (error != null) {
      setState(() {
        _busy = false;
        _error = error;
      });
      return;
    }
    setState(() {
      _busy = false;
      _sent = true;
    });
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: AlertDialog(
      title: heading('Lupa kata sandi?', size: 20),
      content: SingleChildScrollView(
        child: _sent
            ? Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Tautan atur ulang kata sandi telah dikirim ke ${_email.text.trim()}.',
                  ),
                  const Gap(8),
                  caption(
                    'Buka kotak masuk emailmu (periksa juga folder Spam), ketuk tautan reset, lalu buat kata sandi baru. Setelah itu kamu bisa masuk kembali di Web maupun Android.',
                  ),
                ],
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  caption(
                    'Khusus akun yang daftar pakai Email & Kata sandi. Akun Google diatur lewat pengaturan akun Google.',
                  ),
                  const Gap(10),
                  KField(
                    'Email Ayah/Bunda',
                    _email,
                    email: true,
                    hint: 'ayah.bunda@email.com',
                  ),
                  if (_error != null) ...[
                    const Gap(8),
                    Text(_error!, style: const TextStyle(color: KColors.error)),
                  ],
                ],
              ),
      ),
      actions: _sent
          ? [
              FilledButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Mengerti'),
              ),
            ]
          : [
              TextButton(
                onPressed: _busy ? null : () => Navigator.pop(context),
                child: const Text('Batal'),
              ),
              FilledButton(
                onPressed: _busy ? null : _submit,
                child: Text(_busy ? 'Mengirim...' : 'Kirim tautan'),
              ),
            ],
    ),
  );
}
