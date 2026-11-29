import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:koini/core/theme/koini_theme.dart';
import 'package:koini/core/widgets/koini_ui.dart';
import 'package:koini/features/auth/viewmodels/auth_viewmodel.dart';

class ResetPasswordView extends ConsumerStatefulWidget {
  const ResetPasswordView({super.key});

  @override
  ConsumerState<ResetPasswordView> createState() => _ResetPasswordViewState();
}

class _ResetPasswordViewState extends ConsumerState<ResetPasswordView> {
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  String? _localError;

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    final pwd = _password.text;
    final confirm = _confirm.text;
    if (pwd.length < 6) {
      setState(() => _localError = 'Kata sandi baru minimal 6 karakter.');
      return;
    }
    if (pwd != confirm) {
      setState(() => _localError = 'Konfirmasi kata sandi belum cocok.');
      return;
    }
    setState(() => _localError = null);
    final error = await ref
        .read(authViewModelProvider.notifier)
        .completePasswordRecovery(pwd);
    if (!mounted) return;
    if (error != null) {
      setState(() => _localError = error);
      return;
    }
    note(context, 'Kata sandi baru tersimpan.');
  }

  Future<void> _cancel() async {
    FocusScope.of(context).unfocus();
    setState(() => _localError = null);
    await ref.read(authViewModelProvider.notifier).cancelPasswordRecovery();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(authViewModelProvider);
    final email = state.session?.email ?? '';
    final errorText = _localError ?? state.error;

    return PopScope(
      canPop: false,
      child: KPage(
        title: 'Atur ulang kata sandi',
        back: false,
        footer: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            KButton(
              state.busy ? 'Menyimpan...' : 'Simpan kata sandi baru',
              onTap: state.busy ? null : _submit,
            ),
            const Gap(6),
            TextButton(
              onPressed: state.busy ? null : _cancel,
              child: const Text('Batal & kembali ke halaman masuk'),
            ),
          ],
        ),
        children: [
          const Align(
            alignment: Alignment.centerRight,
            child: Mascot(size: 86),
          ),
          heading('Buat kata sandi baru', size: 24),
          const Gap(6),
          Text(
            email.isEmpty
                ? 'Masukkan kata sandi baru untuk akun orang tua Koini.'
                : 'Akun: $email',
          ),
          const Gap(12),
          const KCard(
            child: Text(
              'Kata sandi baru minimal 6 karakter dan langsung berlaku untuk masuk di Web maupun aplikasi Android.',
            ),
          ),
          const Gap(12),
          KField(
            'Kata sandi baru',
            _password,
            secret: true,
            hint: 'Minimal 6 karakter',
          ),
          const Gap(8),
          KField(
            'Ulangi kata sandi baru',
            _confirm,
            secret: true,
            hint: 'Ketik ulang kata sandi baru',
          ),
          if (errorText != null) ...[
            const Gap(),
            Text(errorText, style: const TextStyle(color: KColors.error)),
          ],
        ],
      ),
    );
  }
}
